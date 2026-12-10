import {parseEditorDraftV3} from './editor-layout-v3-proposal';
import type {VisualBlock} from './editor-visual-layout';

/** Explicit admin action only. A template never writes or publishes by itself. */
export function buildDrchatDashboardTemplate(start:string,end:string,today:string,idPrefix:string):VisualBlock[]|null{
 const cards=[
  ['Conversas iniciadas','iniciadas'],['Conversas concluídas','concluidas'],
  ['Conversas pendentes','pendentes'],['Conversas em andamento','em_andamento'],
  ['Outras situações','outras'],['Taxa de conclusão','taxa_conclusao_pct'],
  ['TME','tme_media_seg'],['TMA','tma_media_seg'],['Primeira resposta','resposta_media_seg'],
 ] as const;
 const base={source:'drchat_conversas' as const,text:'',chartOrientation:'vertical' as const};
 const config={version:1 as const,range:{start,end},selection:{mode:'all' as const}};
 const blocks:VisualBlock[]=cards.map(([title,metric],index)=>({
  ...base,id:idPrefix+'-'+index,kind:'kpi',title,metric,x:index%3*4,y:Math.floor(index/3)*2,w:4,h:2,
  drchatConfig:{...config,dimension:'total'}
 }));
 for(const [i,dimension,title,kind,metric] of [
  [9,'equipe','Conversas por equipe','bar','iniciadas'],
  [10,'plataforma','Conversas por plataforma','bar','iniciadas'],
  [11,'origem','Conversas por origem','table','iniciadas']
 ] as const)blocks.push({...base,id:idPrefix+'-'+i,kind,title,metric,x:i===10?6:0,y:i===11?11:6,w:i===11?12:6,h:5,
  drchatConfig:{...config,dimension,sortBy:'metric',direction:'desc',limit:'all'}});
 return parseEditorDraftV3(blocks,today);
}

/** Modelo quantitativo separado: somente rascunho novo e vazio. */
export function buildDrchatOperationalTemplate(today:string,idPrefix:string):VisualBlock[]|null{
 const template=buildDrchatDashboardTemplate('2026-11-09','2026-12-08',today,idPrefix);
 if(!template)return null;
 const blocks=template.filter(b=>b.metric!=='tme_media_seg'&&b.metric!=='tma_media_seg'&&b.metric!=='resposta_media_seg'&&b.drchatConfig?.dimension!=='equipe').map(b=>b.kind==='bar'?{...b,x:0,y:4,w:12}:b.kind==='table'?{...b,y:9}:b);
 return parseEditorDraftV3(blocks,today);
}
