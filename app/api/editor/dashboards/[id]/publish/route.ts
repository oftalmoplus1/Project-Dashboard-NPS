import { NextResponse } from 'next/server';
import { cookies } from 'next/headers';
import { SESSION_COOKIE } from '@/lib/server/auth-session';
import { verifySupabaseUser } from '@/lib/server/verify-supabase-user';
import { allowedMutationOrigin } from '@/lib/server/public-origin';
import { getSupabaseServerConfig } from '@/lib/server/supabase-config';
import { parseEditorDraftSnapshot } from '@/lib/editor-layout-v3-proposal';
import { localToday } from '@/lib/call-chart-data';
import { reviewDrchatOperationalCandidate } from '@/lib/drchat-operational-candidate';
import { assessEditorPublication } from '@/lib/editor-publication-eligibility';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const noStore = { 'Cache-Control': 'private, no-store', 'Vary':'Cookie' };
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const fail = (status: number, error: string) =>
 NextResponse.json({ error }, { status, headers: noStore });
type Context = { params: Promise<{ id: string }> };

async function rpc(token: string, name: string, body: Record<string, unknown>) {
 const { url, publishableKey } = getSupabaseServerConfig();
 return fetch(url + '/rest/v1/rpc/' + name, {
  method: 'POST',
  headers: { apikey: publishableKey, Authorization: 'Bearer ' + token,
   Accept: 'application/json', 'Content-Type': 'application/json' },
  body: JSON.stringify(body),
  cache: 'no-store', redirect:'error',
  signal: AbortSignal.timeout(12000)
 });
}

/** First publication only. The DB owns the atomic snapshot and CAS. */
export async function POST(request: Request, context: Context) {
 try {
  if (!allowedMutationOrigin(request)) return fail(403, 'Origem inválida.');
 } catch {
  return fail(503, 'Origem pública configurada incorretamente.');
 }
 if (!request.headers.get('content-type')?.toLowerCase().startsWith('application/json')) {
  return fail(415, 'Formato inválido.');
 }
 const indicated = Number(request.headers.get('content-length'));
 if (Number.isFinite(indicated) && indicated > 1024) return fail(413, 'Requisição excessiva.');
 const { id } = await context.params;
 if (!uuid.test(id)) return fail(400, 'Dashboard inválido.');

 let input: unknown;
 try {
  const raw = await request.text();
  if (Buffer.byteLength(raw, 'utf8') > 1024) return fail(413, 'Requisição excessiva.');
  input = JSON.parse(raw);
 } catch { return fail(400, 'JSON inválido.'); }
 if (!input || typeof input !== 'object' || Array.isArray(input)) return fail(400, 'Dados inválidos.');
 const body = input as Record<string, unknown>;
 if (Object.keys(body).sort().join(',') !== 'publicationRevision,revision'
  || !Number.isSafeInteger(body.revision) || (body.revision as number) < 1
  || body.publicationRevision !== 0) {
  return fail(400, 'Revisões inválidas para primeira publicação.');
 }

 const token = (await cookies()).get(SESSION_COOKIE)?.value;
 if (!token) return fail(401, 'Sessão necessária.');
 try {
  const user = await verifySupabaseUser(token);
  if (!user || user.role !== 'administrador') return fail(403, 'Somente administradores.');

  // Preflight is advisory and never substitutes for the DB transaction.
  // Registry is intentionally empty until a real published renderer is tested.
  const snapshotResponse = await rpc(token, 'dashboard_editor_layout_ler',
   { p_dashboard_id: id });
  if (!snapshotResponse.ok) {
   return fail(snapshotResponse.status === 403 ? 403 : 503, 'Rascunho indisponível.');
  }
  const rows: unknown = await snapshotResponse.json();
  if (!Array.isArray(rows) || rows.length !== 1) return fail(502, 'Rascunho inconsistente.');
  const snapshot = parseEditorDraftSnapshot({
   revision: rows[0]?.revisao, blocks: rows[0]?.blocos
  },localToday(new Date()),true);
  if (!snapshot) return fail(502, 'Rascunho inconsistente.');
  if (snapshot.revision !== body.revision) {
   return fail(409, 'O layout foi alterado. Recarregue antes de publicar.');
  }
  const assessment = assessEditorPublication(snapshot.blocks);
  const drchatEnabled=process.env.DRCHAT_OPERATIONAL_PUBLISH_ENABLED==='true' && process.env.DRCHAT_OPERATIONAL_READ_ENABLED==='true' && process.env.DRCHAT_DRAFT_V3_ENABLED==='true';
  const candidate=drchatEnabled?reviewDrchatOperationalCandidate(snapshot.blocks,localToday(new Date())):null;
  if (!assessment.eligible && !candidate?.readyForReview) {
   return NextResponse.json({
    error: 'Publicação bloqueada até homologação dos componentes.',
    issues: candidate && snapshot.blocks.some(b=>b.source==='drchat_conversas') ? candidate.issues : assessment.issues
   }, { status: 409, headers: noStore });
  }

  // Even if the application registry gains a renderer later, the DB has
  // an independent empty allowlist until the same renderer is homologated.
  const response = await rpc(token, 'dashboard_editor_publicar_primeira_versao', {
   p_dashboard_id: id,
   p_revisao_layout: body.revision,
   p_revisao_publicacao: body.publicationRevision
  });
  if (!response.ok) {
   const data: unknown = await response.json().catch(() => null);
   const code = data && typeof data === 'object' && 'code' in data
    ? (data as { code?: unknown }).code : null;
   if (code === '40001') return fail(409, 'Revisão alterada. Recarregue e revise.');
   if (code === 'P0002') return fail(409, 'Dashboard não disponível para primeira publicação.');
   if (code === '55000') return fail(409, 'Renderizador ainda não homologado.');
   if (code === '42501' || response.status === 403) return fail(403, 'Acesso negado.');
   if (code === '22023') return fail(400, 'Layout inválido.');
   return fail(503, 'Publicação indisponível neste ambiente.');
  }
  const confirmation: unknown = await response.json();
  if (!Array.isArray(confirmation) || confirmation.length !== 1
   || !confirmation[0] || typeof confirmation[0] !== 'object') {
   return fail(502, 'Confirmação da publicação inválida. Consulte o status antes de repetir.');
  }
  const c = confirmation[0] as Record<string, unknown>;
  if (typeof c.versao_id !== 'string' || !uuid.test(c.versao_id)
   || c.numero !== 1 || c.revisao_publicacao !== 1) {
   return fail(502, 'Confirmação da publicação inválida. Consulte o status antes de repetir.');
  }
  return NextResponse.json({ versionId: c.versao_id, version: 1, publicationRevision: 1 },
   { status: 201, headers: noStore });
 } catch {
  return fail(503, 'Publicação não confirmada. Consulte o estado antes de tentar novamente.');
 }
}
