'use client';
import { useEffect,useMemo,useState } from 'react';
import { localToday } from '@/lib/call-chart-data';
import { drchatBlockQuery,type DrchatPayload } from '@/lib/editor-drchat-view';
import { parseDrchatPayload,parseDrchatQuery } from '@/lib/drchat-preview-contract';
import type { VisualBlock } from '@/lib/editor-visual-layout';

export type DrchatPreviewState={status:'idle'|'loading'|'error'}|{status:'ready';data:DrchatPayload};
const idle:DrchatPreviewState={status:'idle'};
/** Requests are shared by query, at most three in flight; stale results are never displayed. */
export function useEditorDrchatPreview(blocks:readonly VisualBlock[],enabled:boolean,refresh:number){
 const today=localToday(new Date());
 const keys=JSON.stringify(enabled?[...new Set(blocks.map(b=>drchatBlockQuery(b,today)).filter((k):k is string=>k!==null))].sort():[]);
 const generation=JSON.stringify([keys,refresh,today]);
 const [state,setState]=useState<{generation:string;results:Record<string,DrchatPreviewState>}>({generation:'',results:{}});
 const queries=useMemo(()=>JSON.parse(keys) as string[],[keys]);
 useEffect(()=>{
  if(!enabled||queries.length===0)return;
  const controller=new AbortController();
  let next=0;
  async function worker(){
   while(!controller.signal.aborted&&next<queries.length){
    const key=queries[next++];
    let result:DrchatPreviewState;
    try{
     const response=await fetch('/api/drchat/indicadores/diagnostico?'+key,{cache:'no-store',signal:controller.signal,redirect:'error'});
     if(!response.ok)throw Error('Consulta indisponível.');
     const data=parseDrchatPayload(await response.json(),parseDrchatQuery(new URLSearchParams(key),today));
     result={status:'ready',data};
    }catch{result={status:'error'};}
    if(controller.signal.aborted)return;
    setState(previous=>({generation,results:{...(previous.generation===generation?previous.results:{}),[key]:result}}));
   }
  }
  for(let i=0;i<Math.min(3,queries.length);i++)void worker();
  return ()=>controller.abort();
 },[enabled,queries,generation,today]);
 return (block:VisualBlock):DrchatPreviewState=>{
  if(!enabled)return idle;
  const key=drchatBlockQuery(block,today);
  if(!key)return {status:'error'};
  return state.generation===generation?(state.results[key]??{status:'loading'}):{status:'loading'};
 };
}
