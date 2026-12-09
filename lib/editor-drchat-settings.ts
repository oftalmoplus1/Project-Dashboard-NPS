import { parseDrchatQuery, type DrchatDimension, type DrchatQuery } from './drchat-preview-contract';

export const DRCHAT_METRICS = [
 'iniciadas','concluidas','pendentes','em_andamento','outras','taxa_conclusao_pct',
 'tme_media_seg','tma_media_seg','resposta_media_seg',
] as const;
export type DrchatMetric = typeof DRCHAT_METRICS[number];
export type DrchatComponentKind = 'kpi'|'table'|'bar';
export type DrchatSelection = {mode:'all'}|{mode:'selected';ids:string[]};
type Base = {version:1;range:{start:string;end:string};selection:DrchatSelection};
type Grouped = {
 dimension:Exclude<DrchatDimension,'total'>;
 sortBy:'name'|'metric';direction:'asc'|'desc';limit:5|10|20|'all';
};
export type DrchatComponentSettings = Base & ({dimension:'total'}|Grouped);
export type DrchatComponentConfig = {
 kind:DrchatComponentKind;metric:DrchatMetric;drchatConfig:DrchatComponentSettings;
};
function object(v:unknown):v is Record<string,unknown> {
 return !!v && typeof v==='object' && !Array.isArray(v);
}
function exact(v:Record<string,unknown>,keys:readonly string[]):boolean {
 return Object.keys(v).length===keys.length && keys.every(k=>Object.prototype.hasOwnProperty.call(v,k));
}
function selection(v:unknown):DrchatSelection|null {
 if (!object(v)) return null;
 if (v.mode==='all' && exact(v,['mode'])) return {mode:'all'};
 if (v.mode!=='selected' || !exact(v,['mode','ids']) || !Array.isArray(v.ids) ||
     v.ids.length<1 || v.ids.length>100 || !v.ids.every(id=>typeof id==='string')) return null;
 // The API parser below validates the same ID bounds, characters, uniqueness and encoded query size.
 return {mode:'selected',ids:[...v.ids]};
}

/**
 * Proposed V3 DrChat block configuration. Pure validation only: this module does not
 * enable layout persistence, execute queries, or approve publication.
 * Call with the current civil date in America/Sao_Paulo (localToday).
 */
export function parseDrchatComponentConfig(value:unknown,today:string):DrchatComponentConfig|null {
 if (!object(value) || !exact(value,['kind','metric','drchatConfig']) ||
     (value.kind!=='kpi' && value.kind!=='table' && value.kind!=='bar') ||
     typeof value.metric!=='string' || !DRCHAT_METRICS.some(m=>m===value.metric) ||
     !object(value.drchatConfig)) return null;
 const cfg=value.drchatConfig;
 const keys=['version','range','selection','dimension'];
 if (!exact(cfg,value.kind==='kpi'?keys:[...keys,'sortBy','direction','limit']) ||
     cfg.version!==1 || !object(cfg.range) || !exact(cfg.range,['start','end']) ||
     typeof cfg.range.start!=='string' || typeof cfg.range.end!=='string') return null;
 const selected=selection(cfg.selection);
 if (!selected) return null;
 const dimension=cfg.dimension;
 if (value.kind==='kpi' ? dimension!=='total' :
     dimension!=='equipe' && dimension!=='plataforma' && dimension!=='origem') return null;
 const params=new URLSearchParams({start:cfg.range.start,end:cfg.range.end,dimension:dimension as string});
 if (selected.mode==='selected') for (const id of selected.ids) params.append('team',id);
 let query:DrchatQuery;
 try { query=parseDrchatQuery(params,today); } catch { return null; }
 const base:Base={version:1,range:{start:query.start,end:query.end},selection:selected};
 const metric=value.metric as DrchatMetric;
 if (value.kind==='kpi') return {kind:value.kind,metric,drchatConfig:{...base,dimension:'total'}};
 if ((cfg.sortBy!=='name' && cfg.sortBy!=='metric') ||
     (cfg.direction!=='asc' && cfg.direction!=='desc') ||
     (cfg.limit!==5 && cfg.limit!==10 && cfg.limit!==20 && cfg.limit!=='all')) return null;
 return {kind:value.kind,metric,drchatConfig:{...base,dimension:query.dimension as Grouped['dimension'],
  sortBy:cfg.sortBy,direction:cfg.direction,limit:cfg.limit}};
}

/** Build a typed request from a validated configuration, not a dynamic SQL expression. */
export function drchatComponentQuery(value:unknown,today:string):URLSearchParams|null {
 const config=parseDrchatComponentConfig(value,today);
 if (!config) return null;
 const cfg=config.drchatConfig;
 const params=new URLSearchParams({start:cfg.range.start,end:cfg.range.end,dimension:cfg.dimension});
 if (cfg.selection.mode==='selected') for (const id of cfg.selection.ids) params.append('team',id);
 return params;
}
