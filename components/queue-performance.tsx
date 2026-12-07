'use client';

import { useState } from 'react';
import { BarChartHorizontal, Table2 } from 'lucide-react';
import type { QueueSnapshot } from '@/lib/ligsim-queue-snapshot';
import ChartTooltip, { pointFromMouse, pointFromFocus, type TooltipPoint } from './chart-tooltip';
import styles from './call-center.module.css';

const labels: Record<string,string> = {
  'FILA-CANCELAMENTO-REAGENDAMENTO':'Cancelamento / Reagendamento',
  'FILA-CONFIRMACAO-AGENDAMENTO':'Confirmação / Agendamento',
  'FILA-CONSULTA-OUTROS-CONVENIOS':'Outros convênios',
  'FILA-CONSULTA-PARTICULAR':'Consulta particular',
  'FILA-CONSULTA-SAMP':'Consulta SAMP',
  'FILA-EXAME':'Exames',
  'FILA-OUVIDORIA':'Ouvidoria',
  'FILA-TRANSBORDO':'Transbordo',
};
const displayName = (name:string) => Object.hasOwn(labels,name.toUpperCase()) ? labels[name.toUpperCase()] : name;
const number = (value:number) => value.toLocaleString('pt-BR');
const columns = ['Fila','Recebidas','Atendidas','Abandonadas','Em espera'];
type Mode = 'chart'|'table';

export default function QueuePerformance({rows,sourceUpdatedAt}:{rows:readonly QueueSnapshot[];sourceUpdatedAt:Date}){
  const [mode,setMode]=useState<Mode>('chart');
  const [hovered,setHovered]=useState<number|null>(null);
  const [focused,setFocused]=useState<number|null>(null);
  const [selected,setSelected]=useState<number|null>(null);
  const [point,setPoint]=useState<TooltipPoint|null>(null);
  const ranked=[...rows].sort((a,b)=>b.received-a.received||a.name.localeCompare(b.name,'pt-BR')||a.id-b.id);
  const max=Math.max(1,...ranked.map(row=>row.received));
  const active=rows.find(row=>row.id===(hovered??focused??selected));
  function changeMode(next:Mode){
    setMode(next);setHovered(null);setFocused(null);setSelected(null);setPoint(null);
  }
  return <section className={`panel ${styles.chart}`} aria-label="Estado atual das filas">
    <div className="panel-head">
      <div>
        <h2>Performance por fila</h2>
        <p>Volume de ligações recebidas</p>
        <p>Última coleta: {new Intl.DateTimeFormat('pt-BR',{
          timeZone:'America/Sao_Paulo',dateStyle:'short',timeStyle:'short',
        }).format(sourceUpdatedAt)} (Brasília). Não representa histórico horário.</p>
      </div>
      <div className={styles.queueViewSwitch} role="group" aria-label="Visualização das filas">
        <button type="button" aria-pressed={mode==='chart'} onClick={()=>changeMode('chart')}>
          <BarChartHorizontal size={16} aria-hidden="true"/> Gráfico
        </button>
        <button type="button" aria-pressed={mode==='table'} onClick={()=>changeMode('table')}>
          <Table2 size={16} aria-hidden="true"/> Tabela
        </button>
      </div>
    </div>
    {mode==='chart'?<>
      <div className={styles.queueChart} role="group" aria-label="Volume de ligações recebidas por fila">
        {ranked.map(queue=><button key={queue.id} type="button" className={styles.queueBarRow}
          data-testid="queue-performance-bar" aria-pressed={selected===queue.id}
          aria-label={`${queue.name}: ${number(queue.received)} recebidas, ${number(queue.answered)} atendidas, ${number(queue.abandoned)} abandonadas, ${number(queue.waiting)} em espera`}
          onMouseEnter={event=>{setHovered(queue.id);setPoint(pointFromMouse(event));}}
          onMouseMove={event=>{setHovered(queue.id);setPoint(pointFromMouse(event));}}
          onMouseLeave={()=>setHovered(null)}
          onFocus={event=>{setHovered(null);setFocused(queue.id);setPoint(pointFromFocus(event));}}
          onBlur={()=>setFocused(null)}
          onClick={event=>{setPoint(pointFromFocus(event));setSelected(old=>old===queue.id?null:queue.id);}}
          onKeyDown={event=>{if(event.key==='Escape'){setHovered(null);setFocused(null);setSelected(null);}}}>
          <span className={styles.queueBarLabel}>{displayName(queue.name)}</span>
          <span className={styles.queueBarTrack}>
            <span className={styles.queueBarFill} style={{width:`${queue.received/max*100}%`}}/>
          </span>
          <span className={styles.queueBarValue}>{number(queue.received)}</span>
        </button>)}
      </div>
      <ChartTooltip open={Boolean(active)} point={point} title={active?displayName(active.name):''}
        values={active?[
          {label:'Recebidas',value:number(active.received),color:'#2d74ca'},
          {label:'Atendidas',value:number(active.answered),color:'#12b981'},
          {label:'Abandonadas',value:number(active.abandoned),color:'#f05a73'},
          {label:'Em espera',value:number(active.waiting)},
        ]:[]} testId="queue-performance-tooltip"/>
    </>:<div className={styles.plotScroll}>
      <table className={styles.queueTable} aria-label="Detalhamento das filas">
        <thead><tr>{columns.map(column=><th key={column} scope="col">{column}</th>)}</tr></thead>
        <tbody>{rows.map(queue=><tr key={queue.id}>
          <th scope="row">{queue.name}</th>
          {[queue.received,queue.answered,queue.abandoned,queue.waiting].map((value,index)=>
            <td key={index}>{number(value)}</td>)}
        </tr>)}</tbody>
      </table>
    </div>}
    <p className={styles.hint}>Fonte listar_filas, último lote identificado pelo n8n. TMA/TME são médias simples dos valores informados pelas filas atendidas nesta coleta; não representam a média ponderada por chamadas. A hora da consulta não comprova uma atualização da coleta.</p>
  </section>;
}
