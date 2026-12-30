import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'editor-drchat-settings-'));
const compiler=createRequire(import.meta.url).resolve('typescript/lib/tsc.js');
execFileSync(process.execPath,[compiler,'lib/editor-drchat-settings.ts','lib/editor-publication-eligibility.ts','lib/editor-layout-v3-proposal.ts','lib/editor-drchat-view.ts','lib/editor-drchat-template.ts','lib/drchat-team-directory.ts','lib/drchat-operational-candidate.ts','lib/drchat-operational-payload.ts','lib/drchat-operational-acl.ts','lib/drchat-native-period.ts',
 '--target','ES2022','--module','commonjs','--strict','--skipLibCheck','--outDir',tmp],{cwd:root});
const {default:lib}=await import(pathToFileURL(path.join(tmp,'editor-drchat-settings.js')).href);
const {default:layout}=await import(pathToFileURL(path.join(tmp,'editor-layout-contract.js')).href);
const {default:publication}=await import(pathToFileURL(path.join(tmp,'editor-publication-eligibility.js')).href);
const {default:v3}=await import(pathToFileURL(path.join(tmp,'editor-layout-v3-proposal.js')).href);
const {default:view}=await import(pathToFileURL(path.join(tmp,'editor-drchat-view.js')).href);
const {default:template}=await import(pathToFileURL(path.join(tmp,'editor-drchat-template.js')).href);
const {default:directory}=await import(pathToFileURL(path.join(tmp,'drchat-team-directory.js')).href);
const {default:operational}=await import(pathToFileURL(path.join(tmp,'drchat-operational-candidate.js')).href);
const {default:payload}=await import(pathToFileURL(path.join(tmp,'drchat-operational-payload.js')).href);
const {default:acl}=await import(pathToFileURL(path.join(tmp,'drchat-operational-acl.js')).href);
const {default:period}=await import(pathToFileURL(path.join(tmp,'drchat-native-period.js')).href);
after(()=>fs.rmSync(tmp,{recursive:true,force:true}));
const today='2026-12-09';
const range={start:'2026-05-26',end:'2026-05-31'};
const kpi=(overrides={},outer={})=>({kind:'kpi',metric:'iniciadas',drchatConfig:{
 version:1,range:{...range},selection:{mode:'all'},dimension:'total',...overrides},...outer});
const grouped=(overrides={},outer={})=>({kind:'table',metric:'tma_media_seg',drchatConfig:{
 version:1,range:{...range},selection:{mode:'all'},dimension:'equipe',sortBy:'metric',direction:'desc',limit:10,...overrides},...outer});
const parse=v=>lib.parseDrchatComponentConfig(v,today);

