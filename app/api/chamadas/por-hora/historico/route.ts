import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import { SESSION_COOKIE } from '@/lib/server/auth-session';
import { verifySupabaseUser } from '@/lib/server/verify-supabase-user';
import { getSupabaseServerConfig } from '@/lib/server/supabase-config';
import { localToday } from '@/lib/call-chart-data';
import { historyWindow, parseHourlyHistory } from '@/lib/hourly-history';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
const headers = {'Cache-Control':'private, no-store'};
export async function GET(request: Request) {
  const params = new URL(request.url).searchParams;
  const range = {start:params.get('start')??'',end:params.get('end')??''};
  const today = localToday(new Date());
  try { historyWindow(range,today); }
  catch { return NextResponse.json({error:'Período inválido.'},{status:400,headers}); }
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  if (!token) return NextResponse.json({error:'Sessão necessária.'},{status:401,headers});
  try {
    if ((await verifySupabaseUser(token))?.role !== 'administrador')
      return NextResponse.json({error:'Acesso não autorizado.'},{status:403,headers});
    const {url,publishableKey} = getSupabaseServerConfig();
    const response = await fetch(url+'/rest/v1/rpc/dashboard_chamadas_hora_historico',{
      method:'POST',headers:{apikey:publishableKey,Authorization:'Bearer '+token,
        'Content-Type':'application/json',Accept:'application/json'},
      body:JSON.stringify({p_inicio:range.start,p_fim:range.end}),
      cache:'no-store',signal:AbortSignal.timeout(15000),
    });
    if (response.status===401 || response.status===403)
      return NextResponse.json({error:'Acesso não autorizado.'},{status:403,headers});
    if (!response.ok) return NextResponse.json({error:'Histórico horário indisponível.'},{status:503,headers});
    try {
      const parsed = parseHourlyHistory({rows:await response.json()},range,today);
      return NextResponse.json({...parsed,asOf:today},{headers});
    } catch {
      return NextResponse.json({error:'Histórico horário inconsistente.'},{status:502,headers});
    }
  } catch {
    return NextResponse.json({error:'Não foi possível consultar o histórico horário.'},{status:503,headers});
  }
}
