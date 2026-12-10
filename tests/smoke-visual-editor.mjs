import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';

if (!process.env.PLAYWRIGHT_MODULE) throw new Error('Required PLAYWRIGHT_MODULE');
const { chromium } = await import(pathToFileURL(process.env.PLAYWRIGHT_MODULE).href);

const drchatEnabled=process.env.DRCHAT_DRAFT_V3_ENABLED==='true';
const publishEnabled=drchatEnabled&&process.env.DRCHAT_TEST_PUBLICATION_ENABLED==='true';
const draftId = '00000000-0000-4000-8000-000000000099';
const publishedId = '00000000-0000-4000-8000-000000000088';
const drafts = [
 { id: draftId, nome: 'Dashboard de teste', descricao: '', estado: 'rascunho',
   topico_slug: 'call-center', topico_nome: 'Call Center', criado_em: '2026-11-24T12:00:00Z' },
 { id: publishedId, nome: 'Dashboard publicado', descricao: '', estado: 'publicado',
   topico_slug: 'call-center', topico_nome: 'Call Center', criado_em: '2026-11-24T12:00:00Z' }
];
const operationalVersion='00000000-0000-4000-8000-000000000188';
const operationalBlocks=[
 {id:'op-count',kind:'kpi',title:'Iniciadas',x:0,y:0,w:4,h:2,metric:'iniciadas',drchatConfig:{dimension:'total'}},
 {id:'op-rate',kind:'kpi',title:'Conclusão',x:4,y:0,w:4,h:2,metric:'taxa_conclusao_pct',drchatConfig:{dimension:'total'}},
 {id:'op-platform',kind:'bar',title:'Plataforma',x:0,y:2,w:6,h:5,metric:'iniciadas',drchatConfig:{dimension:'plataforma',sortBy:'metric',direction:'desc',limit:'all'}}
].map(b=>({...b,source:'drchat_conversas',text:'',chartOrientation:'vertical',drchatConfig:{version:1,range:{start:'2026-11-09',end:'2026-12-08'},selection:{mode:'all'},...b.drchatConfig}}));
let operationalAcl=true,operationalCalls=0,operationalBad=false;
let publicationCalls=0,actualPublished=false,aclRevision=0,aclGranted=false;
const managerId='00000000-0000-4000-8000-000000000002';
let teamCalls = 0;
let drchatCalls = 0;
let drchatFailure = false;
let catalogCalls = 0;
let navigationTopicCalls = 0;
let unexpectedQueries = 0;
let layoutReads = 0;
let layoutWrites = 0;
let denyLayoutWrites = false;
let snapshotCalls = 0;
let snapshotFailure = false;
let savedRevision = 0;
let savedBlocks = [];
// Simulate PostgreSQL jsonb object normalization: unlike a JS object or the
// old RPC mock, jsonb is free to return nested keys in a different order.
function jsonbRoundTrip(value) {
 if (Array.isArray(value)) return value.map(jsonbRoundTrip);
 if (value === null || typeof value !== 'object') return value;
 return Object.fromEntries(Object.entries(value)
  .sort(([a],[b])=>Buffer.byteLength(a)-Buffer.byteLength(b)
    || Buffer.compare(Buffer.from(a),Buffer.from(b)))
  .map(([key,entry])=>[key,jsonbRoundTrip(entry)]));
}

