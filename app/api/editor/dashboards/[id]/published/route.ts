import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import { SESSION_COOKIE } from '@/lib/server/auth-session';
import { verifySupabaseUser } from '@/lib/server/verify-supabase-user';
import { getSupabaseServerConfig } from '@/lib/server/supabase-config';
import { parseEditorBlocks } from '@/lib/editor-layout-contract';
import { reviewDrchatOperationalCandidate } from '@/lib/drchat-operational-candidate';
import { localToday } from '@/lib/call-chart-data';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const headers = { 'Cache-Control': 'private, no-store', 'Vary':'Cookie' };
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
type Context = { params: Promise<{ id: string }> };
const fail = (status: number, error: string) =>
 NextResponse.json({ error }, { status, headers });

/** Fase 4E.3: leitura isolada de versao ativa, jamais rascunhos. */
export async function GET(_request: Request, context: Context) {
 const { id } = await context.params;
 if (!UUID.test(id)) return fail(400, 'Identificador inválido.');
 const token = (await cookies()).get(SESSION_COOKIE)?.value;
 if (!token) return fail(401, 'Sessão necessária.');
 try {
  const user = await verifySupabaseUser(token);
  if (!user || (user.role !== 'gestor' && user.role !== 'administrador')) {
   return fail(403, 'Acesso não autorizado.');
  }
  const { url, publishableKey } = getSupabaseServerConfig();
  const response = await fetch(url + '/rest/v1/rpc/dashboard_editor_versao_ativa', {
   method: 'POST',
   headers: {
    apikey: publishableKey, Authorization: 'Bearer ' + token,
    'Content-Type': 'application/json', Accept: 'application/json'
   },
   body: JSON.stringify({ p_dashboard_id: id }),
   cache: 'no-store',redirect:'error',
   signal: AbortSignal.timeout(12000)
  });
  if (!response.ok) {
   return fail(response.status === 401 || response.status === 403 ? 403 : 503,
    'Versão publicada indisponível ou acesso negado.');
  }
  const data: unknown = await response.json();
  if (!Array.isArray(data) || data.length === 0) {
   return fail(404, 'Dashboard indisponível.');
  }
  if (data.length !== 1 || !data[0] || typeof data[0] !== 'object') {
   return fail(502, 'Resposta de versão inválida.');
  }
  const value = data[0] as Record<string, unknown>;
  if (typeof value.versao_id !== 'string' || !UUID.test(value.versao_id)
   || !Number.isSafeInteger(value.numero) || (value.numero as number) < 1
   || !Number.isSafeInteger(value.revisao_publicacao)
   || (value.revisao_publicacao as number) < 0) {
   return fail(502, 'Metadados de versão inválidos.');
  }
  let blocks = parseEditorBlocks(value.blocos);
  if(!blocks&&process.env.DRCHAT_OPERATIONAL_READ_ENABLED==='true'){
   const candidate=reviewDrchatOperationalCandidate(value.blocos,localToday(new Date()));
   if(candidate.readyForReview)blocks=candidate.plan.blocks;
  }
  if (!blocks || blocks.length === 0) return fail(502, 'Versão publicada inválida.');
  return NextResponse.json({
   versionId: value.versao_id, version: value.numero,
   publicationRevision: value.revisao_publicacao, blocks
  }, { headers });
 } catch {
  return fail(503, 'Não foi possível consultar a versão publicada.');
 }
}
