import {NextResponse} from 'next/server';
import {cookies} from 'next/headers';
import {SESSION_COOKIE} from '@/lib/server/auth-session';
import {verifySupabaseUser} from '@/lib/server/verify-supabase-user';
import {getSupabaseServerConfig} from '@/lib/server/supabase-config';
import {parseNativeAssociations,parseNativeMutation} from '@/lib/drchat-native-associations';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const headers={'Cache-Control':'private, no-store','Vary':'Cookie'};
const fail=(status:number)=>NextResponse.json({error:'Categorias DrChat indisponíveis ou operação não autorizada.'},{status,headers});
async function handle(request:Request,method:'GET'|'POST'|'DELETE'){
 if(process.env.DRCHAT_NATIVE_CATALOG_ENABLED!=='true'||process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true')return fail(404);
 if(new URL(request.url).search)return fail(400);
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if(!token)return fail(401);
 try{
  const user=await verifySupabaseUser(token);
  if(!user||!['administrador','gestor'].includes(user.role))return fail(403);
  if(method!=='GET'&&user.role!=='administrador')return fail(403);
  let params:object={};
  if(method!=='GET'){
   if(request.headers.get('sec-fetch-site')==='cross-site'||request.headers.get('origin')!==new URL(request.url).origin)return fail(403);
   if(request.headers.get('content-type')?.split(';')[0].trim()!=='application/json')return fail(415);
   const raw=await request.text();
   if(raw.length>2048)return fail(413);
   let parsed:unknown;
   try{parsed=JSON.parse(raw);}catch{return fail(400);}
   const mutation=parseNativeMutation(parsed);
   if(!mutation)return fail(400);
   params=mutation;
  }
  const rpc=method==='GET'?'dashboard_drchat_native_listar':method==='POST'?'dashboard_drchat_native_vincular':'dashboard_drchat_native_desvincular';
  const {url,publishableKey}=getSupabaseServerConfig();
  const response=await fetch(url+'/rest/v1/rpc/'+rpc,{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},
   body:JSON.stringify(params),cache:'no-store',redirect:'error',signal:AbortSignal.timeout(12000)
  });
  if(!response.ok)return fail(response.status===401||response.status===403?403:response.status===400?400:503);
  const payload:unknown=await response.json();
  if(method==='GET'){
   const rows=parseNativeAssociations(payload);
   return rows?NextResponse.json({rows},{headers}):fail(502);
  }
  return typeof payload==='boolean'?NextResponse.json({changed:payload},{headers}):fail(502);
 }catch{return fail(503);}
}
export const GET=(request:Request)=>handle(request,'GET');
export const POST=(request:Request)=>handle(request,'POST');
export const DELETE=(request:Request)=>handle(request,'DELETE');