const upstream = createServer(async (req, res) => {
 const url = new URL(req.url ?? '/', 'http://127.0.0.1');
 const send = (status, value) => {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(value));
 };
 if (req.headers.apikey !== 'visual-test-only') return send(401, {});
 const token = req.headers.authorization;
 if (url.pathname === '/auth/v1/user') {
  if (token === 'Bearer visual-admin') return send(200, {
   id: '00000000-0000-4000-8000-000000000001',
   app_metadata: { dashboard_role: 'admin' }
  });
  if (token === 'Bearer visual-manager') return send(200, {
   id: '00000000-0000-4000-8000-000000000002',
   app_metadata: { dashboard_role: 'manager' }, user_metadata: { dashboard_role: 'admin' }
  });
  return send(401, {});
 }
 // The existing AppShell loads authorized navigation topics on /fontes.
 if (url.pathname === '/rest/v1/rpc/dashboard_catalogo_listar_topicos' && req.method === 'POST') {
  if (token !== 'Bearer visual-admin') return send(403, {});
  let raw = '';
  for await (const chunk of req) raw += chunk;
  if (raw !== '{}') { unexpectedQueries++; return send(400, {}); }
  navigationTopicCalls++;
  return send(200, []);
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_catalogo_listar_personalizados') {
  if (token !== 'Bearer visual-admin') return send(403, {});
  catalogCalls++;
  return send(200, drafts);
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_editor_layout_ler') {
  if (token !== 'Bearer visual-admin') return send(403, { code: '42501' });
  layoutReads++;
  return send(200, [{ revisao: savedRevision, blocos: savedBlocks }]);
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_editor_layout_salvar') {
  if (token !== 'Bearer visual-admin' || denyLayoutWrites) return send(403, { code: '42501' });
  let raw = '';
  for await (const chunk of req) raw += chunk;
  const body = JSON.parse(raw);
  if (body.p_dashboard_id !== draftId || !Array.isArray(body.p_blocos)) {
   return send(400, { code: '22023' });
  }
  if (body.p_revisao_esperada !== savedRevision) return send(409, { code: '40001' });
  savedRevision++;
  savedBlocks = jsonbRoundTrip(body.p_blocos);
  layoutWrites++;
  return send(200, [{ revisao: savedRevision, blocos: savedBlocks }]);
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_drchat_listar_monitoramentos'&&req.method==='POST'){
  let raw='';for await(const chunk of req)raw+=chunk;
  if(raw!=='{}'){unexpectedQueries++;return send(400,{});}
  if(!['Bearer visual-admin','Bearer visual-manager'].includes(token))return send(403,{});
  const rows=[];
  if(operationalAcl||token==='Bearer visual-admin')rows.push({id:publishedId,nome:'DrChat publicado',topicSlug:'call-center',topicName:'Call Center',position:5});
  if(actualPublished&&(aclGranted||token==='Bearer visual-admin'))rows.push({id:draftId,nome:'Quantitativo',topicSlug:'call-center',topicName:'Call Center',position:6});
  return send(200,rows);
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_editor_publicar_primeira_versao'&&req.method==='POST'){
  let raw='';for await(const chunk of req)raw+=chunk;
  const q=JSON.parse(raw);publicationCalls++;
  if(token!=='Bearer visual-admin'||!publishEnabled||actualPublished||q.p_dashboard_id!==draftId||q.p_revisao_layout!==savedRevision||q.p_revisao_publicacao!==0)return send(400,{code:'40001'});
  if(savedBlocks.length!==8||savedBlocks.some(b=>b.metric.endsWith('_media_seg')||b.drchatConfig.dimension==='equipe'))return send(400,{code:'55000'});
  actualPublished=true;
  return send(200,[{versao_id:operationalVersion,numero:1,revisao_publicacao:1}]);
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_drchat_acl_ler'&&req.method==='POST'){
  let raw='';for await(const chunk of req)raw+=chunk;
  if(token!=='Bearer visual-admin'||!actualPublished||JSON.parse(raw).p_dashboard_id!==draftId)return send(403,{code:'42501'});
  return send(200,{revision:aclRevision,users:[{id:managerId,email:'manager@example.test',manager:true,granted:aclGranted}]});
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_drchat_acl_alterar'&&req.method==='POST'){
  let raw='';for await(const chunk of req)raw+=chunk;
  const q=JSON.parse(raw);
  if(token!=='Bearer visual-admin'||!actualPublished||q.p_dashboard_id!==draftId||q.p_usuario_id!==managerId||typeof q.p_conceder!=='boolean')return send(403,{code:'42501'});
  if(q.p_revisao_permissoes!==aclRevision)return send(409,{code:'40001'});
  if(aclGranted!==q.p_conceder){aclGranted=q.p_conceder;aclRevision++;}
  return send(200,aclRevision);
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_editor_versao_ativa'&&req.method==='POST'){
  let raw='';for await(const chunk of req)raw+=chunk;
  const q=JSON.parse(raw);
  if(q.p_dashboard_id!==publishedId||!operationalAcl)return send(200,[]);
  if(!['Bearer visual-admin','Bearer visual-manager'].includes(token))return send(403,{});
  return send(200,[{versao_id:operationalVersion,numero:1,revisao_publicacao:1,blocos:operationalBlocks}]);
 }
 if(url.pathname==='/rest/v1/rpc/dashboard_drchat_indicador_operacional'&&req.method==='POST'){
  operationalCalls++;
  let raw='';for await(const chunk of req)raw+=chunk;
  const q=JSON.parse(raw);
  if(Object.keys(q).sort().join(',')!=='p_bloco_id,p_dashboard_id,p_versao_id'){unexpectedQueries++;return send(400,{});}
  const b=operationalBlocks.find(b=>b.id===q.p_bloco_id);
  if(!operationalAcl||!['Bearer visual-admin','Bearer visual-manager'].includes(token)||q.p_dashboard_id!==publishedId||q.p_versao_id!==operationalVersion||!b)return send(403,{});
  const t=new Date();
  return send(200,{version:1,dashboardId:publishedId,versionId:operationalVersion,blockId:b.id,metric:b.metric,dimension:b.drchatConfig.dimension,start:'2026-11-09',end:'2026-12-08',
   consultedAt:t.toISOString(),checkpoint:new Date(t.getTime()-300000).toISOString(),total:{observed:4,value:operationalBad?999:b.metric==='taxa_conclusao_pct'?75:4},groups:b.kind==='bar'?[{key:'whatsapp',observed:3,value:3},{key:'webchat',observed:1,value:1}]:[]});
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_drchat_equipes_administrativas' && req.method==='POST') {
  if(token!=='Bearer visual-admin'||!drchatEnabled)return send(403,{code:'42501'});
  let raw='';for await(const chunk of req)raw+=chunk;
  if(raw!=='{}'){unexpectedQueries++;return send(400,{code:'22023'});}
  teamCalls++;return send(200,[{id:'team-a',nome:'Equipe A'},{id:'team-b',nome:'Equipe B'},{id:'team-zero',nome:'Equipe sem movimento'}]);
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_drchat_indicadores_diagnostico' && req.method==='POST') {
  if(token!=='Bearer visual-admin'||!drchatEnabled)return send(403,{code:'42501'});
  let raw='';for await(const chunk of req)raw+=chunk;
  const q=JSON.parse(raw);
  drchatCalls++;
  if(drchatFailure)return send(503,{});
  const metrics={iniciadas:2,concluidas:1,pendentes:1,em_andamento:0,outras:0,taxa_conclusao_pct:50,
   tme_n:1,tme_soma_seg:0,tme_media_seg:0,tma_n:1,tma_soma_seg:93600,tma_media_seg:93600,
   resposta_n:0,resposta_soma_seg:null,resposta_media_seg:null};
  const key={equipe:'equipe:team-a',plataforma:'whatsapp',origem:'contato'}[q.p_dimensao];
  if(!['total','equipe','plataforma','origem'].includes(q.p_dimensao)||q.p_inicio!=='2026-05-26'||q.p_fim!=='2026-05-31'){
   unexpectedQueries++;return send(400,{code:'22023'});
  }
  return send(200,{versao:1,finalidade:'diagnostico_administrativo',publicacao_permitida:false,cobertura_homologada:false,
   duracoes_homologadas:false,aviso:'Contagens observadas; ausencia de registros nao comprova zero operacional.',
   inicio:q.p_inicio,fim:q.p_fim,fuso:'America/Sao_Paulo',referencia_temporal:'created_at',situacao:'estado_atual',
   consultado_em:new Date().toISOString(),checkpoint_historico:'2026-06-15T10:55:00+00:00',checkpoint_incremental:null,
   dimensao:q.p_dimensao,total:metrics,grupos:key?[{chave:key,nome:'Grupo sintético',metricas:metrics}]:[]});
 }
 if (url.pathname === '/rest/v1/rpc/dashboard_ligsim_filas_ativas') {
  if (token !== 'Bearer visual-admin') return send(403, { code:'42501' });
  snapshotCalls++;
  if (snapshotFailure) return send(503, { error: 'Source unavailable' });
  const updated_at = new Date().toISOString();
  return send(200, {
   snapshotKind:'latest_successful_batch',sourceUpdatedAt:updated_at,
   rows:[
    {id:1,name:'Fila Alpha',received:10,answered:7,abandon_less_30s:1,
     abandon_more_30s:2,waiting_calls:0,tma:null,tme:null,updated_at},
    {id:2,name:'Fila Zero',received:0,answered:0,abandon_less_30s:0,
     abandon_more_30s:0,waiting_calls:0,tma:null,tme:null,updated_at},
   ],
  });
 }
 unexpectedQueries++;
 return send(500, { error: 'Editor must not read unapproved data or write drafts' });
});
await new Promise(resolve => upstream.listen(0, '127.0.0.1', resolve));

