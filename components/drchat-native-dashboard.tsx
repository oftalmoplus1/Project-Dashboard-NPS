'use client';

import { MessageCircle, CheckCircle2, Clock3, Activity, Layers3, Percent } from 'lucide-react';
import { DrchatBars } from './editor-drchat-block';
import cc from './call-center.module.css';
import styles from './drchat-native-dashboard.module.css';
import { formatDrchatMetric, type DrchatView } from '@/lib/editor-drchat-view';

import type { DrchatNativeSection } from '@/lib/drchat-native-catalog';
export type { DrchatNativeSection } from '@/lib/drchat-native-catalog';
export type DrchatNativeData = {
 overview: readonly DrchatView[];
 platform: DrchatView | null;
 origin: DrchatView | null;
};

const metrics = [
 { key: 'iniciadas', label: 'Conversas iniciadas', icon: MessageCircle, tone: 'neutral' },
 { key: 'concluidas', label: 'Conversas concluídas', icon: CheckCircle2, tone: 'positive' },
 { key: 'pendentes', label: 'Conversas pendentes', icon: Clock3, tone: 'neutral' },
 { key: 'em_andamento', label: 'Conversas em andamento', icon: Activity, tone: 'neutral' },
 { key: 'outras', label: 'Outras situações', icon: Layers3, tone: 'neutral' },
 { key: 'taxa_conclusao_pct', label: 'Taxa de conclusão', icon: Percent, tone: 'positive' },
] as const;

// Presentation only: the caller must supply validated, authorized operational data.
export default function DrchatNativeDashboard({ section, data }: {
 section: DrchatNativeSection;
 data: DrchatNativeData;
}) {
 const periodView=section==='overview'?data.overview[0]:section==='platform'?data.platform:data.origin;
 const period=periodView?periodView.range.start.split('-').reverse().join('/')+' a '+periodView.range.end.split('-').reverse().join('/'):null;
 const periodLabel=period?<p className={cc.hint}>Período: {period} · situação atual das conversas</p>:null;
 if (section === 'overview') {
  return <div className={cc.stack} aria-label="Indicadores de atendimento digital">
   {periodLabel}
   <div className={styles.metrics}>
    {metrics.map(({key,label,icon:Icon,tone})=>{
     const view=data.overview.find(item=>item.metric===key);
     return <section className={cc.card} aria-label={label} key={key}>
      <div className={cc.cardHeader}><h3>{label}</h3><Icon size={19} aria-hidden="true"/></div>
      <p className={cc.value+' '+(tone==='positive'?styles.positive:'')}>{view?formatDrchatMetric(key,view.total):'—'}</p>
      {!view&&<p className={cc.hint}>Indicador indisponível</p>}
     </section>;
    })}
   </div>
  </div>;
 }
 const view=section==='platform'?data.platform:data.origin;
 const groupLabel=section==='platform'?'Plataforma':'Origem';
 return <div className={cc.stack}>
  {periodLabel}
  {!view?<p className={cc.alert} role="status">Indicador indisponível.</p>:<>
   <section className={cc.card} aria-label={'Conversas por '+groupLabel.toLowerCase()}>
    <div className={cc.cardHeader}><h3>Conversas iniciadas</h3></div>
    <p className={cc.value}>{formatDrchatMetric(view.metric,view.total)}</p>
    {view.rows.length===0?<p className={cc.loading} role="status">Nenhum grupo observado.</p>:<div className={styles.chart}><DrchatBars view={view} horizontal={false}/></div>}
   </section>
   <section className={cc.card} aria-label={'Detalhamento por '+groupLabel.toLowerCase()}>
    <div className="table-wrap"><table className={cc.queueTable}>
     <thead><tr><th scope="col">{groupLabel}</th><th scope="col">Conversas iniciadas</th></tr></thead>
     <tbody>{view.rows.map(row=><tr key={row.key}><th scope="row">{row.name}</th><td>{formatDrchatMetric(view.metric,row.value)}</td></tr>)}</tbody>
    </table></div>
   </section>
  </>}
 </div>;
}
