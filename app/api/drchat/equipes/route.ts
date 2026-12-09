import {NextResponse} from 'next/server';
import {cookies} from 'next/headers';
import {SESSION_COOKIE} from '@/lib/server/auth-session';
import {verifySupabaseUser} from '@/lib/server/verify-supabase-user';
import {getSupabaseServerConfig} from '@/lib/server/supabase-config';
import {parseDrchatTeams} from '@/lib/drchat-team-directory';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const headers={'Cache-Control':'private, no-store','Vary':'Cookie'};
const fail=(status:number,error:string)=>NextResponse.json({error},{status,headers});
export async function GET(request:Request){
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if(!token)return fail(401,'Sessão necessária.');
 try{
  if((await verifySupabaseUser(token))?.role!=='administrador')return fail(403,'Acesso não autorizado.');
  if(process.env.DRCHAT_DRAFT_V3_ENABLED!=='true')return fail(503,'Catálogo desabilitado.');
  if(new URL(request.url).search!=='')return fail(400,'Parâmetros não permitidos.');
  const {url,publishableKey}=getSupabaseServerConfig();
  const response=await fetch(url+'/rest/v1/rpc/dashboard_drchat_equipes_administrativas',{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json',Accept:'application/json'},
   body:'{}',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(12000)
  });
  if(response.status===401||response.status===403)return fail(403,'Acesso não autorizado.');
  if(!response.ok)return fail(503,'Catálogo de equipes indisponível.');
  const raw=await response.text();
  if(Buffer.byteLength(raw,'utf8')>1024*1024)return fail(502,'Catálogo inválido.');
  try{return NextResponse.json({equipes:parseDrchatTeams(JSON.parse(raw))},{headers});}
  catch{return fail(502,'Catálogo inválido.');}
 }catch{return fail(503,'Catálogo de equipes indisponível.');}
}
