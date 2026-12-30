'use client';
import {useEffect,useState} from 'react';
import Link from 'next/link';
import {reviewDrchatOperationalCandidate,parseOperationalBlockSelector} from '@/lib/drchat-operational-candidate';
import {buildOperationalView} from '@/lib/drchat-operational-payload';
import {localToday} from '@/lib/call-chart-data';
import type {VisualBlock} from '@/lib/editor-visual-layout';
import type {DrchatView} from '@/lib/editor-drchat-view';
import DrchatNativeDashboard, {type DrchatNativeSection} from './drchat-native-dashboard';
import DrchatOperationalBlock from './drchat-operational-block';
import styles from './dashboard-visual-editor.module.css';
import cc from './call-center.module.css';
import {RefreshCw,ShieldCheck} from 'lucide-react';

type Snapshot={version:number;blocks:{block:VisualBlock;view:DrchatView}[];checkpoint:string};
type State={cycle:number;status:'loading'}|{cycle:number;status:'error'}|{cycle:number;status:'ready';snapshot:Snapshot};
const formatTime=(date:string)=>new Intl.DateTimeFormat('pt-BR',{timeZone:'America/Sao_Paulo',dateStyle:'short',timeStyle:'short'}).format(new Date(date));
export default function DrchatOperationalMonitor({dashboardId,canManagePermissions,initialSection=null,embeddedSection}:{dashboardId:string;canManagePermissions:boolean;initialSection?:DrchatNativeSection|null;embeddedSection?:DrchatNativeSection}){
 const [nativeSection,setNativeSection]=useState<DrchatNativeSection|null>(initialSection);
 const [cycle,setCycle]=useState(0);
 const [state,setState]=useState<State>({cycle:0,status:'loading'});
 const visible=state.cycle===cycle?state:null;
 useEffect(()=>{
  const controller=new AbortController();
  let refreshTimer:ReturnType<typeof setTimeout>|undefined;
  async function get(url:string):Promise<unknown>{
   const res=await fetch(url,{cache:'no-store',redirect:'error',signal:controller.signal});
   if(!res.ok)throw Error('Indisponível');
   return res.json();
  }
  async function load(){
   try{
    const raw=await get('/api/editor/dashboards/'+encodeURIComponent(dashboardId)+'/published');
    if(!raw||typeof raw!=='object'||Array.isArray(raw))throw Error('Versão inválida');
    const data=raw as Record<string,unknown>;
    const versionId=data.versionId;
    const candidate=reviewDrchatOperationalCandidate(data.blocks,localToday(new Date()));
    if(typeof versionId!=='string'||typeof data.version!=='number'||!Number.isSafeInteger(data.version)||data.version<1||!candidate.readyForReview)throw Error('Versão inválida');
    const blocks=candidate.plan.blocks;
    const result:Snapshot['blocks']=new Array(blocks.length);
    let cursor=0;
    async function worker(){
     while(cursor<blocks.length&&!controller.signal.aborted){
      const index=cursor++,block=blocks[index];
      const selector=parseOperationalBlockSelector({versionId,blockId:block.id});
      if(!selector)throw Error('Seletor inválido');
      const payload=await get('/api/drchat/operacional/'+encodeURIComponent(dashboardId)+'?'+new URLSearchParams(selector));
      result[index]={block,view:buildOperationalView(block,payload,{dashboardId,...selector},localToday(new Date()))};
     }
    }
    await Promise.all(Array.from({length:Math.min(3,blocks.length)},()=>worker()));
    if(controller.signal.aborted)return;
    // Conservative freshness: oldest checkpoint of the independent block reads.
    const checkpoint=result.reduce((old,row)=>row.view.checkpoint&&Date.parse(row.view.checkpoint)<Date.parse(old)?row.view.checkpoint:old,result[0].view.checkpoint??'');
    setState({cycle,status:'ready',snapshot:{version:data.version,blocks:result,checkpoint}});
   }catch{
    if(!controller.signal.aborted){setState({cycle,status:'error'});controller.abort();}
   }finally{
    if(!controller.signal.aborted)refreshTimer=setTimeout(()=>setCycle(v=>v+1),60000);
   }
  }
  void load();
  return ()=>{controller.abort();if(refreshTimer!==undefined)clearTimeout(refreshTimer);};
 },[dashboardId,cycle]);
 const nativeData=visible?.status==='ready'?{
  overview:visible.snapshot.blocks.filter(({block})=>block.kind==='kpi'&&block.drchatConfig?.dimension==='total').map(({view})=>view),
  platform:visible.snapshot.blocks.find(({block})=>block.metric==='iniciadas'&&block.drchatConfig?.dimension==='plataforma'&&block.drchatConfig.limit==='all')?.view??null,
  origin:visible.snapshot.blocks.find(({block})=>block.metric==='iniciadas'&&block.drchatConfig?.dimension==='origem'&&block.drchatConfig.limit==='all')?.view??null,
 }:null;
 if(embeddedSection)return <div className={cc.workspace} aria-busy={!visible||visible.status==='loading'}>
  <div className={cc.header}>
   <div><p>{visible?.status==='ready'?'Atualizado em '+formatTime(visible.snapshot.checkpoint)+' · São Paulo':'Indicadores de atendimento digital'}</p></div>
   <div style={{display:'flex',gap:8,flexWrap:'wrap',justifyContent:'flex-end'}}>
    {canManagePermissions&&visible?.status==='ready'&&<Link className="outline-button" href={'/monitoramento/drchat/'+encodeURIComponent(dashboardId)+'/permissoes'}><ShieldCheck size={16}/> Permissões</Link>}
    <button type="button" className="outline-button" onClick={()=>setCycle(v=>v+1)} disabled={!visible||visible.status==='loading'}><RefreshCw size={16}/> Atualizar</button>
   </div>
  </div>
  {!visible||visible.status==='loading'?<p role="status" className={cc.loading}>Carregando indicadores...</p>:visible.status==='error'?<p className={cc.alert} role="alert">Dashboard indisponível ou acesso não autorizado. Nenhum dado anterior será exibido.</p>:nativeData&&<DrchatNativeDashboard section={embeddedSection} data={nativeData}/>}
 </div>;
 return <main className={styles.drchatMonitor}>
  <header className={styles.drchatMonitorHeader}><div><Link href={canManagePermissions?'/dashboards':'/configuracoes'}>Voltar ao menu</Link><h1>Atendimento Digital — DrChat</h1>
   {visible?.status==='ready'&&<p>Versão {visible.snapshot.version} · Dados atualizados até {formatTime(visible.snapshot.checkpoint)} · São Paulo</p>}</div>
   {canManagePermissions&&visible?.status==='ready'&&<Link href={'/monitoramento/drchat/'+encodeURIComponent(dashboardId)+'/permissoes'}>Permissões</Link>}
   <button type="button" onClick={()=>setCycle(v=>v+1)} disabled={!visible||visible.status==='loading'}>Atualizar</button>
  </header>
  {!visible||visible.status==='loading'?<p role="status">Consultando versão publicada...</p>:visible.status==='error'?<p role="alert">Dashboard indisponível ou acesso não autorizado. Nenhum dado anterior será exibido.</p>:
   <><nav aria-label="Visualizações DrChat" style={{display:'flex',gap:12,flexWrap:'wrap',marginBottom:16}}>
    <button type="button" aria-pressed={nativeSection===null} onClick={()=>setNativeSection(null)}>Publicado</button>
    {([{key:'overview',label:'Visão geral'},{key:'platform',label:'Plataformas'},{key:'origin',label:'Origens'}] as const).map(item=><button key={item.key} type="button" aria-pressed={nativeSection===item.key} onClick={()=>setNativeSection(item.key)}>{item.label}</button>)}
   </nav>
   {nativeSection&&nativeData?<DrchatNativeDashboard section={nativeSection} data={nativeData}/>:<div className={styles.canvasScroll}><section className={styles.drchatMonitorGrid} aria-label="Dashboard publicado">
    {visible.snapshot.blocks.map(({block,view})=><article key={block.id} className={styles.block} style={{gridColumn:(block.x+1)+' / span '+block.w,gridRow:(block.y+1)+' / span '+block.h}}>
     <div className={styles.blockTop}><strong title={block.title}>{block.title}</strong></div><DrchatOperationalBlock block={block} view={view}/>
    </article>)}
   </section></div>}</>}
 </main>;
}
