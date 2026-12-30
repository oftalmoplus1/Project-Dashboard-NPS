import type { OperationalCatalogItem } from './drchat-operational-catalog';

export const drchatNativeSections = [
 { key: 'overview', label: 'Visão geral' },
 { key: 'platform', label: 'Conversas por plataforma' },
 { key: 'origin', label: 'Conversas por origem' },
] as const;

export type DrchatNativeSection = typeof drchatNativeSections[number]['key'];

export function parseDrchatNativeSection(value: unknown): DrchatNativeSection | null {
 return drchatNativeSections.find(section => section.key === value)?.key ?? null;
}

/** Presentation links only; never grants access or persists category associations. */
export function drchatNativeLinks(item: OperationalCatalogItem) {
 return drchatNativeSections.map(section => ({
  key: item.topicSlug + ':' + item.id + ':' + section.key,
  label: section.label,
  href: '/monitoramento/drchat/' + encodeURIComponent(item.id) + '?view=' + section.key,
 }));
}

import type {NativeAssociation,NativeCode} from './drchat-native-associations';

const nativeMetadata = {
 'drchat-visao-geral': {section:'overview',label:'Visão geral DrChat'},
 'drchat-plataformas': {section:'platform',label:'Conversas por plataforma'},
 'drchat-origens': {section:'origin',label:'Conversas por origem'},
} as const satisfies Record<NativeCode,{section:DrchatNativeSection;label:string}>;

export type NativeTopicTab = {
 codigo:string; nome:string; dashboardId:string; section:DrchatNativeSection;
};

export function nativeTabCode(item:Pick<NativeAssociation,'id'|'codigo'>):string {
 return item.codigo+':'+item.id;
}

export function nativeTopicHref(item:Pick<NativeAssociation,'id'|'codigo'|'topicSlug'>):string {
 return '/meus-dashboards/'+encodeURIComponent(item.topicSlug)+'?dashboard='+encodeURIComponent(nativeTabCode(item));
}

export function nativeTopicTabs(items:readonly NativeAssociation[]):NativeTopicTab[] {
 const order:NativeCode[]=['drchat-visao-geral','drchat-plataformas','drchat-origens'];
 return [...items].sort((a,b)=>order.indexOf(a.codigo)-order.indexOf(b.codigo)||a.id.localeCompare(b.id)).map(item=>({
  codigo:nativeTabCode(item),nome:nativeMetadata[item.codigo].label,
  dashboardId:item.id,section:nativeMetadata[item.codigo].section,
 }));
}
