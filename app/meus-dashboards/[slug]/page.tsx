import { cookies } from 'next/headers';
import { notFound, redirect } from 'next/navigation';
import {nativeTopicTabs} from '@/lib/drchat-native-catalog';
import {parseNativeAssociations} from '@/lib/drchat-native-associations';
import AppShell from '@/components/app-shell';
import { SESSION_COOKIE } from '@/lib/server/auth-session';
import { getAuthorizedUser } from '@/lib/server/auth-session';
import { getSupabaseServerConfig } from '@/lib/server/supabase-config';
import { parseActiveDashboardItems, isRetiredDashboardCode, existingDashboards } from '@/lib/dashboard-registry';

export const dynamic='force-dynamic';

type Topico={nome:string;slug:string};
function isTopico(value:unknown):value is Topico {
 return !!value&&typeof value==='object'
  && typeof (value as Topico).nome==='string'
  && typeof (value as Topico).slug==='string';
}
async function catalogRpc(token:string,name:string,payload:object):Promise<unknown> {
 const {url,publishableKey}=getSupabaseServerConfig();
 const response=await fetch(`${url}/rest/v1/rpc/${name}`,{
  method:'POST',
  headers:{apikey:publishableKey,Authorization:`Bearer ${token}`,'Content-Type':'application/json'},
  body:JSON.stringify(payload),
  cache:'no-store',
  signal:AbortSignal.timeout(12000),
 });
 if(!response.ok)throw new Error('Catalogo indisponivel');
 return response.json();
}

export default async function TopicDashboardPage({
 params,searchParams,
}:{
 params:Promise<{slug:string}>;
 searchParams:Promise<{dashboard?:string|string[]}>;
}){
 const user=await getAuthorizedUser();
 if(!user)redirect('/login');
 const admin=user.role==='administrador';

 const {slug}=await params;
 if(!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)||slug.length>120)notFound();
 const token=(await cookies()).get(SESSION_COOKIE)?.value;
 if(!token)redirect('/login');

 // Consultar somente os vínculos nativos autorizados pela RPC existente.
 let native:ReturnType<typeof parseNativeAssociations>=null;
 if(process.env.DRCHAT_NATIVE_CATALOG_ENABLED==='true'&&process.env.DRCHAT_OPERATIONAL_READ_ENABLED==='true'){
  try{native=parseNativeAssociations(await catalogRpc(token,'dashboard_drchat_native_listar',{}));}
  catch{/* O catálogo legado continua disponível para administradores. */}
 }
 const nativeItems=native?.filter(item=>item.topicSlug===slug)??[];
 const nativeTabs=nativeTopicTabs(nativeItems);
 let topic:Topico|undefined;
 let rows:NonNullable<ReturnType<typeof parseActiveDashboardItems>>=[];
 if(admin){
  try{
   const [topics,dashboards]=await Promise.all([
    catalogRpc(token,'dashboard_catalogo_listar_topicos',{}),
    catalogRpc(token,'dashboard_catalogo_listar_dashboards_topico',{p_slug:slug})
   ]);
   if(Array.isArray(topics)&&topics.every(isTopico))topic=topics.find(t=>t.slug===slug);
   const parsed=parseActiveDashboardItems(dashboards);
   if(!parsed||!topic)return <div className="catalog-unavailable" role="alert">Catálogo indisponível.</div>;
   rows=parsed;
  }catch{
   return <div className="catalog-unavailable" role="alert">Catálogo indisponível. Verifique a migração e tente novamente.</div>;
  }
 }else{
  // Gestores continuam sem acesso aos dashboards legados por esta rota.
  if(!nativeItems.length)notFound();
  topic={nome:nativeItems[0].topicName,slug};
 }
 if(!topic)notFound();
 const filters=await searchParams;
 if(isRetiredDashboardCode(filters.dashboard))redirect(`/meus-dashboards/${slug}`);
 if(filters.dashboard!==undefined&&typeof filters.dashboard!=='string')notFound();
 const chosen=filters.dashboard??rows[0]?.codigo??nativeTabs[0]?.codigo;
 const nativeActive=nativeTabs.find(tab=>tab.codigo===chosen);
 if(chosen&&!nativeActive&&!rows.some(item=>item.codigo===chosen))notFound();
 const view=existingDashboards.find(item=>item.codigo===chosen);
 if(chosen&&!view&&!nativeActive)notFound();

 return <AppShell
  section="chamadas"
  role={user.role}
  callView={view?.callView ?? 'overview'}
  topic={{nome:topic.nome,slug:topic.slug,dashboards:rows,nativeTabs,activeCode:chosen??null}}
 />;
}
