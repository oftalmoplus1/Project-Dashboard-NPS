'use client';
import { useEffect, useMemo, useState } from 'react';
import { attendanceComparisonRanges, observedAttendanceRate, parseAggregateRows, type AggregateRow } from '@/lib/call-chart-data';
import styles from './call-center.module.css';

type Props = { start: string; end: string; today: string; rows: readonly AggregateRow[] | null; refreshKey: number };
type Result = { key: string; month: number | null; year: number | null };
const delta = (current: number, reference: number) => {
  const difference = Number((current-reference).toFixed(2));
  return (difference > 0 ? '+' : '') + difference.toLocaleString('pt-BR',{minimumFractionDigits:2,maximumFractionDigits:2}) + ' p.p.';
};
export default function AttendanceComparisons({ start,end,today,rows,refreshKey }: Props) {
  const ranges = useMemo(()=>attendanceComparisonRanges({start,end},today),[start,end,today]);
  const current = useMemo(()=>{
    if(!rows || (!ranges.month && !ranges.year))return null;
    try{return observedAttendanceRate(rows,{start,end});}catch{return null;}
  },[rows,start,end,ranges]);
  const key = start+':'+end+':'+refreshKey;
  const [result,setResult]=useState<Result|null>(null);
  useEffect(()=>{
    if(current===null)return;
    const controller=new AbortController();
    let active=true;
    const load=async(range: {start:string;end:string}|null):Promise<number|null>=>{
      if(!range)return null;
      try{
        const response=await fetch('/api/chamadas?'+new URLSearchParams(range),{cache:'no-store',signal:controller.signal});
        if(!response.ok)return null;
        return observedAttendanceRate(parseAggregateRows(await response.json(),range),range);
      }catch{return null;}
    };
    void Promise.all([load(ranges.month),load(ranges.year)]).then(([month,year])=>{
      if(active)setResult({key,month,year});
    });
    return()=>{active=false;controller.abort();};
  },[current,key,ranges]);
  if(current===null)return <p className={styles.hint}>Comparação mensal e anual indisponível.</p>;
  const matched=result?.key===key?result:null;
  const items=[{label:'vs mês anterior',range:ranges.month,value:matched?.month},{label:'vs ano anterior',range:ranges.year,value:matched?.year}];
  return <div aria-label="Comparativos históricos de atendimento" aria-live="polite">
    {items.map(item=><p key={item.label} className={styles.hint}>
      {!item.range?'Período não comparável':!matched?'Consultando':item.value==null?'Sem dados':delta(current,item.value)} {item.label}
    </p>)}
    <p className={styles.hint}>CDR: dias com registros, cobertura integral não verificada.</p>
  </div>;
}
