'use client';

import { MessageCircle, CheckCircle2, Clock3, Activity, Layers3, Percent } from 'lucide-react';
import { DrchatBars } from './editor-drchat-block';
import { formatDrchatMetric, type DrchatView } from '@/lib/editor-drchat-view';

import type { DrchatNativeSection } from '@/lib/drchat-native-catalog';
export type { DrchatNativeSection } from '@/lib/drchat-native-catalog';
export type DrchatNativeData = {
 overview: readonly DrchatView[];
 platform: DrchatView | null;
 origin: DrchatView | null;
};

const metrics = [
 { key: 'iniciadas', label: 'Conversas iniciadas', icon: MessageCircle, tone: 'blue' },
 { key: 'concluidas', label: 'Conversas concluídas', icon: CheckCircle2, tone: 'teal' },
 { key: 'pendentes', label: 'Conversas pendentes', icon: Clock3, tone: 'yellow' },
 { key: 'em_andamento', label: 'Conversas em andamento', icon: Activity, tone: 'blue' },
 { key: 'outras', label: 'Outras situações', icon: Layers3, tone: 'yellow' },
 { key: 'taxa_conclusao_pct', label: 'Taxa de conclusão', icon: Percent, tone: 'teal' },
] as const;

// Presentation only: the caller must supply validated, authorized operational data.
export default function DrchatNativeDashboard({ section, data }: {
 section: DrchatNativeSection;
 data: DrchatNativeData;
}) {
 if (section === 'overview') {
  return <div className="stats-grid" aria-label="Indicadores de atendimento digital">
   {metrics.map(({ key, label, icon: Icon, tone }) => {
    const view = data.overview.find(item => item.metric === key);
    return <div className="stat-card" key={key}>
     <div className="stat-top"><span>{label}</span><span className={'stat-icon ' + tone}><Icon size={19} aria-hidden="true"/></span></div>
     <strong>{view ? formatDrchatMetric(key, view.total) : 'N/A'}</strong>
     <small>{view ? view.range.start + ' a ' + view.range.end + ' · estado atual' : 'Indicador indisponível'}</small>
    </div>;
   })}
  </div>;
 }
 const view = section === 'platform' ? data.platform : data.origin;
 const title = section === 'platform' ? 'Conversas por plataforma' : 'Conversas por origem';
 return <section className="panel" aria-label={title}>
  {!view ? <p role="status">Indicador indisponível.</p> : <>
   <p>{view.range.start} a {view.range.end} · estado atual</p>
   {view.rows.length === 0 ? <p role="status">Nenhum grupo observado.</p> :
    <div style={{height: 320, minWidth: 0}}><DrchatBars view={view} horizontal={false}/></div>}
   <div className="table-wrap"><table>
    <thead><tr><th scope="col">{section === 'platform' ? 'Plataforma' : 'Origem'}</th><th scope="col">Conversas iniciadas</th></tr></thead>
    <tbody>{view.rows.map(row => <tr key={row.key}><th scope="row">{row.name}</th><td>{formatDrchatMetric(view.metric,row.value)}</td></tr>)}</tbody>
   </table></div>
  </>}
 </section>;
}
