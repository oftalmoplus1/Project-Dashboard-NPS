'use client';
import {useEffect,useState} from 'react';
import Link from 'next/link';
import {parseOperationalCatalog,type OperationalCatalogItem} from '@/lib/drchat-operational-catalog';
import {drchatNativeLinks} from '@/lib/drchat-native-catalog';

export default function DrchatNativeCatalogPanel({query,revision}:{query:string;revision:number}){
 const [state,setState]=useState<{status:'loading'|'error'|'ready';rows:OperationalCatalogItem[]}>({status:'loading',rows:[]});
 useEffect(()=>{
  const controller=new AbortController();
  async function load(){
   setState({status:'loading',rows:[]});
   try{
    const response=await fetch('/api/drchat/catalogo',{cache:'no-store',redirect:'error',signal:controller.signal});
    if(!response.ok)throw Error('Catálogo indisponível');
    const payload=await response.json();
    const rows=parseOperationalCatalog(payload?.rows);
    if(!rows)throw Error('Catálogo inválido');
    if(!controller.signal.aborted)setState({status:'ready',rows});
   }catch{if(!controller.signal.aborted)setState({status:'error',rows:[]});}
  }
  void load();
  return ()=>controller.abort();
 },[revision]);
 const term=query.trim().toLocaleLowerCase('pt-BR');
 const rows=state.rows.flatMap(item=>drchatNativeLinks(item).map(link=>({item,link}))).filter(({item,link})=>
  ['DrChat',item.nome,item.topicName,link.label].join(' ').toLocaleLowerCase('pt-BR').includes(term));
 return <section className="panel" aria-label="Catálogo operacional DrChat">
  <div className="panel-head"><div><h2>DrChat</h2><p>Visualizações dos monitoramentos autorizados e suas categorias atuais.</p></div></div>
  {state.status==='loading'?<p role="status">Carregando DrChat...</p>:state.status==='error'?<p role="alert">Catálogo DrChat indisponível.</p>:
   rows.length===0?<p>Nenhuma visualização correspondente.</p>:<div className="table-wrap"><table>
    <thead><tr><th scope="col">Dashboard</th><th scope="col">Categoria</th><th scope="col">Monitoramento</th><th scope="col">Acessar</th></tr></thead>
    <tbody>{rows.map(({item,link})=><tr key={link.key}><td>{link.label}</td><td>{item.topicName}</td><td>{item.nome}</td><td><Link href={link.href}>Abrir</Link></td></tr>)}</tbody>
   </table></div>}
 </section>;
}
