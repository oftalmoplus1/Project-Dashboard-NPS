import {isCivilDate,type DateRange} from './call-chart-data';

/** Candidate contract only. The server must derive coverage from verified evidence;
 * neither a client-supplied range nor this module authorizes operational access.
 */
export type DrchatCoverage={start:string;end:string;today:string;allowPartialToday:boolean;maxDays:number};
export type DrchatPreset='today'|'yesterday'|'last7'|'month'|'custom';
export const DRCHAT_PRESETS=[
 {id:'today',label:'Hoje'},{id:'yesterday',label:'Ontem'},
 {id:'last7',label:'Últimos 7 dias'},{id:'month',label:'Este mês'},
 {id:'custom',label:'Personalizado'},
] as const;
const dayMs=86400000;
function shiftDay(date:string,days:number):string {
 return new Date(Date.parse(date+'T00:00:00Z')+days*dayMs).toISOString().slice(0,10);
}
function record(value:unknown):value is Record<string,unknown>{
 return !!value&&typeof value==='object'&&!Array.isArray(value);
}
export function parseDrchatNativeRange(input:unknown,coverage:DrchatCoverage):DateRange|null {
 if(!record(input)||Object.keys(input).sort().join(',')!=='end,start')return null;
 const {start,end}=input;
 if(!isCivilDate(start)||!isCivilDate(end)||!isCivilDate(coverage.start)||
 !isCivilDate(coverage.end)||!isCivilDate(coverage.today)||
 coverage.start>coverage.end||coverage.end>coverage.today||
 typeof coverage.allowPartialToday!=='boolean'||
 !Number.isSafeInteger(coverage.maxDays)||coverage.maxDays<1||coverage.maxDays>366)return null;
 if(start>end||start<coverage.start||end>coverage.end||
 (end===coverage.today&&!coverage.allowPartialToday)||
 (Date.parse(end)-Date.parse(start))/dayMs+1>coverage.maxDays)return null;
 return {start,end};
}
/** Presets never silently truncate to the available range. */
export function drchatPresetRange(preset:DrchatPreset,coverage:DrchatCoverage,custom?:unknown):DateRange|null {
 const today=coverage.today;
 if(!isCivilDate(today))return null;
 switch(preset){
  case 'today':return parseDrchatNativeRange({start:today,end:today},coverage);
  case 'yesterday':{const day=shiftDay(today,-1);return parseDrchatNativeRange({start:day,end:day},coverage);}
  case 'last7':return parseDrchatNativeRange({start:shiftDay(today,-6),end:today},coverage);
  case 'month':return parseDrchatNativeRange({start:today.slice(0,7)+'-01',end:today},coverage);
  case 'custom':return parseDrchatNativeRange(custom,coverage);
  default:return null;
 }
}