test('all nine inventoried metrics can be configured for KPI, table and bar',()=>{
 assert.equal(lib.DRCHAT_METRICS.length,9);
 for(const metric of lib.DRCHAT_METRICS){
  assert.deepEqual(parse(kpi({},{metric})),kpi({},{metric}));
  for(const kind of ['table','bar'])for(const dimension of ['equipe','plataforma','origem']){
   const input=grouped({dimension},{kind,metric});
   assert.deepEqual(parse(input),input);
  }
 }
});
test('fixed closed dates, inclusive limit, leap/calendar validation',()=>{
 assert.ok(lib.parseDrchatComponentConfig(kpi({range:{start:'2026-05-26',end:'2027-05-26'}}),'2027-05-27'));
 for(const value of [
  {start:'2026-05-25',end:'2026-05-26'},
  {start:'2026-06-01',end:'2026-05-31'},
  {start:'2026-05-26',end:today},
  {start:'2026-06-31',end:'2026-07-01'},
  {start:'2026-5-26',end:'2026-05-31'},
  {start:'hoje',end:'ontem'},
  {start:'2026-05-26',end:'2026-05-31',preset:'today'},
 ])assert.equal(parse(kpi({range:value})),null);
 assert.equal(lib.parseDrchatComponentConfig(kpi({range:{start:'2026-05-26',end:'2027-05-27'}}),'2027-05-28'),null);
});
test('all and selected teams generate only typed API parameters',()=>{
 const all=lib.drchatComponentQuery(kpi(),today);
 assert.equal(all.toString(),'start=2026-05-26&end=2026-05-31&dimension=total');
 const input=grouped({selection:{mode:'selected',ids:['equipe A','equipe:B']}});
 const params=lib.drchatComponentQuery(input,today);
 assert.deepEqual(params.getAll('team'),['equipe A','equipe:B']);
 assert.equal(params.get('dimension'),'equipe');
 assert.equal(params.has('sortBy'),false);
 assert.equal(params.has('metric'),false);
 const normalized=parse(input);
 assert.notEqual(normalized.drchatConfig.selection.ids,input.drchatConfig.selection.ids);
});
test('team identifiers must be distinct, bounded, nonempty and correctly encoded',()=>{
 for(const ids of [[],['a','a'],[''],[' a'],['a '],[1],[null],['a\n'],['x'.repeat(129)],Array.from({length:101},(_,i)=>'t'+i),Array.from({length:100},(_,i)=>String(i)+'á'.repeat(126))]){
  assert.equal(parse(kpi({selection:{mode:'selected',ids}})),null);
 }
 assert.ok(parse(kpi({selection:{mode:'selected',ids:Array.from({length:100},(_,i)=>'team-'+i)}})));
 assert.equal(parse(kpi({selection:{mode:'all',ids:['a']}})),null);
});
test('grouping, sorting and limits cannot be applied to an incompatible component',()=>{
 for(const limit of [5,10,20,'all'])for(const direction of ['asc','desc'])for(const sortBy of ['name','metric']){
  assert.ok(parse(grouped({limit,direction,sortBy})));
 }
 for(const v of [kpi({dimension:'equipe'}),kpi({sortBy:'name'}),grouped({dimension:'total'}),grouped({sortBy:'sql'}),
 grouped({direction:'random'}),grouped({limit:100}),grouped({limit:'10'}),grouped({},{kind:'line'}),grouped({},{kind:'pie'})]){
  assert.equal(parse(v),null);
 }
});
test('unknown fields, metrics, versions, raw data and authorization overrides fail closed',()=>{
 for(const v of [null,[],{},kpi({version:2}),kpi({sql:'select 1'}),kpi({company_id:'tenant'}),kpi({publicacao_permitida:true}),
 kpi({},{metric:'agent_name'}),kpi({},{metric:'tma_soma_seg'}),kpi({},{rows:[]}),kpi({},{source:'drchat_conversas'})]){
  assert.equal(parse(v),null);
  assert.equal(lib.drchatComponentQuery(v,today),null);
 }
});
test('JSONB key reordering is canonicalized, original objects not mutated',()=>{
 const input=grouped({selection:{mode:'selected',ids:['b','a']}});
 const reordered={drchatConfig:Object.fromEntries(Object.entries(input.drchatConfig).reverse()),metric:input.metric,kind:input.kind};
 const snapshot=JSON.stringify(reordered);
 assert.equal(JSON.stringify(parse(input)),JSON.stringify(parse(reordered)));
 assert.equal(JSON.stringify(reordered),snapshot);
});
test('legacy V1/V2 still parse; proposed V3 cannot persist or publish yet',()=>{
 const old={id:'k1',kind:'kpi',title:'Recebidas',x:0,y:0,w:3,h:2,source:'listar_filas',metric:'received',chartOrientation:'vertical',text:''};
 assert.deepEqual(layout.parseEditorBlocks([old]),[old]);
 const v2={...old,queueConfig:{selection:{mode:'all'},sortBy:'name',direction:'asc',limit:10}};
 assert.deepEqual(layout.parseEditorBlocks([v2]),[v2]);
 const v3={...old,...kpi(),source:'drchat_conversas'};
 assert.equal(layout.parseEditorBlocks([v3]),null);
 assert.equal(publication.assessEditorPublication([v3],[{kind:'kpi',source:'drchat_conversas',dataMode:'historical_interval'}]).eligible,false);
 assert.deepEqual(publication.HOMOLOGATED_PUBLICATION_RENDERERS,[]);
});

