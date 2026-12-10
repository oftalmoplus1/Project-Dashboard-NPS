import {NextResponse} from 'next/server';
import {cookies} from 'next/headers';
import {SESSION_COOKIE} from '@/lib/server/auth-session';
import {verifySupabaseUser} from '@/lib/server/verify-supabase-user';
import {getSupabaseServerConfig} from '@/lib/server/supabase-config';
import {allowedMutationOrigin} from '@/lib/server/public-origin';
import {OPERATIONAL_UUID} from '@/lib/drchat-operational-payload';
import {parseAclSnapshot,parseAclMutation} from '@/lib/drchat-operational-acl';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const headers={'Cache-Control':'private, no-store','Vary':'Cookie'};
const fail=(status:number,error:string)=>NextResponse.json({error},{status,headers});
type Context={params:Promise<{id:string}>};
async function handle(request:Request,context:Context,mutate:boolean){
 try{
  const {id}=await context.params;
  if(!OPERATIONAL_UUID.test(id))return fail(400,'Identificador inválido.');
  const token=(await cookies()).get(SESSION_COOKIE)?.value;
  if(!token)return fail(401,'Sessão necessária.');
  if((await verifySupabaseUser(token))?.role!=='administrador')return fail(403,'Somente administradores.');
  if(process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true'||process.env.DRCHAT_OPERATIONAL_PUBLISH_ENABLED!=='true')return fail(503,'Gerenciamento desabilitado.');
  let mutation:ReturnType<typeof parseAclMutation>=null;
  if(mutate){
   if(!allowedMutationOrigin(request))return fail(403,'Origem inválida.');
   if(!request.headers.get('content-type')?.toLowerCase().startsWith('application/json'))return fail(415,'Formato inválido.');
   if(Number(request.headers.get('content-length'))>1024)return fail(413,'Requisição excessiva.');
   try{const raw=await request.text();if(Buffer.byteLength(raw)>1024)return fail(413,'Requisição excessiva.');mutation=parseAclMutation(JSON.parse(raw));}catch{return fail(400,'Dados inválidos.');}
   if(!mutation)return fail(400,'Dados inválidos.');
  }else if(new URL(request.url).search)return fail(400,'Parâmetros inválidos.');
  const {url,publishableKey}=getSupabaseServerConfig();
  const res=await fetch(url+'/rest/v1/rpc/'+(mutation?'dashboard_drchat_acl_alterar':'dashboard_drchat_acl_ler'),{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json',Accept:'application/json'},
   body:JSON.stringify(mutation?{p_dashboard_id:id,p_usuario_id:mutation.userId,p_conceder:mutation.grant,p_revisao_permissoes:mutation.revision}:{p_dashboard_id:id}),
   cache:'no-store',redirect:'error',signal:AbortSignal.timeout(12000)
  });
  if(!res.ok){
   const data=await res.json().catch(()=>null);
   if(data?.code==='40001')return fail(409,'Permissões alteradas. Recarregue.');
   if(data?.code==='P0002')return fail(404,'Dashboard indisponível.');
   if(res.status===401||res.status===403||data?.code==='42501')return fail(403,'Acesso negado.');
   if(data?.code==='22023')return fail(400,'Alteração inválida.');
   return fail(503,'Permissões indisponíveis.');
  }
  const raw:unknown=await res.json();
  if(mutation){
   if(typeof raw!=='number'||!Number.isSafeInteger(raw)||(raw!==mutation.revision&&raw!==mutation.revision+1))return fail(502,'Confirmação inválida. Recarregue.');
   return NextResponse.json({revision:raw},{headers});
  }
  const snapshot=parseAclSnapshot(raw);
  return snapshot?NextResponse.json(snapshot,{headers}):fail(502,'Resposta inválida.');
 }catch{return fail(503,'Operação não confirmada. Recarregue.');}
}
export async function GET(request:Request,context:Context){return handle(request,context,false);}
export async function POST(request:Request,context:Context){return handle(request,context,true);}