const port = 3226;
const origin = `http://127.0.0.1:${port}`;
const editorUrl = origin + '/editor/dashboards/' + draftId;
const app = spawn(process.execPath,
 ['node_modules/next/dist/bin/next', 'start', '-H', '127.0.0.1', '-p', String(port)],
 { env: {
  ...process.env, NODE_ENV: 'production', NEXT_TELEMETRY_DISABLED: '1',
  SUPABASE_URL: `http://127.0.0.1:${upstream.address().port}`,
  SUPABASE_PUBLISHABLE_KEY: 'visual-test-only', APP_ORIGIN: origin,
  DRCHAT_DRAFT_V3_ENABLED:drchatEnabled?'true':'false',
  DRCHAT_ADMIN_PREVIEW_ENABLED:drchatEnabled?'true':'false',
  DRCHAT_OPERATIONAL_READ_ENABLED:drchatEnabled?'true':'false',
  DRCHAT_OPERATIONAL_PUBLISH_ENABLED:publishEnabled?'true':'false',
 }, stdio: ['ignore', 'pipe', 'pipe'] }
);
let logs = '';
for (const stream of [app.stdout, app.stderr]) {
 stream.on('data', chunk => { logs = (logs + chunk).slice(-12000); });
}
let browser;
let page;
let passed = 0;
async function check(name, fn) {
 await fn();
 passed++;
 console.log(`ok ${passed} - ${name}`);
}