test('proposed V3 parser normalizes mixed drafts without changing active API',()=>{
 const old={id:'legacy',kind:'kpi',title:'Recebidas',x:0,y:0,w:3,h:2,source:'listar_filas',metric:'received',chartOrientation:'vertical',text:''};
 const queue={...old,id:'queue',x:3,queueConfig:{selection:{mode:'all'},sortBy:'name',direction:'asc',limit:10}};
 const drchat={...old,...grouped(),id:'drchat',x:6,source:'drchat_conversas'};
 const input=[old,queue,drchat];
 assert.deepEqual(v3.parseEditorDraftV3(input,today),input);
 assert.equal(layout.parseEditorBlocks(input),null);
 assert.equal(publication.assessEditorPublication(input).eligible,false);
 for(const invalid of [
  [old,{...drchat,x:1}], [old,{...drchat,id:'legacy'}],
  [{...drchat,queueConfig:queue.queueConfig}],
  [{...drchat,sql:'select 1'}], [{...drchat,source:'listar_filas'}],
  [{...drchat,drchatConfig:null}], [{...drchat,metric:'agent_name'}],
  [{...drchat,drchatConfig:{...drchat.drchatConfig,limit:100}}]
 ]) assert.equal(v3.parseEditorDraftV3(invalid,today),null);
});

function syntheticMetrics(n,completed,waitN,waitSum){
 return {iniciadas:n,concluidas:completed,pendentes:n-completed,em_andamento:0,outras:0,
 taxa_conclusao_pct:n?100*completed/n:null,tme_n:waitN,tme_soma_seg:waitSum,tme_media_seg:waitN?waitSum/waitN:null,
 tma_n:0,tma_soma_seg:null,tma_media_seg:null,resposta_n:0,resposta_soma_seg:null,resposta_media_seg:null};
}
function fixture(){
 const groups=Array.from({length:7},(_,i)=>({chave:'equipe:'+i,nome:'Equipe '+i,metricas:syntheticMetrics(i+1,i,i===0?0:1,i===0?null:i*36000)}));
 return {versao:1,finalidade:'diagnostico_administrativo',publicacao_permitida:false,cobertura_homologada:false,
 duracoes_homologadas:false,aviso:'Contagens observadas; ausencia de registros nao comprova zero operacional.',
 inicio:range.start,fim:range.end,fuso:'America/Sao_Paulo',referencia_temporal:'created_at',situacao:'estado_atual',
 consultado_em:'2026-12-09T15:00:00Z',checkpoint_historico:null,checkpoint_incremental:null,dimensao:'equipe',
 total:syntheticMetrics(28,21,6,756000),grupos:groups};
}
const draftBlock=(overrides={},extra={})=>({id:'test',title:'DrChat',x:0,y:0,w:6,h:4,source:'drchat_conversas',chartOrientation:'vertical',text:'',
 ...grouped(overrides,{metric:'tme_media_seg'}),...extra});
