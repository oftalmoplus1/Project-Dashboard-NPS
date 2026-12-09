import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import { SESSION_COOKIE } from '@/lib/server/auth-session';
import { verifySupabaseUser } from '@/lib/server/verify-supabase-user';
import { getSupabaseServerConfig } from '@/lib/server/supabase-config';
import { localToday } from '@/lib/call-chart-data';
import { parseDrchatPayload, parseDrchatQuery } from '@/lib/drchat-preview-contract';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
const headers = { 'Cache-Control': 'private, no-store', 'Vary': 'Cookie' };
const error = (message: string,status: number) => NextResponse.json({error:message},{status,headers});

async function readBoundedJson(response: Response): Promise<unknown> {
 const reader=response.body?.getReader();
 if (!reader) throw new Error('Resposta vazia.');
 const decoder=new TextDecoder('utf-8',{fatal:true});
 let size=0,text='';
 try {
  while (true) {
   const chunk=await reader.read();
   if (chunk.done) break;
   size+=chunk.value.byteLength;
   if (size>512*1024) { await reader.cancel(); throw new Error('Resposta excede limite.'); }
   text+=decoder.decode(chunk.value,{stream:true});
  }
  return JSON.parse(text+decoder.decode()) as unknown;
 } finally { reader.releaseLock(); }
}

export async function GET(request: Request) {
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if (!token) return error('Sessão necessária.',401);
 try {
  if ((await verifySupabaseUser(token))?.role!=='administrador') return error('Acesso não autorizado.',403);
  // Disabled by default; enable only in the controlled preview deployment.
  if (process.env.DRCHAT_ADMIN_PREVIEW_ENABLED!=='true') return error('Prévia DrChat desabilitada.',503);
  let query;
  try { query=parseDrchatQuery(new URL(request.url).searchParams,localToday(new Date())); }
  catch { return error('Período, dimensão ou equipes inválidos.',400); }
  const {url,publishableKey}=getSupabaseServerConfig();
  const response=await fetch(url+'/rest/v1/rpc/dashboard_drchat_indicadores_diagnostico',{
   method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json',Accept:'application/json'},
   body:JSON.stringify({p_inicio:query.start,p_fim:query.end,p_dimensao:query.dimension,p_equipes:query.teams}),
   cache:'no-store',redirect:'error',signal:AbortSignal.timeout(15000),
  });
  if (response.status===401 || response.status===403) return error('Acesso não autorizado.',403);
  if (response.status===400) {
   const body=await readBoundedJson(response).catch(()=>null);
   if (body && typeof body==='object' && 'code' in body && body.code==='22023') return error('Período, dimensão ou equipes inválidos.',400);
  }
  if (!response.ok) return error('Prévia DrChat indisponível.',503);
  try {
   const payload=parseDrchatPayload(await readBoundedJson(response),query);
   return NextResponse.json(payload,{headers});
  } catch { return error('Resposta DrChat inconsistente.',502); }
 } catch { return error('Não foi possível consultar a prévia DrChat.',503); }
}
