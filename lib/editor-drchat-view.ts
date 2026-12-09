import { parseDrchatPayload, parseDrchatQuery } from './drchat-preview-contract';
import { drchatComponentQuery, parseDrchatComponentConfig, type DrchatMetric } from './editor-drchat-settings';
import type { VisualBlock } from './editor-visual-layout';

export type DrchatPayload=ReturnType<typeof parseDrchatPayload>;
export const DRCHAT_LABELS:Record<DrchatMetric,string>={
 iniciadas:'Conversas iniciadas',concluidas:'Conversas concluídas',pendentes:'Conversas pendentes',
 em_andamento:'Conversas em andamento',outras:'Outras situações',taxa_conclusao_pct:'Taxa de conclusão',
 tme_media_seg:'TME',tma_media_seg:'TMA',resposta_media_seg:'Tempo médio de primeira resposta',
};
const number=new Intl.NumberFormat('pt-BR');
const decimal=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:2});
const collator=new Intl.Collator('pt-BR',{sensitivity:'base',numeric:true});
export function formatDrchatMetric(metric:DrchatMetric,value:number|null):string {
 if(value===null)return 'N/A';
 if(metric==='taxa_conclusao_pct')return decimal.format(value)+'%';
 if(metric.endsWith('_media_seg')){
  const seconds=Math.round(value);
  return [Math.floor(seconds/3600),Math.floor(seconds/60)%60,seconds%60].map(n=>String(n).padStart(2,'0')).join(':');
 }
 return number.format(value);
}
export function drchatBlockQuery(block:VisualBlock,today:string):string|null {
 if(block.source!=='drchat_conversas')return null;
 const params=drchatComponentQuery({kind:block.kind,metric:block.metric,drchatConfig:block.drchatConfig},today);
 if(!params)return null;
 // Team filter is a set; canonical request deduplicates equivalent blocks.
 const ids=params.getAll('team').sort();
 params.delete('team');
 for(const id of ids)params.append('team',id);
 return params.toString();
}
export function buildDrchatView(block:VisualBlock,raw:unknown,today:string){
 const config=parseDrchatComponentConfig({kind:block.kind,metric:block.metric,drchatConfig:block.drchatConfig},today);
 const key=drchatBlockQuery(block,today);
 if(!config||key===null)throw Error('Configuração DrChat inválida.');
 const payload=parseDrchatPayload(raw,parseDrchatQuery(new URLSearchParams(key),today));
 const metric=config.metric,cfg=config.drchatConfig;
 const sampleKey=metric==='tme_media_seg'?'tme_n':metric==='tma_media_seg'?'tma_n':metric==='resposta_media_seg'?'resposta_n':metric==='taxa_conclusao_pct'?'iniciadas':null;
 const total=payload.total[metric];
 const sample=sampleKey===null?null:payload.total[sampleKey];
 const rows=payload.grupos.map(g=>({key:g.chave,name:g.nome,value:g.metricas[metric],sample:sampleKey===null?null:g.metricas[sampleKey]}));
 const observed=rows.filter(r=>r.value!==null);
 const weighted=sampleKey!==null;
 const reference=observed.length===0?null:weighted?total:observed.reduce((a,r)=>a+(r.value??0),0)/observed.length;
 if(cfg.dimension!=='total'){
  rows.sort((a,b)=>{
   if(a.value===null&&b.value!==null)return 1;
   if(b.value===null&&a.value!==null)return -1;
   const diff=cfg.sortBy==='name'?collator.compare(a.name,b.name):(a.value??0)-(b.value??0);
   return (cfg.direction==='asc'?diff:-diff)||(a.key<b.key?-1:a.key>b.key?1:0);
  });
 }
 const visible=cfg.dimension==='total'||cfg.limit==='all'?rows:rows.slice(0,cfg.limit);
 return {metric,label:DRCHAT_LABELS[metric],total,sample,rows:visible,groupCount:rows.length,
  observedCount:payload.total.iniciadas,reference,referenceLabel:weighted?'Média ponderada da coorte':'Média dos grupos observados',
  checkpoint:payload.checkpoint_historico,range:cfg.range,consultedAt:payload.consultado_em};
}
export type DrchatView=ReturnType<typeof buildDrchatView>;
