'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import Image from 'next/image';
import { usePathname } from 'next/navigation';
import { ChevronDown, CircleHelp, Menu, PanelLeftClose, PanelLeftOpen, Moon, Sun, X, ShieldCheck, Folder, Tv, Minimize2 } from 'lucide-react';
import { sections, sectionDescriptions, type Section } from '@/lib/navigation';
import { callCenterTopicLabel, CALL_CENTER_NAV_ITEMS, type CallCenterView } from '@/lib/call-center-design';
import callCenterStyles from './call-center.module.css';
import SectionContent from './section-content';
import LogoutButton from './logout-button';
import {parseOperationalCatalog,type OperationalCatalogItem} from '@/lib/drchat-operational-catalog';
import {parseNativeAssociations,type NativeAssociation} from '@/lib/drchat-native-associations';
import type {NativeTopicTab} from '@/lib/drchat-native-catalog';
import DrchatOperationalMonitor from './drchat-operational-monitor';
import type { DashboardItem } from '@/lib/dashboard-registry';

type TopicView={
 nome:string;
 slug:string;
 dashboards:DashboardItem[];
 nativeTabs?:NativeTopicTab[];
 activeCode:string|null;
};
type TopicNav={nome:string;slug:string};
const isOldDrchatReport=(item:OperationalCatalogItem)=>item.topicSlug==='drchat'&&item.nome.trim().toLocaleLowerCase('pt-BR').normalize('NFD').replace(/[\u0300-\u036f]/g,'')==='relatorio drchat';


