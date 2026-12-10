'use client';
import {useEffect,useRef,useState} from 'react';
import Link from 'next/link';
import {parseAclSnapshot,type AclSnapshot,type AclUser} from '@/lib/drchat-operational-acl';
import styles from './dashboard-visual-editor.module.css';
export default function DrchatOperationalAcl({dashboardId}:{dashboardId:string}){
 const url='/api/drchat/operacional/'+encodeURIComponent(dashboardId)+'/permissoes';
 const [cycle,setCycle]=useState(0);
 const [snapshot,setSnapshot]=useState<AclSnapshot|null>(null);
 const [status,setStatus]=useState<'loading'|'ready'|'saving'|'error'>('loading');
 const lock=useRef(false);
 useEffect(()=>{
  const controller=new AbortController();
  async function load(){
   try{
    const response=await fetch(url,{cache:'no-store',redirect:'error',signal:controller.signal});
    if(!response.ok)throw Error('Indisponível');
    const data=parseAclSnapshot(await response.json());
    if(!data)throw Error('Resposta inválida');
    if(!controller.signal.aborted){setSnapshot(data);setStatus('ready');lock.current=false;}
   }catch{if(!controller.signal.aborted){setSnapshot(null);setStatus('error');lock.current=false;}}
  }
  void load();return ()=>controller.abort();
 },[url,cycle]);
 async function change(user:AclUser){
  if(status!=='ready'||lock.current||!snapshot||(!user.granted&&!user.manager))return;
  if(!window.confirm((user.granted?'Revogar':'Conceder')+' acesso a '+(user.email??'este gestor')+' somente neste dashboard?'))return;
  lock.current=true;setStatus('saving');
  try{
   const response=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({userId:user.id,grant:!user.granted,revision:snapshot.revision}),cache:'no-store',redirect:'error'});
   const result=await response.json();
   if(!response.ok||(result.revision!==snapshot.revision&&result.revision!==snapshot.revision+1))throw Error('Não confirmado');
   setSnapshot(null);setStatus('loading');setCycle(v=>v+1);
  }catch{setSnapshot(null);setStatus('error');lock.current=false;}
 }
 return <main className={styles.drchatMonitor}>
  <header className={styles.drchatMonitorHeader}><div><h1>Permissões · DrChat</h1><p>Concessão individual de acesso ao dashboard publicado.</p></div><Link href={'/monitoramento/drchat/'+encodeURIComponent(dashboardId)}>Abrir monitoramento</Link></header>
  <p><Link href="/dashboards">Voltar para gerenciar dashboards</Link></p>
  {status==='loading'||status==='saving'?<p role="status">Consultando permissões...</p>:status==='error'?<div role="alert"><p>Operação não confirmada ou dashboard indisponível. Recarregue antes de tentar novamente.</p><button type="button" onClick={()=>{setStatus('loading');setCycle(v=>v+1);}}>Recarregar</button></div>:snapshot&&<>
   <p>Revisão de permissões: {snapshot.revision}. Nenhuma concessão automática.</p>
   {snapshot.users.length===0?<p>Nenhum gestor disponível.</p>:<div className={styles.snapshotScroll}><table className={styles.snapshotTable}><thead><tr><th>Gestor</th><th>Permissão</th><th>Ação</th></tr></thead><tbody>
    {snapshot.users.map(u=><tr key={u.id}><th scope="row">{u.email??'Usuário sem e-mail'}{!u.manager&&' (perfil alterado)'}</th><td>{u.granted?'Concedida':'Não concedida'}</td><td><button type="button" className={styles.secondaryButton} disabled={!u.manager&&!u.granted} onClick={()=>void change(u)}>{u.granted?'Revogar':'Conceder'}</button></td></tr>)}
   </tbody></table></div>}
  </>}
 </main>;
}
