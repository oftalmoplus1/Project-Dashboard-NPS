import {NextResponse} from 'next/server';
import {cookies} from 'next/headers';
import {SESSION_COOKIE} from '@/lib/server/auth-session';
import {verifySupabaseUser} from '@/lib/server/verify-supabase-user';
import {getSupabaseServerConfig} from '@/lib/server/supabase-config';
import {parseOperationalBlockSelector} from '@/lib/drchat-operational-candidate';
import {OPERATIONAL_UUID,parseOperationalPayload} from '@/lib/drchat-operational-payload';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const headers={'Cache-Control':'private, no-store','Vary':'Cookie'};
const fail=(status:number,error:string)=>NextResponse.json({error},{status,headers});
export async function GET(request:Request,context:{params:Promise<{id:string}>}){
 const {id}=await context.params;
 if(!OPERATIONAL_UUID.test(id))return fail(400,'Identificador inválido.');
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if(!token)return fail(401,'Sessão necessária.');
 try{
  if(!await verifySupabaseUser(token))return fail(403,'Acesso não autorizado.');
  if(process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true')return fail(503,'Monitoramento DrChat desabilitado.');
  const params=new URL(request.url).searchParams;
  if([...params.keys()].length!==2)return fail(400,'Seletor inválido.');
  const selector=parseOperationalBlockSelector(Object.fromEntries(params));
  if(!selector)return fail(400,'Seletor inválido.');
  const {url,publishableKey}=getSupabaseServerConfig();
  const res=await fetch(url+'/rest/v1/rpc/dashboard_drchat_indicador_operacional',{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json',Accept:'application/json'},
   body:JSON.stringify({p_dashboard_id:id,p_versao_id:selector.versionId,p_bloco_id:selector.blockId}),
   cache:'no-store',redirect:'error',signal:AbortSignal.timeout(15000)
  });
  if(res.status===401||res.status===403||res.status===404)return fail(404,'Dashboard indisponível.');
  if(!res.ok)return fail(503,'Indicador indisponível.');
  const reader=res.body?.getReader();
  if(!reader)return fail(502,'Resposta inválida.');
  let length=0,raw='';const decoder=new TextDecoder('utf-8',{fatal:true});
  try{
   for(;;){const chunk=await reader.read();if(chunk.done)break;length+=chunk.value.byteLength;
    if(length>32768){await reader.cancel();return fail(502,'Resposta inválida.');}
    raw+=decoder.decode(chunk.value,{stream:true});}
   return NextResponse.json(parseOperationalPayload(JSON.parse(raw+decoder.decode()),{dashboardId:id,...selector}),{headers});
  }catch{return fail(502,'Resposta inválida.');}finally{reader.releaseLock();}
 }catch{return fail(503,'Indicador indisponível.');}
}
