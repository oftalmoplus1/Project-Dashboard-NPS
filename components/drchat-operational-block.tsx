'use client';
import {DrchatBars} from './editor-drchat-block';
import {formatDrchatMetric,type DrchatView} from '@/lib/editor-drchat-view';
import type {VisualBlock} from '@/lib/editor-visual-layout';
import styles from './dashboard-visual-editor.module.css';
export default function DrchatOperationalBlock({block,view}:{block:VisualBlock;view:DrchatView}){
 const period=view.range.start+' a '+view.range.end+' · estado atual';
 if(block.kind==='kpi')return <div className={styles.drchatKpiContainer} data-testid="drchat-operational-block">
  <div className={styles.drchatKpiMeta}><span>{period}</span></div>
  <strong className={styles.drchatKpiValue}>{formatDrchatMetric(view.metric,view.total)}</strong>
  <div className={styles.drchatKpiDetail}><span>{view.observedCount} conversas observadas</span></div>
 </div>;
 return <div className={styles.drchatGroupedContainer} data-testid="drchat-operational-block">
  <p className={styles.snapshotMeta}>{period}</p>
  {view.rows.length===0?<p className={styles.snapshotMessage}>Nenhum grupo observado.</p>:block.kind==='table'?
   <div className={styles.snapshotScroll}><table className={styles.snapshotTable}><thead><tr><th>Grupo</th><th>{view.label}</th></tr></thead><tbody>
    {view.rows.map(r=><tr key={r.key}><th scope="row">{r.name}</th><td>{formatDrchatMetric(view.metric,r.value)}</td></tr>)}
   </tbody></table></div>:<DrchatBars view={view} horizontal={block.chartOrientation==='horizontal'}/>}
  <p className={styles.drchatGroupFoot}>Total: {formatDrchatMetric(view.metric,view.total)} · {view.rows.length} de {view.groupCount} grupos.</p>
 </div>;
}