try {
 let ready = false;
 for (let attempt = 0; attempt < 100; attempt++) {
  if (app.exitCode !== null) throw new Error('Server exited during startup');
  try {
   const response = await fetch(origin + '/api/catalogo/fontes-editor');
   if (response.status === 401) { ready = true; break; }
  } catch { /* startup */ }
  await delay(100);
 }
 assert.ok(ready, 'Next must start');

 browser = await chromium.launch({ headless: true });
 const context = await browser.newContext({
  viewport: { width: 1536, height: 1100 }, locale: 'pt-BR', reducedMotion: 'reduce'
 });
 page = await context.newPage();
 page.setDefaultTimeout(12000);
 const errors = [];
 page.on('pageerror', error => errors.push(error.message));

 await check('layout API denies unauthenticated access and forged manager roles', async () => {
  const route = origin + '/api/editor/dashboards/' + draftId + '/layout';
  const base = { method: 'GET', signal: AbortSignal.timeout(10000) };
  const unauth = await fetch(route, base);
  assert.equal(unauth.status, 401);
  const bad = await fetch(route, {
   ...base, headers: { Cookie: 'dashboard_tools_access_token=visual-manager' }
  });
  assert.equal(bad.status, 403);
  assert.equal(layoutReads, 0);
  assert.equal(layoutWrites, 0);
  const put = await fetch(route, {
   method: 'PUT', headers: {
    Cookie: 'dashboard_tools_access_token=visual-manager',
    'Content-Type': 'application/json',
   }, body: JSON.stringify({ revision: 0, blocks: [] }),
   signal: AbortSignal.timeout(10000),
  });
  assert.equal(put.status, 403);
  assert.equal(layoutWrites, 0);
 });
 await check('layout API rejects cross-origin PUT and arbitrary block fields', async () => {
  const route = origin + '/api/editor/dashboards/' + draftId + '/layout';
  const cookie = 'dashboard_tools_access_token=visual-admin';
  const crossSite = await fetch(route, {
   method: 'PUT',
   headers: { Cookie: cookie, Origin: 'https://attacker.example',
    'Content-Type': 'application/json', 'Sec-Fetch-Site': 'cross-site' },
   body: JSON.stringify({ revision: 0, blocks: [] }),
   signal: AbortSignal.timeout(10000),
  });
  assert.equal(crossSite.status, 403);
  const extra = await fetch(route, {
   method: 'PUT', headers: { Cookie: cookie, 'Content-Type': 'application/json' },
   body: JSON.stringify({ revision: 0, blocks: [{
    id:'local-1',kind:'kpi',title:'X',x:0,y:0,w:3,h:2,source:null,
    metric:'',chartOrientation:'vertical',text:'',sql:'SELECT * FROM auth.users'
   }] }),
   signal: AbortSignal.timeout(10000),
  });
  assert.equal(extra.status, 400);
  assert.equal(layoutWrites, 0);
 });
 await check('anonymous cannot open editor by URL', async () => {
  await page.goto(editorUrl);
  assert.match(page.url(), /\/login/);
  assert.equal(catalogCalls, 0);
 });
 await context.addCookies([{
  name: 'dashboard_tools_access_token', value: 'visual-manager',
  domain: '127.0.0.1', path: '/', httpOnly: true, sameSite: 'Lax'
 }]);
 await check('manager cannot open editor even with forged user_metadata', async () => {
  const response = await page.goto(editorUrl);
  assert.equal(response.status(), 404);
  assert.equal(catalogCalls, 0);
 });
 await context.addCookies([{
  name: 'dashboard_tools_access_token', value: 'visual-admin',
  domain: '127.0.0.1', path: '/', httpOnly: true, sameSite: 'Lax'
 }]);
 await check('DrChat appears in the metadata catalog without querying operational data', async () => {
  const before = unexpectedQueries;
  const topicsBefore = navigationTopicCalls;
  const [navigationResponse, topicsResponse] = await Promise.all([
   page.goto(origin + '/fontes'),
   page.waitForResponse(response => new URL(response.url()).pathname === '/api/catalogo/topicos')
  ]);
  assert.equal(navigationResponse.status(), 200);
  assert.equal(topicsResponse.status(), 200);
  assert.ok(navigationTopicCalls > topicsBefore, 'Only existing sidebar navigation lookup is allowed');
  const card = page.locator('article').filter({ has: page.getByRole('heading', { name: 'Atendimento Digital — DrChat', exact: true }) });
  await card.waitFor();
  assert.equal(await card.getByText('Consulta desabilitada', { exact: true }).count(), 1);
  assert.equal(await card.getByText('Taxa de conclusão', { exact: true }).count(), 1);
  assert.match(await card.innerText(), /Cobertura histórica incompleta/);
  assert.equal(unexpectedQueries, before);
  assert.equal(layoutWrites, 0);
 });
 await check('layout cannot persist DrChat before its renderer and contract are approved', async () => {
  const response = await fetch(origin + '/api/editor/dashboards/' + draftId + '/layout', {
   method: 'PUT', headers: { Cookie: 'dashboard_tools_access_token=visual-admin', 'Content-Type': 'application/json' },
   body: JSON.stringify({ revision: 0, blocks: [{
    id: 'local-drchat', kind: 'kpi', title: 'DrChat', x: 0, y: 0, w: 3, h: 2,
    source: 'drchat_conversas', metric: 'iniciadas', chartOrientation: 'vertical', text: ''
   }] }), signal: AbortSignal.timeout(10000),
  });
  assert.equal(response.status, 400);
  assert.equal(layoutWrites, 0);
 });
 await check('published and unknown dashboard IDs stay inaccessible', async () => {
  assert.equal((await page.goto(origin + '/editor/dashboards/' + publishedId)).status(), 404);
  assert.equal((await page.goto(origin + '/editor/dashboards/00000000-0000-4000-8000-000000000077')).status(), 404);
  assert.equal((await page.goto(origin + '/editor/dashboards/not-a-uuid')).status(), 404);
 });
 await check('admin loads existing draft with 3 panels and controlled autosave', async () => {
  assert.equal((await page.goto(editorUrl)).status(), 200);
  await page.getByTestId('visual-editor').waitFor();
  await page.getByRole('complementary', { name: 'Catálogo de componentes' }).waitFor();
  await page.getByRole('main').getByTestId('editor-canvas').waitFor();
  await page.getByRole('complementary', { name: 'Propriedades do componente' }).waitFor();
  assert.match(await page.getByRole('heading', { name: 'Dashboard de teste' }).innerText(), /Dashboard de teste/);
  await page.getByRole('status').filter({ hasText: /Sem alterações pendentes/i }).waitFor();
  assert.equal(await page.getByRole('button', { name: 'Salvar agora' }).isDisabled(), true);
  assert.equal(await page.getByRole('button', { name: 'Publicar', exact: true }).isDisabled(), true);
 });
 await check('phase 4E precheck blocks publication without network writes', async () => {
  const precheck = page.getByTestId('publication-precheck');
  await precheck.waitFor();
  assert.match(await precheck.innerText(), /Pré-validação para publicação/);
  assert.match(await precheck.innerText(), /Adicione pelo menos um componente/);
  assert.equal(await page.getByRole('button', { name: 'Publicar', exact: true }).isDisabled(), true);
  assert.equal(layoutWrites, 0, 'a local publication precheck must never write a draft');
 });
 await check('theme preference survives F5 on the standalone editor', async () => {
  await page.evaluate(() => localStorage.setItem('dashboard-theme','dark'));
  await page.reload();
  await page.getByTestId('visual-editor').waitFor();
  assert.equal(await page.evaluate(() => document.documentElement.dataset.theme), 'dark');
  assert.equal(await page.evaluate(() =>
   getComputedStyle(document.documentElement).colorScheme), 'dark');
  await page.evaluate(() => localStorage.setItem('dashboard-theme','light'));
  await page.reload();
  await page.getByTestId('visual-editor').waitFor();
  assert.equal(await page.evaluate(() => document.documentElement.dataset.theme), 'light');
  assert.equal(await page.evaluate(() =>
   getComputedStyle(document.documentElement).colorScheme), 'light');
  assert.equal(layoutWrites, 0, 'switching themes must not save dashboard layout');
 });
 await check('catalog has all 8 requested component types', async () => {
  const catalog = page.getByRole('complementary', { name: 'Catálogo de componentes' });
  const expected = ['Cartão KPI', 'Linhas', 'Barras', 'Área', 'Pizza', 'Rosca', 'Tabela', 'Texto'];
  for (const name of expected) {
   assert.equal(await catalog.getByRole('button', { name: new RegExp('^' + name) }).count(), 1);
  }
 });
 await check('click adds KPI and lines without overlapping', async () => {
  const catalog = page.getByRole('complementary', { name: 'Catálogo de componentes' });
  await catalog.getByRole('button', { name: /^Cartão KPI/ }).click();
  await catalog.getByRole('button', { name: /^Linhas/ }).click();
  const cards = page.getByTestId('editor-block');
  assert.equal(await cards.count(), 2);
  const precheck = page.getByTestId('publication-precheck');
  assert.match(await precheck.innerText(), /Selecione uma fonte de dados/);
  assert.equal(await page.getByRole('button', { name: 'Publicar', exact: true }).isDisabled(), true);
  const frames = await cards.evaluateAll(items => items.map(item => {
   const r = item.getBoundingClientRect();
   return { x: r.x, y: r.y, w: r.width, h: r.height };
  }));
  const [a,b] = frames;
  assert.equal(a.x < b.x + b.w && a.x + a.w > b.x
   && a.y < b.y + b.h && a.y + a.h > b.y, false);
 });
 await check('selected chart can change title and candidate source locally', async () => {
  await page.getByLabel('Título do componente').fill('Chamadas por período');
  await page.getByLabel('Fonte candidata').selectOption('relatorio_chamadas');
  await page.getByLabel('Indicador candidato').selectOption('quantidade_chamadas');
  assert.equal(await page.getByTestId('editor-block').last().getByText('Chamadas por período').count(), 1);
  assert.match(await page.getByTestId('editor-block').last().innerText(), /Sem dados reais/);
 });
 await check('text component can be added and edited', async () => {
  const catalog = page.getByRole('complementary', { name: 'Catálogo de componentes' });
  await catalog.getByRole('button', { name: /^Texto/ }).click();
  await page.getByLabel('Conteúdo do texto').fill('Resumo do atendimento');
  assert.match(await page.getByTestId('editor-block').last().innerText(), /Resumo do atendimento/);
 });
 await check('undo, redo, remove and preview operate on local state', async () => {
  await page.getByRole('button', { name: 'Remover do layout local' }).click();
  assert.equal(await page.getByTestId('editor-block').count(), 2);
  await page.getByRole('button', { name: 'Desfazer' }).click();
  assert.equal(await page.getByTestId('editor-block').count(), 3);
  await page.getByRole('button', { name: 'Refazer' }).click();
  assert.equal(await page.getByTestId('editor-block').count(), 2);
  await page.getByRole('button', { name: 'Pré-visualizar' }).click();
  assert.equal(await page.getByRole('complementary', { name: 'Catálogo de componentes' }).isVisible(), false);
  await page.getByRole('button', { name: 'Voltar à edição' }).click();
 });
 await check('existing cards can be dragged without overlap and resized', async () => {
  const card = page.getByTestId('editor-block').last();
  await card.click();
  const before = await card.getAttribute('style');
  const handle = card.getByRole('button', { name: 'Mover Chamadas por período' });
  await handle.dragTo(page.getByTestId('editor-canvas'), { targetPosition: { x: 140, y: 340 } });
  const moved = await card.getAttribute('style');
  assert.notEqual(moved, before, 'drag should move the card in the grid');

  await page.getByRole('button', { name: 'Aumentar largura' }).click();
  const widened = await card.getAttribute('style');
  assert.notEqual(widened, moved, 'inspector should resize the card');

  const resizeHandle = card.getByRole('button', { name: 'Redimensionar Chamadas por período' });
  const frame = await resizeHandle.boundingBox();
  assert.ok(frame);
  await page.mouse.move(frame.x + frame.width / 2, frame.y + frame.height / 2);
  await page.mouse.down();
  await page.mouse.move(frame.x + frame.width / 2, frame.y + frame.height / 2 + 80, { steps: 5 });
  await page.mouse.up();
  const resized = await card.getAttribute('style');
  assert.notEqual(resized, widened, 'pointer handle should resize the card height');

  const frames = await page.getByTestId('editor-block').evaluateAll(items => items.map(item => {
   const rect = item.getBoundingClientRect();
   return { x: rect.x, y: rect.y, w: rect.width, h: rect.height };
  }));
  for (let i = 0; i < frames.length; i++) for (let j = i + 1; j < frames.length; j++) {
   const a = frames[i], b = frames[j];
   assert.equal(a.x < b.x + b.w && a.x + a.w > b.x
    && a.y < b.y + b.h && a.y + a.h > b.y, false, 'No card may overlap');
  }
 });
 await check('autosave is confirmed and persists after reload', async () => {
  await page.getByRole('status').filter({ hasText: /Sem alterações pendentes/i }).waitFor({ timeout: 15000 });
  assert.ok(layoutWrites > 0);
  assert.equal(savedBlocks.length, 2);
  await page.reload();
  await page.getByTestId('editor-block').first().waitFor();
  assert.equal(await page.getByTestId('editor-block').count(), 2);
  assert.ok(await page.getByTestId('editor-block').last().getByText('Chamadas por período').count());
  assert.ok(layoutReads >= 2);
  assert.equal(unexpectedQueries, 0);
  assert.ok(catalogCalls > 0);
 });
 await check('listar_filas preview reuses existing admin RPC and clears stale values on errors', async () => {
  const endpoint = origin + '/api/chamadas/filas';
  const anonymous = await fetch(endpoint);
  assert.equal(anonymous.status,401);
  const manager = await fetch(endpoint,{headers:{Cookie:'dashboard_tools_access_token=visual-manager'}});
  assert.equal(manager.status,403);
  const first = page.getByTestId('editor-block').first();
  await first.click();
  await page.getByLabel('Fonte candidata').selectOption('listar_filas');
  const snapshot = first.getByTestId('editor-queue-snapshot');
  await snapshot.waitFor();
  assert.match(await snapshot.innerText(),/última coleta/i);
  assert.match(await snapshot.innerText(),/Recebidas/);
  assert.match(await snapshot.innerText(),/Atendidas/);
  assert.match(await snapshot.innerText(),/Abandonadas/);
  assert.ok(snapshotCalls > 0);
  assert.equal(unexpectedQueries,0);
  snapshotFailure = true;
  await page.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
  await first.getByRole('alert').filter({hasText:/Nenhum número anterior/}).waitFor();
  assert.equal(await first.getByTestId('editor-queue-snapshot').count(),0);
  snapshotFailure = false;
  await page.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
  await snapshot.waitFor();
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
 });
 await check('queue component saves selected queues, sorting and limits with reload', async () => {
  const blocks = page.getByTestId('editor-block');
  const first = blocks.first();
  await first.click();
  await page.getByLabel('Filas do componente').selectOption('selected');
  const group=page.getByRole('group',{name:'Filas selecionadas'});
  await group.getByRole('checkbox',{name:'Fila Zero'}).check();
  await group.getByRole('checkbox',{name:'Fila Alpha'}).uncheck();
  await page.getByLabel('Ordenar filas por').selectOption('abandoned');
  await page.getByLabel('Direção da ordenação').selectOption('desc');
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  // A mock that mirrors jsonb key ordering must not cause a false 502.
  assert.deepEqual(Object.keys(savedBlocks[0].queueConfig),
   ['limit','sortBy','direction','selection']);
  assert.deepEqual(savedBlocks[0].queueConfig.selection,{mode:'selected',ids:[2]});
  assert.equal(savedBlocks[0].queueConfig.sortBy,'abandoned');
  assert.equal(savedBlocks[0].queueConfig.direction,'desc');
  assert.match(await first.getByTestId('editor-queue-snapshot').innerText(),/\b0\b/);
  const catalog=page.getByRole('complementary',{name:'Catálogo de componentes'});
  await catalog.getByRole('button',{name:/^Tabela/}).click();
  await page.getByLabel('Fonte candidata').selectOption('listar_filas');
  await page.getByLabel('Quantidade de filas exibidas').selectOption('5');
  await page.getByLabel('Ordenar filas por').selectOption('answered');
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  assert.equal(savedBlocks.length,3);
  assert.equal(savedBlocks[2].queueConfig.limit,5);
  assert.equal(savedBlocks[2].queueConfig.sortBy,'answered');
  await page.reload();
  await page.getByTestId('editor-block').last().waitFor();
  assert.equal(await page.getByTestId('editor-block').count(),3);
  await page.getByTestId('editor-block').last().click();
  assert.equal(await page.getByLabel('Quantidade de filas exibidas').inputValue(),'5');
  assert.equal(await page.getByLabel('Ordenar filas por').inputValue(),'answered');
  await page.getByTestId('editor-block').first().click();
  assert.equal(await page.getByLabel('Filas do componente').inputValue(),'selected');
  assert.equal(await page.getByRole('group',{name:'Filas selecionadas'})
   .getByRole('checkbox',{name:'Fila Zero'}).isChecked(),true);
  assert.equal(unexpectedQueries,0);
 });
 await check('DrChat draft gate, validated properties and autosave',async()=>{
  const cards=page.getByTestId('editor-block');
  await cards.last().click();
  const source=page.getByLabel('Fonte candidata');
  assert.equal(await source.locator('option[value="drchat_conversas"]').count(),drchatEnabled?1:0);
  if (!drchatEnabled) {
   const before=layoutWrites;
   const block={id:'v3',kind:'kpi',title:'DrChat',x:0,y:0,w:3,h:2,source:'drchat_conversas',metric:'iniciadas',chartOrientation:'vertical',text:'',
    drchatConfig:{version:1,range:{start:'2026-05-26',end:'2026-05-31'},selection:{mode:'all'},dimension:'total'}};
   const response=await fetch(origin+'/api/editor/dashboards/'+draftId+'/layout',{
    method:'PUT',headers:{Cookie:'dashboard_tools_access_token=visual-admin','Content-Type':'application/json'},
    body:JSON.stringify({revision:savedRevision,blocks:[block]})});
   assert.equal(response.status,400);
   assert.equal(layoutWrites,before);
   return;
  }
  await source.selectOption('drchat_conversas');
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  const before=layoutWrites;
  await page.getByLabel('Data final DrChat').fill('2026-05-25');
  await page.getByRole('button',{name:'Aplicar configuração DrChat'}).click();
  await page.getByRole('alert').filter({hasText:/Nenhuma configuração inválida/}).waitFor();
  await delay(1300);
  assert.equal(layoutWrites,before);
  await page.getByLabel('Data final DrChat').fill('2026-05-31');
  await page.getByLabel('Indicador candidato').selectOption('tma_media_seg');
  await page.getByLabel('Equipes DrChat').selectOption('selected');
  const teams=page.getByRole('group',{name:'Equipes DrChat selecionadas'});
  await teams.getByRole('checkbox',{name:'Equipe A',exact:true}).check();
  await teams.getByRole('checkbox',{name:'Equipe B',exact:true}).check();
  assert.equal(await teams.getByRole('checkbox',{name:'Equipe sem movimento'}).count(),1);
  assert.ok(teamCalls>0);
  await page.getByLabel('Agrupamento DrChat').selectOption('origem');
  await page.getByLabel('Quantidade DrChat').selectOption('20');
  await page.getByRole('button',{name:'Aplicar configuração DrChat'}).click();
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  const stored=savedBlocks[2];
  assert.equal(stored.metric,'tma_media_seg');
  assert.equal(stored.drchatConfig.range.end,'2026-05-31');
  assert.deepEqual(stored.drchatConfig.selection,{mode:'selected',ids:['team-a','team-b']});
  assert.equal(stored.drchatConfig.dimension,'origem');
  assert.equal(stored.drchatConfig.limit,20);
  assert.equal('queueConfig' in stored,false);
  assert.equal(await page.getByRole('button',{name:'Publicar',exact:true}).isDisabled(),true);
  await page.reload();
  await cards.last().waitFor();
  await cards.last().click();
  assert.equal(await page.getByLabel('Data final DrChat').inputValue(),'2026-05-31');
  assert.equal(await page.getByLabel('Agrupamento DrChat').inputValue(),'origem');
  assert.equal(await page.getByLabel('Indicador candidato').inputValue(),'tma_media_seg');
  assert.equal(unexpectedQueries,0);
 });
 await check('403 save denial explains session or public origin and stays locked', async () => {
  const before = layoutWrites;
  denyLayoutWrites = true;
  await page.getByTestId('editor-block').last().click();
  await page.getByLabel('Título do componente').fill('Origem de salvamento negada');
  await page.getByRole('status').filter({hasText:/Salvamento recusado \(403\)/i})
   .waitFor({timeout:15000});
  assert.equal(layoutWrites,before);
  assert.equal(await page.getByRole('button',{name:'Salvar agora'}).isDisabled(),true);
  denyLayoutWrites = false;
  await page.reload();
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i})
   .waitFor({timeout:15000});
 });
 await check('external save causes 409 and prevents silent overwrites', async () => {
  savedRevision++;
  const writesBefore = layoutWrites;
  const cards = page.getByTestId('editor-block');
  await cards.last().click();
  await page.getByLabel('Título do componente').fill('Alteração em conflito');
  await page.getByRole('status').filter({ hasText: /Outro acesso alterou o rascunho/i }).waitFor({ timeout: 15000 });
  assert.equal(layoutWrites, writesBefore);
  assert.equal(await page.getByRole('button', { name: /^Cartão KPI/ }).isDisabled(), true);
  assert.equal(await page.getByRole('button', { name: 'Salvar agora' }).isDisabled(), true);
  assert.equal(await page.getByRole('button', { name: 'Recarregar do servidor' }).count(), 1);
 });
 await check('DrChat template preview deduplicates requests, shows average tooltip and clears stale results',async()=>{
  if(!drchatEnabled){assert.equal(drchatCalls,0);return;}
  // Only the test fixture is reset to a new, empty draft.
  savedBlocks=[];savedRevision++;
  await page.reload();
  await page.getByRole('button',{name:'Adicionar modelo DrChat'}).click();
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  assert.equal(savedBlocks.length,12);
  assert.equal(drchatCalls,0,'configuration must not query data');
  const before=layoutWrites;
  const callsBefore=drchatCalls;
  await page.getByRole('button',{name:'Pré-visualizar'}).click();
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="editor-drchat-preview"]').length===12);
  assert.equal(drchatCalls-callsBefore,4,'nine KPIs share total query');
  assert.match(await page.getByTestId('editor-drchat-preview').nth(7).innerText(),/26:00:00/);
  assert.match(await page.getByTestId('editor-drchat-preview').nth(8).innerText(),/N\/A/);
  // Real preview reported clipped bars and overlapping KPI labels. Check rendered geometry.
  const geometry=await page.getByTestId('editor-drchat-preview').evaluateAll(previews=>{
   const kpis=previews.slice(0,9).map(el=>{
    const children=Array.from(el.children).map(child=>child.getBoundingClientRect());
    const bounds=el.getBoundingClientRect();
    return {count:children.length,ordered:children.every((r,i)=>i===0||children[i-1].bottom<=r.top+1),
     contained:children.every(r=>r.top>=bounds.top-1&&r.bottom<=bounds.bottom+1)};
   });
   const charts=previews.slice(9,11).map(el=>{
    const area=el.querySelector('[data-testid="drchat-chart-area"]');
    if(!area)return {fit:false};
    const svg=area.querySelector('svg'),r=svg.getBoundingClientRect(),a=area.getBoundingClientRect();
    return {fit:r.height>0&&r.width>0&&r.bottom<=a.bottom+1&&r.right<=a.right+1&&area.scrollHeight<=area.clientHeight+1&&area.scrollWidth<=area.clientWidth+1};
   });
   return {kpis,charts};
  });
  assert.ok(geometry.kpis.every(k=>k.count===3&&k.ordered&&k.contained),JSON.stringify(geometry.kpis));
  assert.equal(geometry.charts.length,2);
  assert.ok(geometry.charts.every(c=>c.fit),JSON.stringify(geometry.charts));
  const line=page.getByTestId('drchat-average-line').first();
  await line.focus();
  assert.ok(await line.getAttribute('aria-label'));
  assert.equal(await line.locator('g').evaluate(el=>getComputedStyle(el).opacity),'1');
  const blocked=await fetch(origin+'/api/editor/dashboards/'+draftId+'/publish',{
   method:'POST',headers:{Cookie:'dashboard_tools_access_token=visual-admin','Content-Type':'application/json'},
   body:JSON.stringify({revision:savedRevision,publicationRevision:0})});
  assert.equal(blocked.status,409);
  const blockedBody=await blocked.json();
  assert.equal(blockedBody.issues[0].code,publishEnabled?'OUTSIDE_RECONCILED_RANGE':'DRCHAT_PREVIEW_ONLY');
  drchatFailure=true;
  await page.getByRole('button',{name:'Atualizar prévia DrChat'}).click();
  await page.getByRole('alert').filter({hasText:/Nenhum valor anterior/}).first().waitFor();
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="editor-drchat-preview"]').length===0);
  drchatFailure=false;
  await page.getByRole('button',{name:'Atualizar prévia DrChat'}).click();
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="editor-drchat-preview"]').length===12);
  await page.getByRole('button',{name:'Voltar à edição'}).click();
  assert.equal(await page.getByTestId('editor-drchat-preview').count(),0);
  assert.equal(layoutWrites,before);
 });
 await check('operational monitor uses published version, rejects forged filters and clears revoked access',async()=>{
  const route=origin+'/api/drchat/operacional/'+publishedId+'?'+new URLSearchParams({versionId:operationalVersion,blockId:'op-count'});
  const manager={Cookie:'dashboard_tools_access_token=visual-manager'};
  assert.equal((await fetch(route)).status,401);
  const before=operationalCalls;
  if(!drchatEnabled){
   assert.equal((await fetch(route,{headers:manager})).status,503);
   assert.equal(operationalCalls,before);return;
  }
  for(const extra of ['&start=2026-11-10','&team=other','&metric=tme_media_seg','&blockId=op-rate']){
   assert.equal((await fetch(route+extra,{headers:manager})).status,400);
  }
  assert.equal(operationalCalls,before);
  const result=await fetch(route,{headers:manager});
  assert.equal(result.status,200);assert.match(result.headers.get('cache-control'),/no-store/);
  assert.equal((await result.json()).total.value,4);
  operationalBad=true;
  assert.equal((await fetch(route,{headers:manager})).status,502);
  operationalBad=false;
  const writes=layoutWrites,diagnostic=drchatCalls;
  await context.addCookies([{name:'dashboard_tools_access_token',value:'visual-manager',domain:'127.0.0.1',path:'/',httpOnly:true,sameSite:'Lax'}]);
  await page.goto(origin+'/monitoramento/drchat/'+publishedId);
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="drchat-operational-block"]').length===3);
  assert.match(await page.getByTestId('drchat-operational-block').nth(1).innerText(),/75%/);
  const line=page.getByTestId('drchat-average-line').first();
  await line.focus();
  assert.equal(await line.locator('g').evaluate(el=>getComputedStyle(el).opacity),'1');
  operationalAcl=false;
  await page.getByRole('button',{name:'Atualizar',exact:true}).click();
  await page.getByRole('alert').filter({hasText:/Nenhum dado anterior/}).waitFor();
  assert.equal(await page.getByTestId('drchat-operational-block').count(),0);
  assert.equal((await fetch(route,{headers:manager})).status,404);
  operationalAcl=true;
  await page.getByRole('button',{name:'Atualizar',exact:true}).click();
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="drchat-operational-block"]').length===3);
  assert.equal(layoutWrites,writes);assert.equal(drchatCalls,diagnostic);
 });
 await check('quantitative publication and explicit admin ACL with saved revision',async()=>{
  const aclUrl=origin+'/api/drchat/operacional/'+draftId+'/permissoes';
  const manager={Cookie:'dashboard_tools_access_token=visual-manager'};
  const admin={Cookie:'dashboard_tools_access_token=visual-admin','Content-Type':'application/json'};
  assert.equal((await fetch(aclUrl,{headers:manager})).status,403);
  if(!publishEnabled){assert.equal((await fetch(aclUrl,{headers:admin})).status,drchatEnabled?403:503);assert.equal(publicationCalls,0);return;}
  await context.addCookies([{name:'dashboard_tools_access_token',value:'visual-admin',domain:'127.0.0.1',path:'/',httpOnly:true,sameSite:'Lax'}]);
  savedBlocks=[];savedRevision++;
  await page.goto(editorUrl);
  await page.getByRole('button',{name:'Adicionar modelo quantitativo DrChat',exact:true}).click();
  await page.getByTestId('editor-block').first().waitFor();
  await page.getByRole('status').filter({hasText:/Sem alterações pendentes/i}).waitFor({timeout:15000});
  assert.equal(savedBlocks.length,8);
  const button=page.getByRole('button',{name:'Publicar',exact:true});
  assert.equal(await button.isDisabled(),false);
  const publishUrl=origin+'/api/editor/dashboards/'+draftId+'/publish';
  assert.equal((await fetch(publishUrl,{method:'POST',headers:admin,body:JSON.stringify({revision:savedRevision-1,publicationRevision:0})})).status,409);
  assert.equal(publicationCalls,0);
  page.once('dialog',dialog=>dialog.accept());
  await button.click();
  await page.waitForURL('**/monitoramento/drchat/'+draftId+'/permissoes');
  await page.getByRole('heading',{name:'Permissões · DrChat'}).waitFor();
  await page.getByRole('button',{name:'Conceder',exact:true}).waitFor();
  assert.equal(publicationCalls,1);assert.equal(aclGranted,false);
  assert.equal((await fetch(aclUrl,{method:'POST',headers:{...admin,Origin:'https://attacker.example'},body:JSON.stringify({userId:managerId,grant:true,revision:0})})).status,403);
  assert.equal((await fetch(aclUrl,{method:'POST',headers:admin,body:JSON.stringify({userId:managerId,grant:true,revision:0,sql:'invalid'})})).status,400);
  page.once('dialog',dialog=>dialog.accept());
  await page.getByRole('button',{name:'Conceder',exact:true}).click();
  await page.getByRole('button',{name:'Revogar',exact:true}).waitFor();
  assert.equal(aclGranted,true);assert.equal(aclRevision,1);
  assert.equal((await fetch(aclUrl,{method:'POST',headers:admin,body:JSON.stringify({userId:managerId,grant:false,revision:0})})).status,409);
  page.once('dialog',dialog=>dialog.accept());
  await page.getByRole('button',{name:'Revogar',exact:true}).click();
  await page.getByRole('button',{name:'Conceder',exact:true}).waitFor();
  assert.equal(aclGranted,false);assert.equal(aclRevision,2);
 });
 await check('authorized published dashboards appear in Meus Dashboards and disappear after revocation',async()=>{
  const route=origin+'/api/drchat/catalogo';
  const manager={Cookie:'dashboard_tools_access_token=visual-manager'};
  if(!drchatEnabled){assert.deepEqual(await (await fetch(route)).json(),{rows:[]});return;}
  assert.equal((await fetch(route)).status,401);
  assert.equal((await fetch(route+'?userId=other',{headers:manager})).status,400);
  assert.equal((await fetch(route,{headers:manager})).status,200);
  await context.addCookies([{name:'dashboard_tools_access_token',value:'visual-manager',domain:'127.0.0.1',path:'/',httpOnly:true,sameSite:'Lax'}]);
  await page.goto(origin+'/configuracoes');
  const menu=page.getByRole('navigation',{name:'Categorias'});
  await menu.getByRole('link',{name:'Call Center · DrChat publicado',exact:true}).waitFor();
  assert.equal(await menu.getByRole('link',{name:'Call Center · Quantitativo',exact:true}).count(),0);
  await menu.getByRole('link',{name:'Call Center · DrChat publicado',exact:true}).click();
  await page.waitForURL('**/monitoramento/drchat/'+publishedId);
  await page.waitForFunction(()=>document.querySelectorAll('[data-testid="drchat-operational-block"]').length===3);
  operationalAcl=false;
  assert.deepEqual(await (await fetch(route,{headers:manager})).json(),{rows:[]});
  await Promise.all([page.waitForResponse(response=>new URL(response.url()).pathname==='/api/drchat/catalogo'),page.getByRole('link',{name:'Voltar ao menu'}).click()]);
  await page.waitForURL('**/configuracoes');
  assert.equal(await menu.getByRole('link',{name:'Call Center · DrChat publicado',exact:true}).count(),0);
  operationalAcl=true;
 });
 await check('no browser errors or unapproved operational queries', async () => {
  assert.deepEqual(errors, []);
  assert.equal(unexpectedQueries, 0);
 });
 console.log(`VISUAL_EDITOR_SMOKE_PASSED=${passed};mode=autosave;server_saves=${layoutWrites}`);
} catch (error) {
 console.error(logs);
 throw error;
} finally {
 if (browser) await browser.close();
 app.kill('SIGTERM');
 upstream.closeAllConnections();
 await new Promise(resolve => upstream.close(resolve));
 if (app.exitCode === null) {
  await Promise.race([new Promise(resolve => app.once('exit', resolve)), delay(3000)]);
  if (app.exitCode === null) app.kill('SIGKILL');
 }
}