test('renderer keeps unbounded hours and distinguishes absent from zero',()=>{
 assert.equal(view.formatDrchatMetric('tma_media_seg',93600),'26:00:00');
 assert.equal(view.formatDrchatMetric('tme_media_seg',null),'N/A');
 assert.equal(view.formatDrchatMetric('tme_media_seg',0),'00:00:00');
 assert.equal(view.formatDrchatMetric('taxa_conclusao_pct',null),'N/A');
 assert.equal(view.formatDrchatMetric('taxa_conclusao_pct',12.5),'12,5%');
});
test('weighted reference uses complete cohort and not top N; null always last',()=>{
 const p=fixture(),d=view.buildDrchatView(draftBlock({limit:5}),p,today);
 assert.equal(d.rows.length,5);assert.equal(d.groupCount,7);assert.equal(d.total,126000);assert.equal(d.reference,126000);
 assert.equal(d.sample,6);assert.equal(d.rows[0].value,216000);
 for(const direction of ['asc','desc']){
  const all=view.buildDrchatView(draftBlock({limit:'all',direction}),p,today);
  assert.equal(all.rows.at(-1).value,null);
 }
 const counts=view.buildDrchatView(draftBlock({limit:5},{metric:'iniciadas'}),p,today);
 assert.equal(counts.total,28);assert.equal(counts.reference,4);
 assert.equal(counts.rows.length,5);
});
test('invalid responses cannot display even partial figures; request keys share identical cohorts',()=>{
 const p=fixture(),b=draftBlock();
 for(const bad of [{...p,publicacao_permitida:true},{...p,total:{...p.total,iniciadas:999}},{...p,grupos:p.grupos.slice(1)},{...p,inicio:'2026-05-27'}]){
  assert.throws(()=>view.buildDrchatView(b,bad,today));
 }
 const a=draftBlock({selection:{mode:'selected',ids:['b','a']}});
 const c=draftBlock({selection:{mode:'selected',ids:['a','b']},limit:5},{metric:'iniciadas'});
 assert.equal(view.drchatBlockQuery(a,today),view.drchatBlockQuery(c,today));
});
test('empty template has 12 valid blocks, nine KPIs, four unique queries, never publishable',()=>{
 const result=template.buildDrchatDashboardTemplate(range.start,range.end,today,'drchat-demo');
 assert.equal(result.length,12);
 assert.equal(result.filter(b=>b.kind==='kpi').length,9);
 assert.equal(new Set(result.map(b=>view.drchatBlockQuery(b,today))).size,4);
 assert.deepEqual(v3.parseEditorDraftV3(result,today),result);
 const assessment=publication.assessEditorPublication(result,[{kind:'kpi',source:'drchat_conversas',dataMode:'historical_interval'}]);
 assert.equal(assessment.eligible,false);
 assert.equal(assessment.issues.filter(i=>i.code==='DRCHAT_PREVIEW_ONLY').length,12);
 assert.equal(template.buildDrchatDashboardTemplate(today,today,today,'drchat-demo'),null);
});

test('team directory fails closed on duplicates, extra fields, empty names and invalid identifiers',()=>{
 assert.deepEqual(directory.parseDrchatTeams([{id:'b',nome:'Equipe B'},{id:'a',nome:'Equipe A'}]).map(t=>t.id),['a','b']);
 for(const bad of [null,{},[{id:'x',nome:''}],[{id:' x',nome:'Equipe'}],[{id:'x',nome:'A'},{id:'x',nome:'B'}],[{id:'x',nome:'Equipe',company_id:'x'}]])assert.throws(()=>directory.parseDrchatTeams(bad));
});

