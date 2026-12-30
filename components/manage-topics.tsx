'use client';

import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { FolderPlus, Folder, LoaderCircle, RefreshCw, ShieldCheck, ChevronDown, Link2, Pencil, Trash2, X, Save, Unlink } from 'lucide-react';
import { callCenterTopicLabel } from '@/lib/call-center-design';
import Link from 'next/link';
import {useDrchatNativeCategoryAssociations,nativeLabels,nativeViews} from './drchat-native-category-associations';
import {nativeCodes} from '@/lib/drchat-native-associations';
import { existingDashboards, type DashboardItem } from '@/lib/dashboard-registry';

type Topico={
 id:string;
 nome:string;
 slug:string;
 posicao:number;
 quantidade_dashboards:number;
};
type ListResponse={rows?:Topico[];error?:string};
type CreateResponse={id?:string;error?:string};

export default function ManageTopics(){
 const [topicos,setTopicos]=useState<Topico[]>([]);
 const [loading,setLoading]=useState(true);
 const [ready,setReady]=useState(false);
 const [error,setError]=useState('');
 const [name,setName]=useState('');
 const [saving,setSaving]=useState(false);
 const [message,setMessage]=useState('');
 const [opened,setOpened]=useState<string|null>(null);
 const [itemsByTopic,setItemsByTopic]=useState<Record<string,DashboardItem[]>>({});
 const [loadingTopic,setLoadingTopic]=useState(false);
 const [linking,setLinking]=useState('');
 const [pendingUnlink,setPendingUnlink]=useState<{slug:string;codigo:string;nome:string}|null>(null);
 const [confirmCode,setConfirmCode]=useState('');
 const [unlinking,setUnlinking]=useState(false);
 const [editingSlug,setEditingSlug]=useState<string|null>(null);
 const [editName,setEditName]=useState('');
 const [deletingSlug,setDeletingSlug]=useState<string|null>(null);
 const [confirmSlug,setConfirmSlug]=useState('');
 const [mutating,setMutating]=useState(false);
 const native=useDrchatNativeCategoryAssociations(opened);
 const nativeRows=native.rows.filter(row=>row.topicSlug===opened);
 const nativeOptions=native.state==='ready'?native.sources.flatMap(source=>nativeCodes.filter(codigo=>!nativeRows.some(row=>row.id===source.id&&row.codigo===codigo)).map(codigo=>({source,codigo}))):[];
 const associationBusy=!!linking||unlinking||native.busy;

 const load=useCallback(async()=>{
  setLoading(true);
  setError('');
  try{
   const response=await fetch('/api/catalogo/topicos',{cache:'no-store'});
   const payload:ListResponse=await response.json();
   if(!response.ok||!Array.isArray(payload.rows)){
    setReady(false);
    setError(payload.error??'Não foi possível consultar as categorias.');
    return;
   }
   setTopicos(payload.rows);
   setReady(true);
  }catch{
   setReady(false);
   setError('Não foi possível consultar o catálogo de categorias.');
  }finally{setLoading(false);}
 },[]);

 useEffect(()=>{void load();},[load]);

 async function create(event:FormEvent<HTMLFormElement>){
  event.preventDefault();
  if(!ready||saving)return;
  setSaving(true);
  setError('');
  setMessage('');
  try{
   const response=await fetch('/api/catalogo/topicos',{
    method:'POST',
    headers:{'Content-Type':'application/json'},
    body:JSON.stringify({nome:name.trim()}),
   });
   const result:CreateResponse=await response.json();
   if(!response.ok){
    setError(result.error??'Não foi possível criar a categoria.');
    return;
   }
   setName('');
   setMessage('Categoria criada. Nenhum usuário recebeu acesso automaticamente.');
   await load();
   window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{
   setError('Não foi possível salvar a categoria.');
  }finally{setSaving(false);}
 }

 async function loadDashboards(slug:string) {
  setLoadingTopic(true);
  setError('');
  try {
   const response=await fetch(`/api/catalogo/topicos/${slug}/dashboards`,{cache:'no-store'});
   const data:{rows?:DashboardItem[];error?:string}=await response.json();
   if(!response.ok||!Array.isArray(data.rows)){
    setError(data.error??'Não foi possível carregar os dashboards da categoria.');
    return;
   }
   setItemsByTopic(old=>({...old,[slug]:data.rows!}));
  } catch {
   setError('Não foi possível consultar os dashboards vinculados.');
  } finally {setLoadingTopic(false);}
 }
 function toggleTopic(slug:string){
  if(associationBusy)return;
  native.setPending(null);native.setConfirm('');
  setPendingUnlink(null);setConfirmCode('');
  if(opened===slug){setOpened(null);return;}
  setOpened(slug);
  void loadDashboards(slug);
 }
 async function associate(slug:string,codigo:string){
  if(associationBusy)return;
  setLinking(codigo);
  setError('');
  setMessage('');
  try{
   const response=await fetch(`/api/catalogo/topicos/${slug}/dashboards`,{
    method:'POST',
    headers:{'Content-Type':'application/json'},
    body:JSON.stringify({codigo}),
   });
   const result:{error?:string}=await response.json();
   if(!response.ok){
    setError(result.error??'Não foi possível associar o dashboard.');
    return;
   }
   setMessage('Dashboard associado sem duplicar dados nem conceder novas permissões.');
   await Promise.all([load(),loadDashboards(slug)]);
   window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{
   setError('Não foi possível concluir a associação.');
  }finally{setLinking('');}
 }

 function prepareUnlink(slug:string,dashboard:DashboardItem){
  if(associationBusy)return;
  native.setPending(null);native.setConfirm('');
  setPendingUnlink({slug,codigo:dashboard.codigo,nome:dashboard.nome});
  setConfirmCode('');setError('');setMessage('');
 }
 async function unlinkDashboard(event:FormEvent<HTMLFormElement>){
  event.preventDefault();
  const target=pendingUnlink;
  if(!target||confirmCode!==target.codigo||associationBusy)return;
  setUnlinking(true);setError('');setMessage('');
  try{
   const response=await fetch('/api/catalogo/topicos/'+encodeURIComponent(target.slug)+'/dashboards',{
    method:'DELETE',
    headers:{'Content-Type':'application/json'},
    body:JSON.stringify({codigo:target.codigo,confirmar_codigo:confirmCode})
   });
   const data:{error?:string;result?:{permissoes_contextuais_revogadas?:number}}=await response.json();
   if(!response.ok){
    setError(data.error??'Não foi possível remover o dashboard da categoria.');
    return;
   }
   setItemsByTopic(old=>({...old,
     [target.slug]:(old[target.slug]??[]).filter(item=>item.codigo!==target.codigo)
   }));
   setPendingUnlink(null);setConfirmCode('');
   const revoked=data.result?.permissoes_contextuais_revogadas??0;
   setMessage('Dashboard removido desta categoria. Definição e dados originais preservados.'
    +(revoked>0?' Permissões contextuais revogadas: '+revoked+'.':''));
   await Promise.all([load(),loadDashboards(target.slug)]);
   window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{setError('Não foi possível remover o dashboard da categoria.');}
  finally{setUnlinking(false);}
 }

 function startEdit(topico:Topico) {
  setEditingSlug(topico.slug);
  setEditName(callCenterTopicLabel(topico));
  setDeletingSlug(null);setConfirmSlug('');setMessage('');setError('');
 }
 function startDelete(topico:Topico) {
  setDeletingSlug(topico.slug);setConfirmSlug('');
  setEditingSlug(null);setMessage('');setError('');
 }
 async function updateTopic(event:FormEvent<HTMLFormElement>,slug:string) {
  event.preventDefault();
  if(mutating||!editName.trim())return;
  setMutating(true);setError('');setMessage('');
  try {
   const response=await fetch('/api/catalogo/topicos/'+encodeURIComponent(slug),{
    method:'PATCH',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({nome:editName.trim()})
   });
   const data:{error?:string}=await response.json();
   if(!response.ok){setError(data.error??'Não foi possível atualizar a categoria.');return;}
   setEditingSlug(null);setMessage('Categoria atualizada. O endereço e as permissões foram preservados.');
   await load();window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{setError('Não foi possível atualizar a categoria.');}finally{setMutating(false);}
 }
 async function deleteTopic(event:FormEvent<HTMLFormElement>,slug:string) {
  event.preventDefault();
  if(mutating||associationBusy||confirmSlug!==slug)return;
  setMutating(true);setError('');setMessage('');
  try{
   const response=await fetch('/api/catalogo/topicos/'+encodeURIComponent(slug),{
    method:'DELETE',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({confirmar_slug:slug})
   });
   const data:{error?:string}=await response.json();
   if(!response.ok){setError(data.error??'Não foi possível excluir a categoria.');return;}
   setDeletingSlug(null);setConfirmSlug('');setOpened(null);setItemsByTopic({});
   setMessage('Categoria excluída; dashboards e dados operacionais foram preservados.');
   await Promise.all([load(),native.load()]);window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{setError('Não foi possível excluir a categoria.');}finally{setMutating(false);}
 }

 return <section className="panel manage-topics" aria-label="Gerenciar categorias">
  <div className="panel-head">
   <div>
    <h2>Gerenciar categorias</h2>
    <p>Organize as categorias de Meus Dashboards. O acesso começa sempre restrito.</p>
   </div>
   <button type="button" className="outline-button" disabled={loading} onClick={()=>void load()}>
    <RefreshCw size={16}/> Atualizar
   </button>
  </div>
  <div className="manage-topics-content">
   <div className="notice">
    <ShieldCheck size={17}/>
    <span>Somente administradores podem criar, editar e excluir categorias. Alterar o nome preserva links e permissões; excluir remove apenas a categoria e seus vínculos.</span>
   </div>
   {error&&<div role="alert" className="topic-message topic-error">{error}
    {!ready&&<p>Se a estrutura ainda não foi instalada, o cadastro permanecerá indisponível até a validação do banco.</p>}
   </div>}
   {message&&<p role="status" className="topic-message topic-success">{message}</p>}
   <form className="topic-create-form" onSubmit={create}>
    <label htmlFor="topic-name">Nome da nova categoria</label>
    <div className="topic-create-row">
     <input id="topic-name" value={name} onChange={e=>setName(e.target.value)}
      placeholder="Ex.: Call Center" maxLength={120} required disabled={!ready||saving}/>
     <button type="submit" className="primary-button"
      disabled={!ready||saving||!name.trim()}>
      {saving?<LoaderCircle size={16}/>:<FolderPlus size={16}/>}
      {saving?'Criando...':'Criar categoria'}
     </button>
    </div>
    <small>A categoria será criada sem permissões para gerentes ou usuários comuns.</small>
   </form>
   <div className="topic-list-header">
    <h3>Categorias cadastradas</h3>
    <span className="subtle-pill">{ready?topicos.length:0} categorias</span>
   </div>
   {loading?<p className="topic-empty" role="status">Carregando catálogo...</p>
   :ready&&topicos.length===0?<p className="topic-empty">Nenhuma categoria cadastrada.</p>
   :ready&&<div className="topic-list">
     {topicos.map(t=><div className="topic-list-group" key={t.id}>
      <button type="button" className="topic-list-item topic-toggle" onClick={()=>toggleTopic(t.slug)} aria-expanded={opened===t.slug} aria-controls={`topic-details-${t.slug}`}>
       <Folder size={19}/>
       <span className="topic-list-info"><strong>{callCenterTopicLabel(t)}</strong><small>{t.quantidade_dashboards+native.rows.filter(row=>row.topicSlug===t.slug).length} {t.quantidade_dashboards+native.rows.filter(row=>row.topicSlug===t.slug).length===1?'dashboard associado':'dashboards associados'}</small></span>
       <span className="subtle-pill">#{t.posicao+1}</span>
       <ChevronDown size={16} className={opened===t.slug?'topic-chevron expanded':'topic-chevron'}/>
      </button>
      <div className="topic-action-buttons">
       <button type="button" className="outline-button" onClick={()=>startEdit(t)} disabled={mutating||saving||associationBusy}><Pencil size={14}/> Editar</button>
       <button type="button" className="outline-button topic-delete-button" onClick={()=>startDelete(t)} disabled={mutating||saving}><Trash2 size={14}/> Excluir</button>
      </div>
      {editingSlug===t.slug&&<form className="topic-inline-form" onSubmit={event=>void updateTopic(event,t.slug)}>
       <label htmlFor={`edit-topic-${t.slug}`}>Nome da categoria (endereço e permissões não mudam)</label>
       <div className="topic-create-row">
        <input id={`edit-topic-${t.slug}`} value={editName} required minLength={1} maxLength={120}
         onChange={event=>setEditName(event.target.value)} disabled={mutating}/>
        <button type="submit" className="primary-button" disabled={mutating||!editName.trim()}><Save size={15}/> Salvar</button>
        <button type="button" className="outline-button" disabled={mutating} onClick={()=>setEditingSlug(null)}><X size={15}/> Cancelar</button>
       </div>
      </form>}
      {deletingSlug===t.slug&&<form className="topic-delete-confirm" onSubmit={event=>void deleteTopic(event,t.slug)}>
       <strong>Excluir definitivamente a categoria {callCenterTopicLabel(t)}?</strong>
       <p>Serão desfeitos os vínculos de dashboards e as permissões desta categoria. Os dashboards originais e dados operacionais serão preservados.</p>
       <label htmlFor={`delete-topic-${t.slug}`}>Digite <b>{t.slug}</b> para confirmar</label>
       <div className="topic-create-row">
        <input id={`delete-topic-${t.slug}`} value={confirmSlug} autoComplete="off"
         onChange={event=>setConfirmSlug(event.target.value)} disabled={mutating}/>
        <button type="submit" className="primary-button" disabled={mutating||confirmSlug!==t.slug}><Trash2 size={15}/> Confirmar exclusão</button>
        <button type="button" className="outline-button" disabled={mutating} onClick={()=>setDeletingSlug(null)}>Cancelar</button>
       </div>
      </form>}
      {opened===t.slug&&<div id={`topic-details-${t.slug}`} className="topic-details">
       <div className="topic-details-header">
        <strong>Dashboards desta categoria</strong>
        <Link href={`/meus-dashboards/${t.slug}`} className="outline-button">Abrir categoria</Link>
       </div>
       {loadingTopic?<p role="status">Carregando dashboards...</p>
       :<>
        {native.state==='loading'&&<p role="status">Carregando dashboards...</p>}
        {native.state==='error'&&<p role="alert">Parte do catálogo está indisponível. <button type="button" className="outline-button" onClick={()=>void native.load()}>Tentar novamente</button></p>}
        {native.message&&<p role="status">{native.message}</p>}
        {(itemsByTopic[t.slug]??[]).length===0&&nativeRows.length===0&&['ready','disabled'].includes(native.state)
         ?<p>Nenhum dashboard associado.</p>
         :<ul className="topic-dashboard-items">
          {(itemsByTopic[t.slug]??[]).map(d=><li key={d.codigo} className="topic-dashboard-entry">
           <div className="topic-dashboard-row">
            <Link href={`/meus-dashboards/${t.slug}?dashboard=${d.codigo}`}>{d.nome}</Link>
            <div className="topic-dashboard-entry-actions">
             <small>{d.estado}</small>
             <button type="button" className="outline-button topic-unlink-button"
              onClick={()=>prepareUnlink(t.slug,d)} disabled={associationBusy||loadingTopic}
              aria-label={`Remover ${d.nome} da categoria ${callCenterTopicLabel(t)}`}>
              <Unlink size={14}/> Remover
             </button>
            </div>
           </div>
           {pendingUnlink?.slug===t.slug&&pendingUnlink.codigo===d.codigo&&
            <form className="topic-unlink-confirm" onSubmit={event=>void unlinkDashboard(event)}>
             <strong>Remover “{d.nome}” apenas de {callCenterTopicLabel(t)}?</strong>
             <p>O dashboard continuará disponível para outras categorias. Permissões individuais ligadas a este vínculo serão revogadas. Nenhum gráfico ou dado operacional será apagado.</p>
             <label htmlFor={`unlink-${t.slug}-${d.codigo}`}>Digite <b>{d.codigo}</b> para confirmar</label>
             <div className="topic-create-row">
              <input id={`unlink-${t.slug}-${d.codigo}`} value={confirmCode}
               onChange={event=>setConfirmCode(event.target.value)} disabled={unlinking}
               autoComplete="off" maxLength={100}/>
              <button type="submit" className="primary-button"
               disabled={unlinking||confirmCode!==d.codigo}><Unlink size={14}/>
               {unlinking?'Removendo...':'Confirmar remoção'}</button>
              <button type="button" className="outline-button" disabled={unlinking}
               onClick={()=>{setPendingUnlink(null);setConfirmCode('');}}>Cancelar</button>
             </div>
            </form>}
          </li>)}
          {nativeRows.map(d=><li className="topic-dashboard-entry" key={d.id+':'+d.codigo}>
           <div className="topic-dashboard-row">
            <Link href={'/monitoramento/drchat/'+encodeURIComponent(d.id)+'?view='+nativeViews[d.codigo]}>{nativeLabels[d.codigo]}</Link>
            <div className="topic-dashboard-entry-actions">
             <small>publicado</small>
             <button type="button" className="outline-button topic-unlink-button" disabled={associationBusy}
              onClick={()=>{setPendingUnlink(null);setConfirmCode('');native.setPending(d);native.setConfirm('');}}>
              <Unlink size={14}/> Remover
             </button>
            </div>
           </div>
           {native.pending?.id===d.id&&native.pending.codigo===d.codigo&&
            <form className="topic-unlink-confirm" onSubmit={event=>{event.preventDefault();void native.mutate(d.id,d.codigo,true);}}>
             <strong>Remover “{nativeLabels[d.codigo]}” apenas de {callCenterTopicLabel(t)}?</strong>
             <p>Os dados e as permissões da fonte serão preservados.</p>
             <label htmlFor={'unlink-native-'+d.id+'-'+d.codigo}>Digite <b>{d.codigo}</b> para confirmar</label>
             <div className="topic-create-row">
              <input id={'unlink-native-'+d.id+'-'+d.codigo} value={native.confirm} autoComplete="off"
               onChange={event=>native.setConfirm(event.target.value)} disabled={native.busy}/>
              <button type="submit" className="primary-button" disabled={associationBusy||native.confirm!==d.codigo}><Unlink size={14}/> Confirmar remoção</button>
              <button type="button" className="outline-button" disabled={native.busy} onClick={()=>native.setPending(null)}>Cancelar</button>
             </div>
            </form>}
          </li>)}
         </ul>}
        <div className="topic-association-options">
         <strong>Adicionar dashboard existente</strong>
         {existingDashboards.filter(d=>!(itemsByTopic[t.slug]??[]).some(current=>current.codigo===d.codigo)).map(d=>
           <button type="button" key={d.codigo} className="outline-button"
            onClick={()=>void associate(t.slug,d.codigo)} disabled={associationBusy||loadingTopic}>
            <Link2 size={15}/> {linking===d.codigo?'Associando...':d.nome}
           </button>
         )}
         {nativeOptions.map(({source,codigo})=><button type="button" key={source.id+':'+codigo} className="outline-button" title={source.nome} disabled={associationBusy} onClick={()=>void native.mutate(source.id,codigo,false)}><Link2 size={15}/> {nativeLabels[codigo]}{native.sources.length>1?' — '+source.nome:''}</button>)}
         {['ready','disabled'].includes(native.state)&&nativeOptions.length===0&&existingDashboards.every(d=>(itemsByTopic[t.slug]??[]).some(current=>current.codigo===d.codigo))
           &&<small>Todos os dashboards existentes estão associados.</small>}
        </div>
       </>}
      </div>}
     </div>)}
   </div>}
  </div>
 </section>;
}
