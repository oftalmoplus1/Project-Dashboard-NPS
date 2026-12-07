'use client';

import { useEffect, useState } from 'react';
import { isCivilDate } from '@/lib/call-chart-data';
import { parseHourlyHistory, type HourlyHistoryRow } from '@/lib/hourly-history';
import ChartTooltip, { pointFromMouse, pointFromFocus, type TooltipPoint } from './chart-tooltip';

const blue = '#2d74ca';
const fmt = (value: number | null) => value === null ? 'Não disponível' : value.toLocaleString('pt-BR', { maximumFractionDigits: 2 });
const signed = (value: number | null, suffix = '') => value === null ? 'Não aplicável' : (value > 0 ? '+' : '') + fmt(value) + suffix;
const dateLabel = (value: string) => value.split('-').reverse().join('/');
const hourLabel = (hour: number) => String(hour).padStart(2, '0') + 'h';
const titleFor = (hour: number) => hourLabel(hour) + ' – ' + hourLabel(hour + 1);
type History = ReturnType<typeof parseHourlyHistory>;
const left = 48, right = 900, top = 18, bottom = 263;
const step = (right-left)/24;
const x = (hour: number) => left + (hour+.5)*step;

function details(row: HourlyHistoryRow) {
  return [
    {label:'Atual',value:fmt(row.atual),color:blue},
    {label:'Média de 6 meses',value:fmt(row.historico),color:'var(--text)'},
    {label:'Diferença',value:signed(row.diferenca)},
    {label:'Variação',value:signed(row.variacao,'%')},
    {label:'Dias atuais observados',value:String(row.dias_atuais)},
    {label:'Dias históricos observados',value:String(row.dias_historicos)},
    {label:'Meses históricos utilizados',value:String(row.meses_historicos)+' de 6'},
  ];
}