export default function AppShell({section,callView='overview',role,topic}:{section:Section;callView?:CallCenterView;role:'administrador'|'gestor';topic?:TopicView}){
 const pathname=usePathname();
 const [dark,setDark]=useState(false);
 const [themeReady,setThemeReady]=useState(false);
 const [openGroup,setOpenGroup]=useState<string|null>(null);
 const [mobileOpen,setMobileOpen]=useState(false);
 const [sidebarCollapsed,setSidebarCollapsed]=useState(false);
 const [sidebarReady,setSidebarReady]=useState(false);
 const [desktopNav,setDesktopNav]=useState(false);
 const [query,setQuery]=useState('');
 const presentationRef=useRef<HTMLElement|null>(null);
 const hideExitTimer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const [presenting,setPresenting]=useState(false);
 const [exitVisible,setExitVisible]=useState(false);
 const [presentationError,setPresentationError]=useState('');
 const showExit=useCallback(()=>{
   setExitVisible(true);
   if(hideExitTimer.current)clearTimeout(hideExitTimer.current);
   hideExitTimer.current=setTimeout(()=>setExitVisible(false),3000);
 },[]);
 useEffect(()=>{
   const sync=()=>{
     const active=document.fullscreenElement===presentationRef.current;
     setPresenting(active);
     if(active)showExit();
     else{
       setExitVisible(false);
       if(hideExitTimer.current)clearTimeout(hideExitTimer.current);
       hideExitTimer.current=null;
     }
   };
   document.addEventListener('fullscreenchange',sync);
   return()=>{
     document.removeEventListener('fullscreenchange',sync);
     if(hideExitTimer.current)clearTimeout(hideExitTimer.current);
   };
 },[showExit]);
 const enterPresentation=async()=>{
   setPresentationError('');
   try{
     if(!presentationRef.current?.requestFullscreen)throw new Error('Fullscreen indisponível');
     await presentationRef.current.requestFullscreen();
   }catch{
     setPresentationError('Não foi possível iniciar a apresentação em tela cheia neste navegador.');
   }
 };
 const exitPresentation=async()=>{
   if(document.fullscreenElement===presentationRef.current){
     try{await document.exitFullscreen();}catch{
       setPresentationError('Não foi possível sair da apresentação. Use Esc.');
     }
   }
 };

 const [topics,setTopics]=useState<TopicNav[]>([]);
 const [operational,setOperational]=useState<OperationalCatalogItem[]>([]);
 const [nativeMenu,setNativeMenu]=useState<NativeAssociation[]>([]);
 const [topicsLoading,setTopicsLoading]=useState(true);
 useEffect(()=>{setDark(window.localStorage.getItem('dashboard-theme')==='dark');setThemeReady(true)},[]);
 useEffect(()=>{if(!themeReady)return;document.documentElement.dataset.theme=dark?'dark':'light';window.localStorage.setItem('dashboard-theme',dark?'dark':'light')},[dark,themeReady]);
 const hasTopic=Boolean(topic);
 const topicSlug=topic?.slug;
 useEffect(()=>{setOpenGroup(hasTopic||section==='configuracoes'||role==='gestor'?'Meus Dashboards':sections.find(s=>s.slug===section)?.group ?? 'Meus Dashboards')},[section,hasTopic,topicSlug,role]);
 useEffect(()=>{
  let live=true;
  async function getTopics(){
   try{
    const response=await fetch('/api/catalogo/topicos',{cache:'no-store'});
    const payload:unknown=await response.json();
    if(!response.ok||!payload||typeof payload!=='object'||!('rows' in payload))return;
    const rows=(payload as {rows?:unknown}).rows;
    if(Array.isArray(rows) && rows.every((r:unknown)=>
      !!r&&typeof r==='object' && typeof (r as TopicNav).slug==='string'
      && typeof (r as TopicNav).nome==='string')){
      if(live)setTopics(rows as TopicNav[]);
    }
   }catch{
    // No fallback permissivo: sem catalogo nao exibir links protegidos.
   }finally{if(live)setTopicsLoading(false);}
  }
  let request=0;
  async function getOperational(){
   const id=++request;setOperational([]);setNativeMenu([]);
   try{
    const response=await fetch('/api/drchat/catalogo',{cache:'no-store',redirect:'error'});
    if(response.ok){
     const data=await response.json();const rows=parseOperationalCatalog(data?.rows);
     if(live&&id===request&&rows)setOperational(rows.filter(item=>!isOldDrchatReport(item)));
    }
   }catch{/* fail closed */}
   try{
    if(role==='gestor'){
     const nativeResponse=await fetch('/api/drchat/categorias',{cache:'no-store',redirect:'error'});
     if(!nativeResponse.ok)return;
     const native=parseNativeAssociations((await nativeResponse.json()).rows);
     if(live&&id===request&&native)setNativeMenu(native);
    }
   }catch{/* fail closed */}
  }
  void getTopics();void getOperational();
  const onTopicsChanged=()=>{setTopicsLoading(true);void getTopics();void getOperational();};
  const onFocus=()=>{void getOperational();};
  window.addEventListener('focus',onFocus);
  window.addEventListener('dashboard-topics-updated',onTopicsChanged);
  return ()=>{live=false;window.removeEventListener('dashboard-topics-updated',onTopicsChanged);window.removeEventListener('focus',onFocus);};
 },[pathname,role]);
 useEffect(()=>{setMobileOpen(false)},[pathname]);
 useEffect(()=>{setSidebarCollapsed(window.localStorage.getItem('dashboard-sidebar-collapsed')==='true');setSidebarReady(true)},[]);
 useEffect(()=>{if(sidebarReady)window.localStorage.setItem('dashboard-sidebar-collapsed',String(sidebarCollapsed))},[sidebarCollapsed,sidebarReady]);
 useEffect(()=>{const media=window.matchMedia('(min-width: 761px)');const sync=()=>setDesktopNav(media.matches);sync();media.addEventListener('change',sync);return()=>media.removeEventListener('change',sync)},[]);
 const active=sections.find(s=>s.slug===section)!;
 const admin=role==='administrador';
 const nativeActive=topic?.nativeTabs?.find(tab=>tab.codigo===topic?.activeCode);
 const drchatLive=Boolean(nativeActive);
 const callsLive = section === 'chamadas'&&!drchatLive;
 const dashboardLive=callsLive||drchatLive;
 const menuTopics=Array.from(new Map([...topics,...nativeMenu.map(item=>({nome:item.topicName,slug:item.topicSlug}))].map(item=>[item.slug,item])).values());
 const heading=topic?callCenterTopicLabel(topic):callsLive?'Call Center':active.label;
 const headingDescription=topic?'Dashboards associados a esta categoria, conforme permissões.':sectionDescriptions[section];
 const presentationAvailable=section==='chamadas'||section==='inicio'||Boolean(topic?.dashboards.length);

 return <div className={`app-root ${sidebarCollapsed?'sidebar-collapsed':''} ${dashboardLive?callCenterStyles.shell:''}`}>
  {mobileOpen && <button className="backdrop" aria-label="Fechar menu" onClick={()=>setMobileOpen(false)}/>}
  <aside className={`sidebar ${mobileOpen?'sidebar-open':''}`} aria-label="Navegação principal">
   <div className="brand"><div className="brand-mark"><Image src="/logo-empresa.png" width={48} height={48} alt="Logomarca da empresa" priority/></div><div className="brand-copy"><strong>dashboard<span>_tools</span></strong><small>Business intelligence</small></div><button type="button" className="icon-button desktop-collapse" title={sidebarCollapsed?'Expandir menu lateral':'Recolher menu lateral'} aria-label={sidebarCollapsed?'Expandir menu lateral':'Recolher menu lateral'} aria-expanded={!sidebarCollapsed} onClick={()=>setSidebarCollapsed(v=>!v)}>{sidebarCollapsed?<PanelLeftOpen size={19}/>:<PanelLeftClose size={19}/>}</button><button className="mobile-close icon-button" aria-label="Fechar menu" onClick={()=>setMobileOpen(false)}><X size={18}/></button></div>
   <div className="workspace-label"><span className="workspace-icon">D</span><div className="workspace-copy"><strong>Ambiente corporativo</strong><small>{dashboardLive ? 'Indicadores conectados' : 'Espaço de demonstração'}</small></div><ChevronDown size={15}/></div>
   <nav className="side-nav" aria-label="Categorias">
    {(['Meus Dashboards','Administração'] as const).filter(group=>group!=='Administração'||admin).map(group=>{
      const expanded=openGroup===group;
      const items=group==='Administração'?sections.filter(item=>item.group===group && !['operacoes','auditoria','inicio'].includes(item.slug)):[];
      return <div className="nav-group accordion-group" key={group}>
        <button type="button" title={group} className={`accordion-trigger ${expanded?'expanded':''}`} aria-expanded={expanded} aria-controls={`nav-group-${group}`} onClick={()=>setOpenGroup(expanded?null:group)}>
          <span>{group}</span><ChevronDown size={16} aria-hidden="true"/>
        </button>
        <div id={`nav-group-${group}`} className={`accordion-panel ${expanded?'expanded':''}`} inert={!expanded && !(sidebarCollapsed && desktopNav)}>
          <div className="accordion-panel-inner">
            {group==='Meus Dashboards' && topicsLoading && <span className="nav-no-access">Carregando categorias...</span>}
            {group==='Meus Dashboards' && !topicsLoading && menuTopics.length===0 && operational.length===0 && <span className="nav-no-access">Nenhuma categoria autorizada.</span>}
            {group==='Meus Dashboards' && menuTopics.map(t=><Link
              key={t.slug} href={`/meus-dashboards/${t.slug}`} title={callCenterTopicLabel(t)}
              className={`nav-item nav-topic-item ${topic?.slug===t.slug?'active':''}`}
              aria-current={topic?.slug===t.slug?'page':undefined}>
              <Folder size={18} strokeWidth={1.9}/><span className="nav-item-label">{callCenterTopicLabel(t)}</span>
             </Link>)}
            {group==='Meus Dashboards' && operational.map(d=><Link key={d.topicSlug+':'+d.id} href={'/monitoramento/drchat/'+encodeURIComponent(d.id)} title={d.topicName+' · '+d.nome} className="nav-item nav-topic-item"><Tv size={18} strokeWidth={1.9}/><span className="nav-item-label">{d.topicName+' · '+d.nome}</span></Link>)}
            {items.map(item=>{const Icon=item.icon;return <Link key={item.slug} href={`/${item.slug}`} title={item.label} className={`nav-item ${section===item.slug?'active':''}`} aria-current={section===item.slug?'page':undefined}><Icon size={18} strokeWidth={1.9}/><span className="nav-item-label">{item.label}</span></Link>})}
          </div>
        </div>
      </div>
    })}
    {admin && <Link href="/inicio" title="Visão geral demonstrativa" className={`nav-item settings-direct-link ${section==='inicio'?'active':''}`} aria-current={section==='inicio'?'page':undefined}><span className="nav-settings-icon">{(() => { const Icon=sections.find(s=>s.slug==='inicio')!.icon;return <Icon size={18} strokeWidth={1.9}/> })()}</span><span className="nav-item-label">Visão geral demonstrativa</span></Link>}
    <Link href="/configuracoes" title="Configurações" className={`nav-item settings-direct-link ${section==='configuracoes'?'active':''}`} aria-current={section==='configuracoes'?'page':undefined}><span className="nav-settings-icon">{(() => { const Icon=sections.find(s=>s.slug==='configuracoes')!.icon;return <Icon size={18} strokeWidth={1.9}/> })()}</span><span className="nav-item-label">Configurações</span></Link>
   </nav>
   <div className="sidebar-bottom"><div className="demo-flag"><ShieldCheck size={17}/><span className="sidebar-detail">{drchatLive?'DrChat · dados reais':callsLive ? 'Chamadas · dados reais' : 'Ambiente visual de demonstração'}<br/><small>{dashboardLive ? 'Indicadores agregados do Supabase' : 'Sem conexão com dados reais'}</small></span></div><div className="account"><div className="avatar">AD</div><div className="sidebar-detail"><strong>{dashboardLive ? 'Usuário autenticado' : 'Usuário'}</strong><small>{dashboardLive ? 'Acesso autorizado' : 'Sessão autenticada'}</small></div><ChevronDown size={16}/></div></div>
  </aside>
  <div className="main-column"><header className="topbar"><div className="topbar-left"><button className="icon-button mobile-menu" aria-label="Abrir menu" onClick={()=>setMobileOpen(true)}><Menu size={21}/></button><span className="breadcrumb">dashboard_tools</span><span className="crumb-sep">/</span><strong>{heading}</strong></div><div className="top-actions"><span className="demo-pill">{drchatLive?'DrChat':callsLive?'Call Center':'Protótipo · Fase 1'}</span><button className="icon-button" aria-label={dark?'Ativar tema claro':'Ativar tema escuro'} onClick={()=>setDark(!dark)}>{dark?<Sun size={19}/>:<Moon size={19}/>}</button><span className="top-avatar">AD</span><LogoutButton/></div></header>
   <main ref={presentationRef} className={`main-content presentation-surface ${presenting?'presentation-active':''}`}
      onMouseMove={presenting?showExit:undefined} onTouchStart={presenting?showExit:undefined}>
    {presenting && <button type="button" className={`presentation-exit ${exitVisible?'visible':''}`}
      aria-label="Sair da apresentação" title="Sair da apresentação"
      onMouseEnter={()=>{if(hideExitTimer.current)clearTimeout(hideExitTimer.current);setExitVisible(true);}}
      onMouseLeave={showExit}
      onFocus={()=>{if(hideExitTimer.current)clearTimeout(hideExitTimer.current);setExitVisible(true);}}
      onBlur={showExit}
      onClick={()=>void exitPresentation()}>
      <Minimize2 size={17} aria-hidden="true"/> Sair da apresentação
    </button>}
    <div className="page-heading">{!(callsLive || topic || section === 'inicio') && <div><div className="eyebrow"><span className="eyebrow-dot"/> VISÃO CORPORATIVA</div><h1>{heading}</h1><p>{headingDescription}</p></div>}<div className="heading-actions" style={{ marginLeft: 'auto' }}>
      {presentationAvailable && <button type="button" className="icon-button presentation-enter" title="Modo de apresentação"
        aria-label="Iniciar modo de apresentação" onClick={()=>void enterPresentation()}>
        <Tv size={21} aria-hidden="true"/>
      </button>}
      {!dashboardLive && <button className="outline-button" onClick={()=>window.alert('Esta é uma demonstração visual. A ajuda contextual será implementada em uma fase futura.')}><CircleHelp size={16}/> Sobre a fase 1</button>}
    </div></div>
   {presentationError && <p role="alert" className="presentation-error">{presentationError}</p>}
   {topic ? <nav className={`${callCenterStyles.tabs} ${callCenterStyles.dashboardNav}`}
      aria-label={`Dashboards da categoria ${heading}`}>
      {[...topic.dashboards,...(topic.nativeTabs??[])].map(d=><Link
       key={d.codigo} href={`/meus-dashboards/${topic.slug}?dashboard=${encodeURIComponent(d.codigo)}`}
       className={callCenterStyles.tab}
       aria-current={topic.activeCode===d.codigo?'page':undefined}>{d.nome}</Link>)}
     </nav>
    :section==='chamadas' && <nav className={`${callCenterStyles.tabs} ${callCenterStyles.dashboardNav}`} aria-label="Dashboards do Call Center">
     {CALL_CENTER_NAV_ITEMS.map(item=><Link key={item.id} href={item.href}
      className={callCenterStyles.tab} aria-current={callView===item.id?'page':undefined}>{item.label}</Link>)}
    </nav>}
   
   {section==='configuracoes' ? <section className="panel settings-panel" aria-label="Preferências pessoais">
     <div className="panel-head"><div><h2>Minhas preferências</h2><p>Personalize sua experiência sem alterar o ambiente de outros usuários.</p></div></div>
     <div className="settings-body"><div><strong>Tema da interface</strong><p>Escolha o modo claro ou escuro. A preferência é mantida neste navegador.</p></div><div className="settings-theme-actions"><button type="button" className={`outline-button ${!dark?'selected-theme':''}`} aria-pressed={!dark} onClick={()=>setDark(false)}><Sun size={16}/> Claro</button><button type="button" className={`outline-button ${dark?'selected-theme':''}`} aria-pressed={dark} onClick={()=>setDark(true)}><Moon size={16}/> Escuro</button></div></div>
     {admin && <div className="settings-body"><div><strong>Configurações globais</strong><p>Área reservada aos administradores. Alterações globais estarão disponíveis após definição e validação dos parâmetros persistentes.</p></div><span className="phase-tag">Planejado</span></div>}
   </section> : nativeActive ? <DrchatOperationalMonitor key={nativeActive.dashboardId} dashboardId={nativeActive.dashboardId} canManagePermissions={admin} embeddedSection={nativeActive.section}/> : topic?.dashboards.length===0 ? <section className="panel topic-empty-panel"><h2>Nenhum dashboard associado</h2><p>Vincule dashboards a esta categoria pela Administração para habilitar o menu slider.</p></section> : <SectionContent section={section} callView={callView} query={query} setQuery={setQuery}/>}

   <footer className="footer"><span>dashboard_tools · Identidade visual v4.60</span><span>{drchatLive?'DrChat · indicadores reais agregados':callsLive ? 'Chamadas · indicadores reais agregados' : 'Fase 1 — Estrutura e interface · Sem dados reais'}</span></footer>
   </main>
  </div>
 </div>
}
