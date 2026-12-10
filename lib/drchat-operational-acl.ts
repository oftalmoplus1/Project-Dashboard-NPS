import {OPERATIONAL_UUID} from './drchat-operational-payload';
export type AclUser={id:string;email:string|null;manager:boolean;granted:boolean};
export type AclSnapshot={revision:number;users:AclUser[]};
export function parseAclSnapshot(raw:unknown):AclSnapshot|null{
 if(!raw||typeof raw!=='object'||Array.isArray(raw))return null;
 const r=raw as Record<string,unknown>;
 if(Object.keys(r).sort().join(',')!=='revision,users'||typeof r.revision!=='number'||!Number.isSafeInteger(r.revision)||r.revision<0||!Array.isArray(r.users)||r.users.length>200)return null;
 const users:AclUser[]=[];const seen=new Set<string>();
 for(const value of r.users){
  if(!value||typeof value!=='object'||Array.isArray(value)||Object.keys(value).sort().join(',')!=='email,granted,id,manager'||typeof value.id!=='string'||!OPERATIONAL_UUID.test(value.id)||seen.has(value.id)
   ||(value.email!==null&&(typeof value.email!=='string'||value.email.length>320))||typeof value.manager!=='boolean'||typeof value.granted!=='boolean'||(!value.manager&&!value.granted))return null;
  seen.add(value.id);users.push({id:value.id,email:value.email,manager:value.manager,granted:value.granted});
 }
 return {revision:r.revision,users};
}
export function parseAclMutation(raw:unknown):{userId:string;grant:boolean;revision:number}|null{
 if(!raw||typeof raw!=='object'||Array.isArray(raw))return null;
 const r=raw as Record<string,unknown>;
 if(Object.keys(r).sort().join(',')!=='grant,revision,userId'||typeof r.userId!=='string'||!OPERATIONAL_UUID.test(r.userId)||typeof r.grant!=='boolean'||typeof r.revision!=='number'||!Number.isSafeInteger(r.revision)||r.revision<0)return null;
 return {userId:r.userId,grant:r.grant,revision:r.revision};
}