export default function HourlyLineChart({ start, end, refreshKey }: { start: string; end: string; refreshKey: number }) {
  const key = start+':'+end;
  const [snapshot,setSnapshot] = useState<{key:string;data:History}|null>(null);
  const [loading,setLoading] = useState(true);
  const [error,setError] = useState('');
  const [selected,setSelected] = useState<number|null>(null);
  const [hovered,setHovered] = useState<number|null>(null);
  const [focused,setFocused] = useState<number|null>(null);
  const [point,setPoint] = useState<TooltipPoint|null>(null);
  useEffect(()=>{
    const controller = new AbortController();
    let active = true;
    setLoading(true);setError('');setSelected(null);setHovered(null);setFocused(null);setPoint(null);
    async function load(){
      try {
        const response = await fetch('/api/chamadas/por-hora/historico?'+new URLSearchParams({start,end}),{cache:'no-store',signal:controller.signal});
        if (!response.ok) {
          if (response.status===401 || response.status===403) {
            if(active)setSnapshot(null);
            throw new Error('Sessão expirada ou acesso negado.');
          }
          throw new Error('Comparação histórica indisponível.');
        }
        const payload:unknown = await response.json();
        if (!payload || typeof payload!=='object' || !('asOf' in payload) || !isCivilDate(payload.asOf))
          throw new Error('Resposta histórica inválida.');
        const data = parseHourlyHistory(payload,{start,end},payload.asOf);
        if(active)setSnapshot({key,data});
      } catch(cause) {
        if(active&&!controller.signal.aborted)setError(cause instanceof Error?cause.message:'Falha na consulta histórica.');
      } finally {if(active)setLoading(false);}
    }
    void load();
    return ()=>{active=false;controller.abort();};
  },[start,end,key,refreshKey]);
  const data = snapshot?.key===key?snapshot.data:null;
  const rows = data?.rows ?? [];
  const ceiling = Math.max(4,Math.ceil(Math.max(0,...rows.flatMap(row=>[row.atual??0,row.historico??0]))/4)*4);
  const y = (value:number)=>bottom-value/ceiling*(bottom-top);
  const highlight = hovered??focused??selected;
  const activeRow = highlight===null?null:rows[highlight];
  const selectedRow = selected===null?null:rows[selected];
  const historyPath = data?.diasHistoricos ? rows.map((row,index)=>(index?'L':'M')+x(row.hora)+','+y(row.historico!)).join(' ') : '';
  return <section className="panel" style={{padding:20,marginBottom:18,minWidth:0}}>
    <div className="panel-head"><div><h2>Chamadas por hora</h2></div></div>
    {loading&&<p role="status">Atualizando comparação histórica...</p>}
    {error&&<p role="alert">{error} {data?'Exibindo a última consulta válida do mesmo período.':'Nenhum valor foi estimado.'}</p>}
    {data&&<>
      <div style={{overflowX:'auto',maxWidth:'100%'}}>
        <svg viewBox="0 0 920 305" role="group" aria-label="Chamadas recebidas por hora, período atual e média histórica"
          style={{display:'block',width:'100%',minWidth:720,height:'auto'}}>
          {[0,1,2,3,4].map(index=><g key={index} aria-hidden="true">
            <line x1={left} x2={right} y1={y(ceiling*index/4)} y2={y(ceiling*index/4)} stroke="var(--border)" strokeDasharray="3 4"/>
            <text x={left-8} y={y(ceiling*index/4)+4} textAnchor="end" fontSize={11} fill="var(--muted)">{fmt(ceiling*index/4)}</text>
          </g>)}
          {rows.map(row=><g key={row.hora} aria-hidden="true">
            <text x={x(row.hora)} y={286} textAnchor="middle" fontSize={11} fill="var(--muted)">{hourLabel(row.hora)}</text>
            {row.atual!==null&&<rect data-testid="hourly-current-bar" x={x(row.hora)-step*.36} y={y(row.atual)}
              width={step*.72} height={bottom-y(row.atual)} rx={3} fill={blue} opacity={highlight===null||highlight===row.hora?1:.72}/>}
          </g>)}
          {historyPath&&<g aria-hidden="true" pointerEvents="none">
            <path data-testid="hourly-mean-line" d={historyPath} fill="none" stroke="var(--text)" strokeWidth={2} strokeDasharray="7 5" strokeLinejoin="round"/>
            {rows.map(row=><circle key={row.hora} data-testid="hourly-mean-marker" cx={x(row.hora)} cy={y(row.historico!)}
              r={highlight===row.hora?5:3} fill="var(--text)"/>)}
          </g>}
          {highlight!==null&&<line data-testid="hourly-crosshair" x1={x(highlight)} x2={x(highlight)} y1={top} y2={bottom}
            stroke="var(--muted)" strokeDasharray="4 4" pointerEvents="none"/>}
          {/* Full contiguous bands cover bars, zero-height bars, markers and every segment of the historical line.
              A single target per hour avoids competing mouse handlers and preserves keyboard/touch access. */}
          {rows.map(row=><rect key={row.hora} data-testid="hourly-hour-target" x={left+row.hora*step} y={top-5}
            width={step} height={bottom-top+10} fill="transparent" role="button" tabIndex={0}
            aria-pressed={selected===row.hora}
            aria-label={titleFor(row.hora)+': atual '+fmt(row.atual)+', média de 6 meses '+fmt(row.historico)+' chamadas por dia'}
            style={{cursor:'pointer'}}
            onMouseEnter={event=>{setHovered(row.hora);setPoint(pointFromMouse(event));}}
            onMouseMove={event=>{setHovered(row.hora);setPoint(pointFromMouse(event));}}
            onMouseLeave={()=>setHovered(null)}
            onFocus={event=>{setHovered(null);setFocused(row.hora);setPoint(pointFromFocus(event));}}
            onBlur={()=>setFocused(null)}
            onClick={event=>{setPoint(pointFromMouse(event));setSelected(old=>old===row.hora?null:row.hora);}}
            onKeyDown={event=>{
              if(event.key==='Enter'||event.key===' '){event.preventDefault();setPoint(pointFromFocus(event));setSelected(old=>old===row.hora?null:row.hora);}
              if(event.key==='Escape'){setSelected(null);setHovered(null);setFocused(null);}
            }}/>)}
        </svg>
      </div>
      <ChartTooltip open={Boolean(activeRow)} point={point} title={activeRow?titleFor(activeRow.hora):''}
        values={activeRow?details(activeRow):[]} note="Médias em chamadas por dia observado." testId="hourly-history-tooltip"/>
      <div style={{display:'flex',flexWrap:'wrap',justifyContent:'center',alignItems:'center',gap:18,fontSize:12}}>
        <span><svg aria-hidden="true" width="25" height="12" style={{verticalAlign:'middle',marginRight:6}}><path d="M0 6H25" stroke="var(--text)" strokeDasharray="5 3" strokeWidth="2"/><circle cx="12.5" cy="6" r="3" fill="var(--text)"/></svg>Média de 6 meses</span>
        <span><i aria-hidden="true" style={{display:'inline-block',width:10,height:10,borderRadius:2,marginRight:6,background:blue}}/>Período atual</span>
      </div>
      {selectedRow&&<div role="status" style={{fontSize:12,marginTop:12}}>{titleFor(selectedRow.hora)} · Atual: {fmt(selectedRow.atual)} · Histórico: {fmt(selectedRow.historico)} · Variação: {signed(selectedRow.variacao,'%')}{' '}
        <button type="button" className="outline-button" onClick={()=>{setSelected(null);setFocused(null);setHovered(null);}}>Fechar</button></div>}
      {!data.diasAtuais&&<p role="status">Sem registros de chamadas recebidas no período atual.</p>}
      {!data.diasHistoricos&&<p role="status">Sem histórico disponível.</p>}
      <p style={{fontSize:12,color:'var(--muted)',marginTop:12}}>
        Chamadas por dia observado · Horário de Brasília · Histórico: {dateLabel(data.window.start)} a {dateLabel(data.window.end)} · {data.mesesHistoricos} de 6 meses com registros.
        {data.diaAtualParcial?' O dia atual está parcial; as faixas ainda não transcorridas podem apresentar zero e a comparação é provisória.':''}
        {' '}Dias sem registros não integram a média; a cobertura integral da coleta não está comprovada.
      </p>
    </>}
  </section>;
}