test('operational candidate accepts quantitative reconciled scope for review without enabling publication',()=>{
 const r={start:'2026-11-09',end:'2026-12-08'};
 const draft=template.buildDrchatDashboardTemplate(r.start,r.end,today,'operational');
 const eligible=draft.filter(b=>operational.DRCHAT_OPERATIONAL_CANDIDATE_METRICS.includes(b.metric)&&b.drchatConfig.dimension!=='equipe');
 assert.equal(eligible.length,8);
 const result=operational.reviewDrchatOperationalCandidate(eligible,today);
 assert.equal(result.readyForReview,true);
 assert.equal(result.plan.blocks.length,8);
 assert.equal(result.plan.queryCount,3);
 assert.equal(publication.assessEditorPublication(eligible).eligible,false);
 assert.equal(operational.reviewDrchatOperationalCandidate(draft,today).readyForReview,false);
 assert.deepEqual(operational.reviewDrchatOperationalCandidate(draft,today).issues.map(i=>i.code).sort(),
 ['PROVISIONAL_DURATION','PROVISIONAL_DURATION','PROVISIONAL_DURATION','TEAM_SCOPE_NOT_RECONCILED']);
 assert.equal(draft.length,12,'review never removes or mutates blocks');
});
test('operational candidate fails closed on invalid or out of scope layouts',()=>{
 const r={start:'2026-11-09',end:'2026-12-08'};
 const [b]=template.buildDrchatDashboardTemplate(r.start,r.end,today,'candidate');
 const review=blocks=>operational.reviewDrchatOperationalCandidate(blocks,today);
 for(const input of [null,[],[b,b],[{...b,metric:'agent_name'}],[{...b,sql:'select 1'}],
 [{...b,title:' '}],[{...b,drchatConfig:{...b.drchatConfig,range:{start:'2026-11-08',end:r.end}}}],
 [{...b,drchatConfig:{...b.drchatConfig,selection:{mode:'selected',ids:['team-a']}}}]]){
  const result=review(input);assert.equal(result.readyForReview,false);assert.equal(result.plan,null);
 }
});
test('published block selector rejects free filters and extra identifiers',()=>{
 const valid={versionId:'00000000-0000-4000-8000-000000000001',blockId:'block-1'};
 assert.deepEqual(operational.parseOperationalBlockSelector(valid),valid);
 for(const value of [null,[],{...valid,versionId:'invalid'},{...valid,blockId:''},{...valid,blockId:' x'},
 {...valid,blockId:'x\n'},{...valid,blockId:'x'.repeat(129)},{...valid,start:'2026-11-01'},
 {...valid,company_id:'company'},{...valid,team:['other']},{...valid,metric:'tme_media_seg'},{...valid,sql:'select 1'}]){
  assert.equal(operational.parseOperationalBlockSelector(value),null);
 }
});

test('operational payload is bound to selector and candidate, rejects extra fields and inconsistent totals',()=>{
 const selector={dashboardId:'00000000-0000-4000-8000-000000000032',versionId:'00000000-0000-4000-8000-000000000132',blockId:'rate'};
 const raw={version:1,...selector,metric:'taxa_conclusao_pct',dimension:'plataforma',start:'2026-11-09',end:'2026-12-08',
 consultedAt:'2026-12-09T15:00:00Z',checkpoint:'2026-12-09T14:55:00Z',total:{observed:10,value:90},groups:[{key:'whatsapp',observed:9,value:100},{key:'webchat',observed:1,value:0}]};
 const b={...draftBlock({dimension:'plataforma',range:{start:raw.start,end:raw.end},limit:'all'},{id:'rate',kind:'bar',metric:raw.metric}),id:'rate'};
 const v=payload.buildOperationalView(b,raw,selector,today);
 assert.equal(v.total,90);assert.equal(v.reference,90);assert.equal(v.sample,10);assert.equal(v.rows[0].name,'WhatsApp');
 for(const bad of [
 {...raw,blockId:'other'}, {...raw,metric:'tme_media_seg'}, {...raw,duration:12},
 {...raw,checkpoint:'2026-12-09T14:29:00Z'}, {...raw,checkpoint:'2026-12-09T15:01:00Z'},
 {...raw,total:{observed:10,value:50}}, {...raw,groups:raw.groups.slice(1)}, {...raw,groups:[raw.groups[0],raw.groups[0]]},
 {...raw,groups:[{key:'team-a',observed:10,value:90}]}, {...raw,groups:[{key:'whatsapp',observed:10,value:90,agent:'secret'}]},
 {...raw,start:'2026-11-08'}, {...raw,start:'2026-11-31'}
 ])assert.throws(()=>payload.parseOperationalPayload(bad,selector));
 assert.throws(()=>payload.buildOperationalView({...b,metric:'iniciadas'},raw,selector,today));
 const empty={...raw,dimension:'total',groups:[],total:{observed:0,value:null}};
 assert.equal(payload.parseOperationalPayload(empty,selector).total.value,null);
 assert.throws(()=>payload.parseOperationalPayload({...empty,total:{observed:0,value:0}},selector));
});

