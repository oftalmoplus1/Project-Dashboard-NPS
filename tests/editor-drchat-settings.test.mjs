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
execFileSync(process.execPath,[compiler,'lib/editor-drchat-settings.ts','lib/editor-publication-eligibility.ts','lib/editor-layout-v3-proposal.ts',
 '--target','ES2022','--module','commonjs','--strict','--skipLibCheck','--outDir',tmp],{cwd:root});
const {default:lib}=await import(pathToFileURL(path.join(tmp,'editor-drchat-settings.js')).href);
const {default:layout}=await import(pathToFileURL(path.join(tmp,'editor-layout-contract.js')).href);
const {default:publication}=await import(pathToFileURL(path.join(tmp,'editor-publication-eligibility.js')).href);
const {default:v3}=await import(pathToFileURL(path.join(tmp,'editor-layout-v3-proposal.js')).href);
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
