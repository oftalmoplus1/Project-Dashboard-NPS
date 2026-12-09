import { isCivilDate, validateRange } from './call-chart-data';

export type DrchatDimension = 'total' | 'equipe' | 'plataforma' | 'origem';
export type DrchatQuery = { start: string; end: string; dimension: DrchatDimension; teams: string[] | null };

const dimensions = ['total', 'equipe', 'plataforma', 'origem'] as const;
const counts = ['iniciadas','concluidas','pendentes','em_andamento','outras','tme_n','tma_n','resposta_n'] as const;
const sums = ['tme_soma_seg','tma_soma_seg','resposta_soma_seg'] as const;
const means = ['tme_media_seg','tma_media_seg','resposta_media_seg'] as const;
type Count = typeof counts[number];
type NullableMetric = typeof sums[number] | typeof means[number] | 'taxa_conclusao_pct';
type Metrics = Record<Count,number> & Record<NullableMetric,number|null>;
const metricKeys = [...counts,...sums,...means,'taxa_conclusao_pct'];
const payloadKeys = ['versao','finalidade','publicacao_permitida','cobertura_homologada','duracoes_homologadas','aviso','inicio','fim','fuso','referencia_temporal','situacao','consultado_em','checkpoint_historico','checkpoint_incremental','dimensao','total','grupos'];
const safeLabel = (v: unknown,max: number): v is string => typeof v==='string' && v.trim().length>0 && v.length<=max && ![...v].some(c=>c.charCodeAt(0)<32 || c.charCodeAt(0)===127);
function invalid(): never { throw new Error('Contrato DrChat inválido.'); }
function record(v: unknown,keys: readonly string[]): Record<string,unknown> {
 if (v===null || typeof v!=='object' || Array.isArray(v)) return invalid();
 const r=v as Record<string,unknown>;
 if (Object.keys(r).length!==keys.length || keys.some(k=>!Object.prototype.hasOwnProperty.call(r,k))) return invalid();
 return r;
}
function nonnegative(v: unknown): v is number { return typeof v==='number' && Number.isFinite(v) && v>=0 && v<=Number.MAX_SAFE_INTEGER; }
function close(a: number,b: number) { return Math.abs(a-b)<=Math.max(1e-6,Math.max(Math.abs(a),Math.abs(b))*1e-10); }
function metrics(v: unknown): Metrics {
 const r=record(v,metricKeys);
 for (const k of counts) if (!nonnegative(r[k]) || !Number.isSafeInteger(r[k])) return invalid();
 const m=r as Metrics;
 if (m.iniciadas!==m.concluidas+m.pendentes+m.em_andamento+m.outras) return invalid();
 if (m.tme_n>m.iniciadas || m.tma_n>m.concluidas || m.resposta_n>m.iniciadas) return invalid();
 if (m.iniciadas===0 ? m.taxa_conclusao_pct!==null : !nonnegative(m.taxa_conclusao_pct) || m.taxa_conclusao_pct>100 || !close(m.taxa_conclusao_pct,100*m.concluidas/m.iniciadas)) return invalid();
 const ns=[m.tme_n,m.tma_n,m.resposta_n];
 for (let i=0;i<3;i++) {
  const n=ns[i],sum=m[sums[i]],mean=m[means[i]];
  if (n===0 ? sum!==null || mean!==null : !nonnegative(sum) || !nonnegative(mean) || !close(mean,sum/n)) return invalid();
 }
 return m;
}
function timestamp(v: unknown,nullable: boolean): string|null {
 if (v===null && nullable) return null;
 if (typeof v!=='string' || v.length>40 || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/.test(v) || !isCivilDate(v.slice(0,10)) || !Number.isFinite(Date.parse(v))) return invalid();
 return v;
}
export function parseDrchatQuery(params: URLSearchParams,today: string): DrchatQuery {
 if (params.toString().length>16000 || [...params.keys()].some(k=>!['start','end','dimension','team'].includes(k))) return invalid();
 for (const k of ['start','end','dimension']) if (params.getAll(k).length!==1) return invalid();
 const start=params.get('start')??'',end=params.get('end')??'';
 const dimension=params.get('dimension') as DrchatDimension;
 validateRange({start,end});
 if (!isCivilDate(today) || start<'2026-05-26' || end>=today || !dimensions.includes(dimension)) return invalid();
 const teams=params.getAll('team');
 if (teams.length>100 || teams.some(t=>!safeLabel(t,128) || t.trim()!==t) || new Set(teams).size!==teams.length) return invalid();
 return {start,end,dimension,teams:teams.length?teams:null};
}
function groupKey(key: string,q: DrchatQuery): boolean {
 if (q.dimension==='equipe') {
  if (key==='sem_equipe' || key==='equipe_nao_identificada') return q.teams===null;
  return key.startsWith('equipe:') && safeLabel(key.slice(7),128) && (q.teams===null || q.teams.includes(key.slice(7)));
 }
 if (q.dimension==='plataforma') return ['whatsapp','webchat','sem_plataforma','outra_plataforma'].includes(key);
 if (q.dimension==='origem') return ['contato','empresa','sem_origem','outra_origem'].includes(key);
 return false;
}
export function parseDrchatPayload(raw: unknown,q: DrchatQuery) {
 const r=record(raw,payloadKeys);
 if (r.versao!==1 || r.finalidade!=='diagnostico_administrativo' || r.publicacao_permitida!==false ||
     r.cobertura_homologada!==false || r.duracoes_homologadas!==false || r.inicio!==q.start ||
     r.fim!==q.end || r.dimensao!==q.dimension || r.fuso!=='America/Sao_Paulo' ||
     r.referencia_temporal!=='created_at' || r.situacao!=='estado_atual' ||
     r.aviso!=='Contagens observadas; ausencia de registros nao comprova zero operacional.') return invalid();
 const consultado=timestamp(r.consultado_em,false);
 const historico=timestamp(r.checkpoint_historico,true),incremental=timestamp(r.checkpoint_incremental,true);
 const total=metrics(r.total);
 if (!Array.isArray(r.grupos) || r.grupos.length>1000 || (q.dimension==='total' && r.grupos.length!==0)) return invalid();
 const seen=new Set<string>();
 const grupos=r.grupos.map(value=>{
  const g=record(value,['chave','nome','metricas']);
  if (!safeLabel(g.chave,135) || !groupKey(g.chave,q) || seen.has(g.chave) || !safeLabel(g.nome,256)) return invalid();
  seen.add(g.chave);
  const m=metrics(g.metricas);
  if (m.iniciadas===0) return invalid();
  return {chave:g.chave,nome:g.nome,metricas:m};
 });
 if (q.dimension!=='total') {
  for (const k of [...counts,...sums]) {
   const observed=grupos.map(g=>g.metricas[k]).filter((v):v is number=>v!==null);
   const sum=observed.reduce((a,b)=>a+b,0);
   const expected=total[k];
   if (expected===null) { if (observed.length!==0) return invalid(); }
   else if (!nonnegative(sum) || (k.endsWith('_soma_seg') ? !observed.length || !close(sum,expected) : sum!==expected)) return invalid();
  }
 }
 return {versao:1,finalidade:'diagnostico_administrativo',publicacao_permitida:false,cobertura_homologada:false,
  duracoes_homologadas:false,aviso:r.aviso,inicio:q.start,fim:q.end,fuso:'America/Sao_Paulo',
  referencia_temporal:'created_at',situacao:'estado_atual',consultado_em:consultado,
  checkpoint_historico:historico,checkpoint_incremental:incremental,dimensao:q.dimension,total,grupos};
}
