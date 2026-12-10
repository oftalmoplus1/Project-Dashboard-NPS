import {DRCHAT_OPERATIONAL_CANDIDATE_METRICS,DRCHAT_OPERATIONAL_CANDIDATE_RANGE,parseOperationalBlockSelector,reviewDrchatOperationalCandidate} from './drchat-operational-candidate';
import {DRCHAT_LABELS,type DrchatView} from './editor-drchat-view';
import type {VisualBlock} from './editor-visual-layout';

type Metric=typeof DRCHAT_OPERATIONAL_CANDIDATE_METRICS[number];
type Dimension='total'|'origem'|'plataforma';
type Measure={observed:number;value:number|null};
const names={contato:'Contato',empresa:'Empresa',sem_origem:'Sem origem',outra_origem:'Outra origem',whatsapp:'WhatsApp',webchat:'WebChat',sem_plataforma:'Sem plataforma',outra_plataforma:'Outra plataforma'};
const groups:Record<Dimension,string[]>={total:[],origem:['contato','empresa','sem_origem','outra_origem'],plataforma:['whatsapp','webchat','sem_plataforma','outra_plataforma']};
export const OPERATIONAL_UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function exact(v:unknown,keys:string[]):v is Record<string,unknown>{
 return !!v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).sort().join(',')===keys.sort().join(',');
}
function fail():never{throw Error('Resposta operacional inválida.');}
function measure(v:unknown,metric:Metric,group=false):Measure{
 if(!exact(v,group?['key','observed','value']:['observed','value'])||typeof v.observed!=='number'||!Number.isSafeInteger(v.observed)||v.observed<0||(group&&v.observed===0))return fail();
 const n=v.observed,x=v.value;
 if(metric==='taxa_conclusao_pct'){
  if(n===0?x!==null:typeof x!=='number'||!Number.isFinite(x)||x<0||x>100)return fail();
 }else if(typeof x!=='number'||!Number.isSafeInteger(x)||x<0||x>n||(metric==='iniciadas'&&x!==n))return fail();
 return {observed:n,value:x as number|null};
}
function date(v:unknown):v is string{
 if(typeof v!=='string'||!/^\d{4}-\d\d-\d\d$/.test(v))return false;
 const t=Date.parse(v+'T00:00:00Z');
 return Number.isFinite(t)&&new Date(t).toISOString().slice(0,10)===v;
}
function timestamp(v:unknown):v is string{return typeof v==='string'&&/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/.test(v)&&Number.isFinite(Date.parse(v));}
export function parseOperationalPayload(raw:unknown,selector:{dashboardId:string;versionId:string;blockId:string}){
 if(!exact(raw,['version','dashboardId','versionId','blockId','metric','dimension','start','end','consultedAt','checkpoint','total','groups'])
 ||raw.version!==1||raw.dashboardId!==selector.dashboardId||raw.versionId!==selector.versionId||raw.blockId!==selector.blockId
 ||!OPERATIONAL_UUID.test(selector.dashboardId)||!parseOperationalBlockSelector({versionId:selector.versionId,blockId:selector.blockId})
 ||!DRCHAT_OPERATIONAL_CANDIDATE_METRICS.some(m=>m===raw.metric)||!['total','origem','plataforma'].some(d=>d===raw.dimension)
 ||!date(raw.start)||!date(raw.end)||raw.start<DRCHAT_OPERATIONAL_CANDIDATE_RANGE.start||raw.end>DRCHAT_OPERATIONAL_CANDIDATE_RANGE.end||raw.start>raw.end
 ||!timestamp(raw.consultedAt)||!timestamp(raw.checkpoint)||Date.parse(raw.checkpoint)>Date.parse(raw.consultedAt)||Date.parse(raw.consultedAt)-Date.parse(raw.checkpoint)>1800000
 ||!Array.isArray(raw.groups)||raw.groups.length>4)return fail();
 const metric=raw.metric as Metric,dimension=raw.dimension as Dimension,total=measure(raw.total,metric);
 const seen=new Set<string>();
 const rows=raw.groups.map((r:unknown)=>{
  if(!exact(r,['key','observed','value'])||typeof r.key!=='string'||!groups[dimension].includes(r.key)||seen.has(r.key))return fail();
  seen.add(r.key);return {key:r.key,...measure(r,metric,true)};
 });
 if(dimension==='total'&&rows.length)return fail();
 if(dimension!=='total'){
  const observed=rows.reduce((a,r)=>a+r.observed,0);
  const value=metric==='taxa_conclusao_pct'?(observed?rows.reduce((a,r)=>a+(r.value??0)*r.observed,0)/observed:null):rows.reduce((a,r)=>a+(r.value??0),0);
  if(observed!==total.observed||(value===null||total.value===null?value!==total.value:Math.abs(value-total.value)>1e-8))return fail();
 }
 return {version:1 as const,...selector,metric,dimension,start:raw.start,end:raw.end,consultedAt:raw.consultedAt,checkpoint:raw.checkpoint,total,groups:rows};
}
export type OperationalPayload=ReturnType<typeof parseOperationalPayload>;
export function buildOperationalView(block:VisualBlock,raw:unknown,selector:{dashboardId:string;versionId:string;blockId:string},today:string):DrchatView{
 const candidate=reviewDrchatOperationalCandidate([{...block,x:0,y:0}],today);
 if(!candidate.readyForReview||block.id!==selector.blockId)return fail();
 const cfg=candidate.plan.blocks[0].drchatConfig;
 const p=parseOperationalPayload(raw,selector);
 if(p.metric!==block.metric||p.dimension!==cfg.dimension||p.start!==cfg.range.start||p.end!==cfg.range.end)return fail();
 const rate=p.metric==='taxa_conclusao_pct';
 const rows=p.groups.map(r=>({key:r.key,name:names[r.key as keyof typeof names],value:r.value,sample:rate?r.observed:null}));
 const observed=rows.filter(r=>r.value!==null);
 const reference=observed.length===0?null:rate?p.total.value:observed.reduce((a,r)=>a+(r.value??0),0)/observed.length;
 if(cfg.dimension!=='total')rows.sort((a,b)=>{
  if(a.value===null&&b.value!==null)return 1;if(b.value===null&&a.value!==null)return -1;
  const d=cfg.sortBy==='name'?a.name.localeCompare(b.name,'pt-BR'):(a.value??0)-(b.value??0);
  return (cfg.direction==='asc'?d:-d)||a.key.localeCompare(b.key);
 });
 const visible=cfg.dimension==='total'||cfg.limit==='all'?rows:rows.slice(0,cfg.limit);
 return {metric:p.metric,label:DRCHAT_LABELS[p.metric],total:p.total.value,sample:rate?p.total.observed:null,
 rows:visible,groupCount:rows.length,observedCount:p.total.observed,reference,referenceLabel:rate?'Média ponderada da coorte':'Média dos grupos observados',checkpoint:p.checkpoint,range:cfg.range,consultedAt:p.consultedAt};
}