test('quantitative template is separate and fits the reconciled publication candidate',()=>{
 const blocks=template.buildDrchatOperationalTemplate(today,'published-test');
 assert.equal(blocks.length,8);
 const plan=operational.reviewDrchatOperationalCandidate(blocks,today);
 assert.equal(plan.readyForReview,true);assert.equal(plan.plan.queryCount,3);
 assert.equal(template.buildDrchatDashboardTemplate('2026-05-26','2026-05-31',today,'preview').length,12);
});
test('ACL contracts reject extras, duplicates, malformed revision and unidentifiable users',()=>{
 const userId='00000000-0000-4000-8000-000000000002';
 const user={id:userId,email:'manager@example.test',manager:true,granted:false};
 const snapshot={revision:0,users:[user]};
 assert.deepEqual(acl.parseAclSnapshot(snapshot),snapshot);
 for(const input of [{...snapshot,revision:-1},{...snapshot,users:[user,user]},{...snapshot,users:[{...user,email:'x'.repeat(321)}]},{...snapshot,users:[{...user,manager:false}]},{...snapshot,users:[{...user,token:'secret'}]}])assert.equal(acl.parseAclSnapshot(input),null);
 assert.deepEqual(acl.parseAclMutation({userId,grant:true,revision:0}),{userId,grant:true,revision:0});
 for(const input of [{userId,grant:'true',revision:0},{userId,grant:true,revision:-1},{userId:'x',grant:true,revision:0},{userId,grant:true,revision:0,role:'admin'}])assert.equal(acl.parseAclMutation(input),null);
});


test('DrChat native range: closed coverage does not authorize today or silently truncate presets',()=>{
 const coverage={start:'2026-11-09',end:'2026-12-29',today:'2026-12-30',allowPartialToday:false,maxDays:90};
 assert.deepEqual(period.drchatPresetRange('yesterday',coverage),{start:'2026-12-29',end:'2026-12-29'});
 assert.deepEqual(period.drchatPresetRange('custom',coverage,{start:'2026-12-09',end:'2026-12-29'}),{start:'2026-12-09',end:'2026-12-29'});
 for(const preset of ['today','last7','month'])assert.equal(period.drchatPresetRange(preset,coverage),null);
 for(const range of [
  {start:'2026-11-08',end:'2026-12-29'},
  {start:'2026-12-29',end:'2026-12-28'},
  {start:'2026-12-30',end:'2026-12-30'},
  {start:'2026-12-01',end:'2026-12-31'},
  {start:'2026-11-31',end:'2026-12-01'},
  {start:'2026-12-09',end:'2026-12-29',company:'forged'},
 ])assert.equal(period.parseDrchatNativeRange(range,coverage),null);
 assert.equal(period.parseDrchatNativeRange({start:'2026-12-09',end:'2026-12-29'},{...coverage,maxDays:20}),null);
 assert.equal(period.parseDrchatNativeRange({start:'2026-12-09',end:'2026-12-29'},{...coverage,maxDays:0}),null);
});
test('DrChat native range: partial today requires explicit trusted coverage; calendar rollover',()=>{
 const coverage={start:'2026-11-09',end:'2027-01-02',today:'2027-01-02',allowPartialToday:true,maxDays:90};
 assert.deepEqual(period.drchatPresetRange('today',coverage),{start:'2027-01-02',end:'2027-01-02'});
 assert.deepEqual(period.drchatPresetRange('last7',coverage),{start:'2026-12-27',end:'2027-01-02'});
 assert.deepEqual(period.drchatPresetRange('month',coverage),{start:'2027-01-01',end:'2027-01-02'});
 assert.equal(period.drchatPresetRange('today',{...coverage,allowPartialToday:false}),null);
 assert.equal(period.drchatPresetRange('today',{...coverage,end:'2027-01-03'}),null);
 assert.equal(period.drchatPresetRange('last7',{...coverage,start:'2026-12-29'}),null);
});
