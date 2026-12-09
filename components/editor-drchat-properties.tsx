'use client';

import { useState } from 'react';
import { parseDrchatComponentConfig, type DrchatComponentSettings } from '@/lib/editor-drchat-settings';
import { localToday } from '@/lib/call-chart-data';
import type { VisualBlock } from '@/lib/editor-visual-layout';
import styles from './dashboard-visual-editor.module.css';

export default function EditorDrchatProperties({block,onApply}:{
 block:VisualBlock;
 onApply:(config:DrchatComponentSettings)=>void;
}) {
 const initial=block.drchatConfig!;
 const [start,setStart]=useState(initial.range.start);
 const [end,setEnd]=useState(initial.range.end);
 const [mode,setMode]=useState(initial.selection.mode);
 const [ids,setIds]=useState(initial.selection.mode==='selected'?initial.selection.ids.join('\n'):'');
 const [dimension,setDimension]=useState(initial.dimension==='total'?'equipe':initial.dimension);
 const [sortBy,setSortBy]=useState(initial.dimension==='total'?'metric':initial.sortBy);
 const [direction,setDirection]=useState(initial.dimension==='total'?'desc':initial.direction);
 const [limit,setLimit]=useState(initial.dimension==='total'?'10':String(initial.limit));
 const [error,setError]=useState('');
 function apply(){
  const config=parseDrchatComponentConfig({kind:block.kind,metric:block.metric,drchatConfig:{
   version:1,range:{start,end},
   selection:mode==='all'?{mode:'all'}:{mode:'selected',ids:ids.split(/\r?\n/).map(id=>id.trim()).filter(Boolean)},
   ...(block.kind==='kpi'?{dimension:'total'}:{dimension,sortBy,direction,limit:limit==='all'?'all':Number(limit)})
  }},localToday(new Date()));
  if (!config){setError('Revise o período, as equipes e os limites. Nenhuma configuração inválida foi enviada.');return;}
  setError('');onApply(config.drchatConfig);
 }
 return <>
  <div className={styles.control}>
   <label htmlFor="drchat-start">Data inicial DrChat</label>
   <input id="drchat-start" type="date" min="2026-05-26" value={start} onChange={e=>setStart(e.target.value)}/>
  </div>
  <div className={styles.control}>
   <label htmlFor="drchat-end">Data final DrChat</label>
   <input id="drchat-end" type="date" min={start} value={end} onChange={e=>setEnd(e.target.value)}/>
   <small>Intervalo fixo de até 366 dias encerrados, fuso de São Paulo.</small>
  </div>
  <div className={styles.control}>
   <label htmlFor="drchat-teams">Equipes DrChat</label>
   <select id="drchat-teams" value={mode} onChange={e=>setMode(e.target.value as typeof mode)}>
    <option value="all">Todas as equipes</option>
    <option value="selected">Informar equipes por ID</option>
   </select>
   {mode==='selected' && <>
    <label htmlFor="drchat-team-ids">IDs das equipes (um por linha)</label>
    <textarea id="drchat-team-ids" rows={4} value={ids} onChange={e=>setIds(e.target.value)}/>
    <small>Use somente identificadores conhecidos. O seletor nominal será integrado após a API de equipes autorizadas; a existência será validada na consulta.</small>
   </>}
  </div>
  {block.kind!=='kpi' && <>
   <div className={styles.control}>
    <label htmlFor="drchat-dimension">Agrupamento DrChat</label>
    <select id="drchat-dimension" value={dimension} onChange={e=>setDimension(e.target.value as typeof dimension)}>
     <option value="equipe">Equipe</option><option value="plataforma">Plataforma</option><option value="origem">Origem</option>
    </select>
   </div>
   <div className={styles.control}>
    <label htmlFor="drchat-sort">Ordenar DrChat por</label>
    <select id="drchat-sort" value={sortBy} onChange={e=>setSortBy(e.target.value as typeof sortBy)}>
     <option value="name">Nome</option><option value="metric">Indicador</option>
    </select>
   </div>
   <div className={styles.control}>
    <label htmlFor="drchat-direction">Direção DrChat</label>
    <select id="drchat-direction" value={direction} onChange={e=>setDirection(e.target.value as typeof direction)}>
     <option value="asc">Crescente</option><option value="desc">Decrescente</option>
    </select>
   </div>
   <div className={styles.control}>
    <label htmlFor="drchat-limit">Quantidade DrChat</label>
    <select id="drchat-limit" value={limit} onChange={e=>setLimit(e.target.value)}>
     <option value="5">5</option><option value="10">10</option><option value="20">20</option><option value="all">Todas</option>
    </select>
   </div>
  </>}
  {error && <p role="alert" className={styles.error}>{error}</p>}
  <button type="button" className={styles.secondaryButton} onClick={apply}>Aplicar configuração DrChat</button>
  <p className={styles.warning}>Somente configuração de rascunho. Clique em Aplicar para enviar os filtros ao salvamento automático. Dados reais somente na prévia administrativa habilitada; publicação bloqueada.</p>
 </>;
}
