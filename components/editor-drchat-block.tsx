'use client';
import { useId } from 'react';
import { localToday } from '@/lib/call-chart-data';
import { buildDrchatView,formatDrchatMetric,type DrchatView } from '@/lib/editor-drchat-view';
import type { VisualBlock } from '@/lib/editor-visual-layout';
import type { DrchatPreviewState } from './use-editor-drchat-preview';
import styles from './dashboard-visual-editor.module.css';

function Bars({view,horizontal}:{view:DrchatView;horizontal:boolean}){
 const titleId=useId();
 const {rows,metric,reference,referenceLabel}=view;
 const max=Math.max(1,...rows.map(r=>r.value??0),reference??0);
 const width=horizontal?640:Math.max(420,rows.length*82+45);
 const height=horizontal?Math.max(110,rows.length*32+45):240;
 const left=horizontal?165:35,right=width-55,top=12,bottom=height-47;
 const x=(v:number)=>left+(right-left)*v/max;
 const y=(v:number)=>bottom-(bottom-top)*v/max;
 const refText=reference===null?'':referenceLabel+': '+formatDrchatMetric(metric,reference);
 return <div className={styles.snapshotScroll}>
  <svg role="img" aria-labelledby={titleId} viewBox={'0 0 '+width+' '+height} style={{minWidth:horizontal?500:width,width:'100%',display:'block'}}>
   <title id={titleId}>{view.label+' por grupo. '+refText}</title>
   <line x1={left} x2={right} y1={bottom} y2={bottom} stroke="currentColor" opacity=".3"/>
   {rows.map((r,i)=>{
    const value=r.value,formatted=formatDrchatMetric(metric,value);
    const cx=left+(i+.5)*(right-left)/rows.length,cy=top+i*32;
    const short=r.name.length>19?r.name.slice(0,18)+'…':r.name;
    return <g key={r.key}>
     <title>{r.name+': '+formatted+(r.sample===null?'':' · n='+r.sample)}</title>
     {horizontal?<><text x={left-7} y={cy+16} textAnchor="end" fill="currentColor" fontSize="10">{short}</text>
      {value!==null&&<rect x={left} y={cy+3} width={Math.max(0,x(value)-left)} height="21" rx="2" fill="var(--teal)"/>}
      <text x={value===null?left+4:x(value)+4} y={cy+17} fill="currentColor" fontSize="10">{formatted}</text></>:<>
      {value!==null&&<rect x={cx-19} y={y(value)} width="38" height={Math.max(0,bottom-y(value))} rx="2" fill="var(--teal)"/>}
      <text x={cx} y={value===null?bottom-5:Math.max(11,y(value)-5)} textAnchor="middle" fontSize="10" fill="currentColor">{formatted}</text>
      <text x={cx} y={bottom+15} textAnchor="middle" fontSize="9" fill="currentColor">{short}</text></>}
    </g>;
   })}
   {reference!==null&&<g className={styles.drchatReference} tabIndex={0} role="img" aria-label={refText} data-testid="drchat-average-line">
    <title>{refText}</title>
    <line x1={horizontal?x(reference):left} x2={horizontal?x(reference):right} y1={horizontal?top:y(reference)} y2={horizontal?bottom:y(reference)} stroke="#fff" strokeWidth="1.8" strokeDasharray="5 4" style={{filter:'drop-shadow(0 0 1px #111)'}}/>
    <line x1={horizontal?x(reference):left} x2={horizontal?x(reference):right} y1={horizontal?top:y(reference)} y2={horizontal?bottom:y(reference)} stroke="transparent" strokeWidth="16" pointerEvents="stroke"/>
    <g className={styles.drchatReferenceTooltip} pointerEvents="none">
     <rect x={left} y={height-22} width={Math.min(right-left,350)} height="20" rx="3" fill="#20242a"/>
     <text x={left+6} y={height-8} fill="#fff" fontSize="10">{refText}</text>
    </g>
   </g>}
  </svg>
  {reference!==null&&<p className={styles.snapshotFoot}>{refText}</p>}
 </div>;
}
export default function EditorDrchatBlock({block,state}:{block:VisualBlock;state:DrchatPreviewState}){
 if(state.status==='idle')return <p className={styles.snapshotMessage}>DrChat · Configuração salva como rascunho. Prévia real somente quando autorizada e habilitada.</p>;
 if(state.status==='loading')return <p role="status" className={styles.snapshotMessage}>Consultando indicadores provisórios DrChat...</p>;
 if(state.status!=='ready')return <p role="alert" className={styles.snapshotError}>Prévia DrChat indisponível. Nenhum valor anterior será exibido.</p>;
 let view:DrchatView;
 try{view=buildDrchatView(block,state.data,localToday(new Date()));}catch{return <p role="alert" className={styles.snapshotError}>Dados DrChat inconsistentes.</p>;}
 return <div className={styles.snapshotContainer} data-testid="editor-drchat-preview">
  <p className={styles.snapshotMeta}><strong>Prévia provisória · não publicável</strong><span>{view.range.start} a {view.range.end} · estado atual</span></p>
  <p className={styles.snapshotFoot}>Cobertura incompleta; ausência de registros não comprova zero operacional. Durações não homologadas.</p>
  {block.kind==='kpi'?<div className={styles.snapshotKpis}><div className={styles.snapshotKpi}>
   <strong>{formatDrchatMetric(view.metric,view.total)}</strong><span>{view.label}{view.sample===null?'':' · n='+view.sample}</span>
  </div></div>:view.rows.length===0?<p className={styles.snapshotMessage}>Nenhum grupo observado no período.</p>:block.kind==='table'?
   <div className={styles.snapshotScroll}><table className={styles.snapshotTable}><thead><tr><th>Grupo</th><th>{view.label}</th><th>Amostra</th></tr></thead><tbody>
    {view.rows.map(r=><tr key={r.key}><th scope="row">{r.name}</th><td>{formatDrchatMetric(view.metric,r.value)}</td><td>{r.sample??'—'}</td></tr>)}
   </tbody></table></div>:<Bars view={view} horizontal={block.chartOrientation==='horizontal'}/>}
  <p className={styles.snapshotFoot}>Total da coorte: {formatDrchatMetric(view.metric,view.total)} · {view.observedCount} conversas observadas.
   {block.kind!=='kpi'?' '+view.rows.length+' de '+view.groupCount+' grupos.':''}</p>
 </div>;
}
