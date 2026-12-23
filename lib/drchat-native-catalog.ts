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
