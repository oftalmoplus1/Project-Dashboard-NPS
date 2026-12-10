import {NextResponse} from 'next/server';
import {cookies} from 'next/headers';
import {SESSION_COOKIE} from '@/lib/server/auth-session';
import {verifySupabaseUser} from '@/lib/server/verify-supabase-user';
import {getSupabaseServerConfig} from '@/lib/server/supabase-config';
import {parseOperationalCatalog} from '@/lib/drchat-operational-catalog';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const headers={'Cache-Control':'private, no-store','Vary':'Cookie'};
const fail=(status:number)=>NextResponse.json({error:'Catálogo operacional indisponível.'},{status,headers});
export async function GET(request:Request){
 if(process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true')return NextResponse.json({rows:[]},{headers});
 if(new URL(request.url).search)return fail(400);
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if(!token)return fail(401);
 try{
  if(!await verifySupabaseUser(token))return fail(403);
  const {url,publishableKey}=getSupabaseServerConfig();
  const response=await fetch(url+'/rest/v1/rpc/dashboard_drchat_listar_monitoramentos',{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},
   body:'{}',cache:'no-store',redirect:'error',signal:AbortSignal.timeout(12000)
  });
  if(!response.ok)return fail(response.status===403?403:503);
  const rows=parseOperationalCatalog(await response.json());
  return rows?NextResponse.json({rows},{headers}):fail(502);
 }catch{return fail(503);}
}
