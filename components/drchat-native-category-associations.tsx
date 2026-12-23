'use client';
import {useEffect,useState,useCallback} from 'react';
import {Link2,Unlink} from 'lucide-react';
import {nativeCodes,parseNativeAssociations,type NativeAssociation,type NativeCode} from '@/lib/drchat-native-associations';
import {parseOperationalCatalog} from '@/lib/drchat-operational-catalog';
const labels:Record<NativeCode,string>={'drchat-visao-geral':'Visão geral','drchat-plataformas':'Conversas por plataforma','drchat-origens':'Conversas por origem'};
const views:Record<NativeCode,string>={'drchat-visao-geral':'overview','drchat-plataformas':'platform','drchat-origens':'origin'};
export default function DrchatNativeCategoryAssociations({slug}:{slug:string}){
 const [state,setState]=useState<'loading'|'disabled'|'ready'|'error'>('loading');
 const [rows,setRows]=useState<NativeAssociation[]>([]);
 const [sources,setSources]=useState<{id:string;nome:string}[]>([]);
 const [busy,setBusy]=useState(false);
 const [message,setMessage]=useState('');
 const [pending,setPending]=useState<{id:string;codigo:NativeCode}|null>(null);
 const [confirm,setConfirm]=useState('');
 const load=useCallback(async(signal?:AbortSignal)=>{
  setState('loading');
  try{
   const response=await fetch('/api/drchat/categorias',{cache:'no-store',signal});
   if(response.status===404){setState('disabled');return;}
   if(!response.ok)throw Error();
   const parsed=parseNativeAssociations((await response.json()).rows);
   const catalog=await fetch('/api/drchat/catalogo',{cache:'no-store',signal});
   if(!catalog.ok)throw Error();
   const items=parseOperationalCatalog((await catalog.json()).rows);
   if(!parsed||!items)throw Error();
   if(signal?.aborted)return;
   setRows(parsed.filter(r=>r.topicSlug===slug));
   setSources(Array.from(new Map(items.map(i=>[i.id,{id:i.id,nome:i.nome}])).values()));
   setState('ready');
  }catch{if(!signal?.aborted)setState('error');}
 },[slug]);
 useEffect(()=>{const controller=new AbortController();void load(controller.signal);return()=>controller.abort();},[load]);
 async function mutate(id:string,codigo:NativeCode,remove:boolean){
  if(busy||state!=='ready'||(remove&&confirm!==codigo))return;
  setBusy(true);setMessage('');
  try{
   const response=await fetch('/api/drchat/categorias',{method:remove?'DELETE':'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id,codigo,topicSlug:slug})});
   if(!response.ok)throw Error();
   setPending(null);setConfirm('');
   setMessage(remove?'Vínculo removido. Dados e permissões da fonte preservados.':'Dashboard associado sem conceder acesso automaticamente.');
   await load();window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{setMessage('Não foi possível concluir a operação.');}finally{setBusy(false);}
 }
 if(state==='disabled')return null;
 return <div className="topic-association-options">
  <strong>Dashboards DrChat</strong>
  {state==='loading'?<p role="status">Carregando DrChat...</p>:state==='error'?<><p role="alert">Catálogo DrChat indisponível.</p><button type="button" className="outline-button" onClick={()=>void load()}>Tentar novamente</button></>:<>
   {rows.length===0&&<p>Nenhum dashboard DrChat associado.</p>}
   <ul className="topic-dashboard-items">{rows.map(r=><li className="topic-dashboard-entry" key={r.id+':'+r.codigo}>
    <div className="topic-dashboard-row"><a href={'/monitoramento/drchat/'+encodeURIComponent(r.id)+'?view='+views[r.codigo]}>{labels[r.codigo]}</a>
    <button type="button" className="outline-button" disabled={busy} onClick={()=>{setPending(r);setConfirm('');}}><Unlink size={14}/> Remover</button></div>
    {pending?.id===r.id&&pending.codigo===r.codigo&&<form className="topic-unlink-confirm" onSubmit={e=>{e.preventDefault();void mutate(r.id,r.codigo,true);}}>
     <label>Digite {r.codigo} para confirmar<input value={confirm} onChange={e=>setConfirm(e.target.value)} disabled={busy}/></label>
     <button type="submit" className="primary-button" disabled={busy||confirm!==r.codigo}>Confirmar remoção</button>
     <button type="button" className="outline-button" disabled={busy} onClick={()=>setPending(null)}>Cancelar</button>
    </form>}
   </li>)}</ul>
   {sources.map(s=><div key={s.id}><small>{s.nome}</small>{nativeCodes.filter(c=>!rows.some(r=>r.id===s.id&&r.codigo===c)).map(c=><button type="button" key={c} className="outline-button" disabled={busy} onClick={()=>void mutate(s.id,c,false)}><Link2 size={15}/> {labels[c]}</button>)}</div>)}
  </>}
  {message&&<p role="status">{message}</p>}
 </div>;
}
