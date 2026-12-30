'use client';
import {useEffect,useState,useCallback} from 'react';

import {nativeCodes,parseNativeAssociations,type NativeAssociation,type NativeCode} from '@/lib/drchat-native-associations';
import {parseOperationalCatalog} from '@/lib/drchat-operational-catalog';
export const nativeLabels:Record<NativeCode,string>={'drchat-visao-geral':'Visão geral DrChat','drchat-plataformas':'Conversas por plataforma','drchat-origens':'Conversas por origem'};
export const nativeViews:Record<NativeCode,string>={'drchat-visao-geral':'overview','drchat-plataformas':'platform','drchat-origens':'origin'};
export function useDrchatNativeCategoryAssociations(slug:string|null){
 const [state,setState]=useState<'loading'|'disabled'|'ready'|'error'>('loading');
 const [rows,setRows]=useState<NativeAssociation[]>([]);
 const [sources,setSources]=useState<{id:string;nome:string}[]>([]);
 const [busy,setBusy]=useState(false);
 const [message,setMessage]=useState('');
 const [pending,setPending]=useState<{id:string;codigo:NativeCode}|null>(null);
 const [confirm,setConfirm]=useState('');
 const load=useCallback(async(signal?:AbortSignal)=>{
  setState('loading');setRows([]);setSources([]);
  if(!slug){setState('disabled');return;}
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
  if(!slug||busy||state!=='ready'||(remove&&confirm!==codigo))return;
  setBusy(true);setMessage('');
  try{
   const response=await fetch('/api/drchat/categorias',{method:remove?'DELETE':'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id,codigo,topicSlug:slug})});
   if(!response.ok)throw Error();
   setPending(null);setConfirm('');
   setMessage(remove?'Vínculo removido. Dados e permissões da fonte preservados.':'Dashboard associado sem conceder acesso automaticamente.');
   await load();window.dispatchEvent(new Event('dashboard-topics-updated'));
  }catch{setMessage('Não foi possível concluir a operação.');}finally{setBusy(false);}
 }
 return {state,rows,sources,busy,message,pending,confirm,setPending,setConfirm,mutate,load};
}
