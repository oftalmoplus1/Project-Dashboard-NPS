import {OPERATIONAL_UUID} from './drchat-operational-payload';
export type OperationalCatalogItem={id:string;nome:string;topicSlug:string;topicName:string;position:number};
export function parseOperationalCatalog(raw:unknown):OperationalCatalogItem[]|null{
 if(!Array.isArray(raw)||raw.length>500)return null;
 const seen=new Set<string>();const rows:OperationalCatalogItem[]=[];
 for(const r of raw){
  if(!r||typeof r!=='object'||Array.isArray(r)||Object.keys(r).sort().join(',')!=='id,nome,position,topicName,topicSlug'
   ||typeof r.id!=='string'||!OPERATIONAL_UUID.test(r.id)
   ||typeof r.nome!=='string'||!r.nome.trim()||r.nome.length>120
   ||typeof r.topicName!=='string'||!r.topicName.trim()||r.topicName.length>120
   ||typeof r.topicSlug!=='string'||r.topicSlug.length>120||!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(r.topicSlug)
   ||!Number.isSafeInteger(r.position)||r.position<0)return null;
  const key=r.topicSlug+':'+r.id;if(seen.has(key))return null;seen.add(key);
  rows.push({id:r.id,nome:r.nome,topicName:r.topicName,topicSlug:r.topicSlug,position:r.position});
 }
 return rows;
}
