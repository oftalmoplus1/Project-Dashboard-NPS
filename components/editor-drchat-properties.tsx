'use client';

import { useEffect, useState } from 'react';
import {parseDrchatTeams,type DrchatTeam} from '@/lib/drchat-team-directory';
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
 const [ids,setIds]=useState<string[]>(initial.selection.mode==='selected'?[...initial.selection.ids]:[]);
 const [directory,setDirectory]=useState<{status:'idle'|'loading'|'ready'|'error';teams:DrchatTeam[]}>({status:'idle',teams:[]});
 const [reload,setReload]=useState(0);
 useEffect(()=>{
  if(mode!=='selected')return;
  const controller=new AbortController();
  async function load(){
   try{
    const response=await fetch('/api/drchat/equipes',{cache:'no-store',signal:controller.signal});
    if(!response.ok)throw Error('Indisponível');
    const raw:unknown=await response.json();
    if(!raw||typeof raw!=='object'||!('equipes' in raw))throw Error('Inválido');
    const teams=parseDrchatTeams(raw.equipes);
    if(!controller.signal.aborted)setDirectory({status:'ready',teams});
   }catch{if(!controller.signal.aborted)setDirectory({status:'error',teams:[]});}
  }
  void load();return ()=>controller.abort();
 },[mode,reload]);
 const missing=directory.status==='ready'?ids.filter(id=>!directory.teams.some(t=>t.id===id)):[];
 const [dimension,setDimension]=useState(initial.dimension==='total'?'equipe':initial.dimension);
 const [sortBy,setSortBy]=useState(initial.dimension==='total'?'metric':initial.sortBy);
 const [direction,setDirection]=useState(initial.dimension==='total'?'desc':initial.direction);
 const [limit,setLimit]=useState(initial.dimension==='total'?'10':String(initial.limit));
 const [error,setError]=useState('');
 function apply(){
  if(mode==='selected'&&(directory.status!=='ready'||missing.length>0)){setError('Confira a lista autorizada de equipes antes de aplicar.');return;}
  const config=parseDrchatComponentConfig({kind:block.kind,metric:block.metric,drchatConfig:{
   version:1,range:{start,end},
   selection:mode==='all'?{mode:'all'}:{mode:'selected',ids:[...ids]},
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
   <select id="drchat-teams" value={mode} onChange={e=>{setMode(e.target.value as typeof mode);if(e.target.value==='selected')setDirectory({status:'loading',teams:[]});}}>
    <option value="all">Todas as equipes</option>
    <option value="selected">Selecionar equipes por nome</option>
   </select>
   {mode==='selected' && <>
    {directory.status==='ready'?<>
     <div className={styles.queueSelectionList} role="group" aria-label="Equipes DrChat selecionadas">
      {directory.teams.map(t=><label key={t.id} className={styles.queueOption}>
       <input type="checkbox" checked={ids.includes(t.id)} disabled={!ids.includes(t.id)&&ids.length>=100}
        onChange={e=>setIds(previous=>e.target.checked?[...previous.filter(id=>id!==t.id),t.id]:previous.filter(id=>id!==t.id))}/>
       <span>{t.nome}</span>
      </label>)}
     </div>
     <small>{ids.length} equipe(s) selecionada(s). Mantenha pelo menos uma; até 100.</small>
     {directory.teams.length===0&&<small>Nenhuma equipe autorizada disponível.</small>}
     {missing.length>0&&<p role="alert" className={styles.error}>{missing.length} equipe(s) do rascunho não consta(m) no catálogo.
      <button type="button" onClick={()=>setIds(previous=>previous.filter(id=>!missing.includes(id)))}>Remover seleções indisponíveis</button></p>}
    </>:directory.status==='error'?<><small role="alert">Catálogo de equipes indisponível. As seleções anteriores foram preservadas.</small>
      <button type="button" className={styles.secondaryButton} onClick={()=>{setDirectory({status:'loading',teams:[]});setReload(v=>v+1);}}>Recarregar equipes</button></>:<small role="status">Consultando equipes autorizadas...</small>}
    <small>A lista inclui equipes sem movimento. Nenhuma ausência de conversa é interpretada como zero operacional.</small>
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
