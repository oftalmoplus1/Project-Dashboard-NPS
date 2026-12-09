import { parseEditorBlocks } from './editor-layout-contract';
import { parseDrchatComponentConfig, type DrchatComponentSettings, type DrchatMetric } from './editor-drchat-settings';
import type { VisualBlock } from './editor-visual-layout';

export type DrchatDraftBlock = Omit<VisualBlock,'source'|'metric'|'kind'|'queueConfig'> & {
 source:'drchat_conversas'; kind:'kpi'|'table'|'bar'; metric:DrchatMetric; drchatConfig:DrchatComponentSettings;
};
export type EditorDraftV3Block = VisualBlock;
const keys=['id','kind','title','x','y','w','h','source','metric','chartOrientation','text','drchatConfig'];

/**
 * Draft-only parser; never used to approve publication.
 * Reuse V1/V2 validation (including whole-document geometry and duplicate IDs)
 * on a neutral projection, then restore validated DrChat configuration.
 */
export function parseEditorDraftV3(value:unknown,today:string):EditorDraftV3Block[]|null {
 if (!Array.isArray(value) || value.length>40) return null;
 const configs=new Map<number,NonNullable<ReturnType<typeof parseDrchatComponentConfig>>>();
 const projected=value.map((entry:unknown,index:number)=>{
  if (!entry || typeof entry!=='object' || Array.isArray(entry)) return entry;
  const row=entry as Record<string,unknown>;
  if (row.source!=='drchat_conversas') return row;
  if (Object.keys(row).length!==keys.length || keys.some(k=>!Object.prototype.hasOwnProperty.call(row,k))) return null;
  const config=parseDrchatComponentConfig({kind:row.kind,metric:row.metric,drchatConfig:row.drchatConfig},today);
  if (!config) return null;
  configs.set(index,config);
  const {drchatConfig:removed,...base}=row;
  void removed;
  return {...base,source:null,metric:''};
 });
 const legacy=parseEditorBlocks(projected);
 if (!legacy) return null;
 return legacy.map((block,index)=>{
  const config=configs.get(index);
  if (!config) return block;
  return {...block,source:'drchat_conversas',kind:config.kind,metric:config.metric,drchatConfig:config.drchatConfig};
 });
}

export function parseEditorDraftSnapshot(value:unknown,today:string,enabled:boolean):{revision:number;blocks:VisualBlock[]}|null {
 if (!value || typeof value!=='object' || Array.isArray(value)) return null;
 const row=value as Record<string,unknown>;
 if (!Number.isSafeInteger(row.revision) || (row.revision as number)<0) return null;
 const blocks=enabled?parseEditorDraftV3(row.blocks,today):parseEditorBlocks(row.blocks);
 return blocks===null?null:{revision:row.revision as number,blocks};
}
