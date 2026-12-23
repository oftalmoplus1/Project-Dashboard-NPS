import {OPERATIONAL_UUID} from './drchat-operational-payload';
export const nativeCodes=['drchat-visao-geral','drchat-plataformas','drchat-origens'] as const;
export type NativeCode=typeof nativeCodes[number];
export type NativeAssociation={id:string;codigo:NativeCode;topicSlug:string;topicName:string};
const slug=(v:unknown):v is string=>typeof v==='string'&&v.length<=120&&/^[a-z0-9]+(-[a-z0-9]+)*$/.test(v);
const uuid=(v:unknown):v is string=>typeof v==='string'&&OPERATIONAL_UUID.test(v);
const code=(v:unknown):v is NativeCode=>nativeCodes.some(c=>c===v);
function record(v:unknown):v is Record<string,unknown>{return !!v&&typeof v==='object'&&!Array.isArray(v);}
export function parseNativeMutation(v:unknown){
 if(!record(v)||Object.keys(v).sort().join(',')!=='codigo,id,topicSlug'||!uuid(v.id)||!code(v.codigo)||!slug(v.topicSlug))return null;
 return {p_dashboard:v.id,p_codigo:v.codigo,p_slug:v.topicSlug};
}
export function parseNativeAssociations(v:unknown):NativeAssociation[]|null{
 if(!Array.isArray(v)||v.length>1500)return null;
 const rows:NativeAssociation[]=[];const seen=new Set<string>();
 for(const r of v){
  if(!record(r)||Object.keys(r).sort().join(',')!=='codigo,id,topicName,topicSlug'||!uuid(r.id)||!code(r.codigo)||!slug(r.topicSlug)||typeof r.topicName!=='string'||!r.topicName.trim()||r.topicName.length>120)return null;
  const key=r.id+':'+r.codigo+':'+r.topicSlug;if(seen.has(key))return null;seen.add(key);
  rows.push({id:r.id,codigo:r.codigo,topicSlug:r.topicSlug,topicName:r.topicName});
 }
 return rows;
}
