import { isCivilDate, validateRange, type DateRange } from './call-chart-data';

export type HourlyHistoryRaw = {
  hora: number; total_atual: number; total_historico: number;
  dias_atuais: number; dias_historicos: number; meses_historicos: number;
};
export type HourlyHistoryRow = HourlyHistoryRaw & {
  atual: number | null; historico: number | null;
  diferenca: number | null; variacao: number | null;
};
const integer = (value: unknown): value is number =>
  typeof value === 'number' && Number.isSafeInteger(value) && value >= 0;
const days = (a: string, b: string) => (Date.parse(b) - Date.parse(a)) / 86400000 + 1;

export function historyWindow(range: DateRange, today: string): DateRange {
  validateRange(range);
  if (!isCivilDate(today) || range.end > today || range.start < '1900-07-01')
    throw new Error('Período inválido.');
  const month = new Date(range.start.slice(0,7) + '-01T00:00:00Z');
  const last = new Date(month.getTime() - 86400000);
  month.setUTCMonth(month.getUTCMonth() - 6);
  return { start: month.toISOString().slice(0,10), end: last.toISOString().slice(0,10) };
}

export function parseHourlyHistory(payload: unknown, range: DateRange, today: string) {
  const window = historyWindow(range,today);
  if (!payload || typeof payload !== 'object' || !('rows' in payload) ||
      !Array.isArray(payload.rows) || payload.rows.length !== 24)
    throw new Error('Histórico horário incompleto.');
  const seen = new Set<number>();
  const fields = ['hora','total_atual','total_historico','dias_atuais','dias_historicos','meses_historicos'] as const;
  const rows: HourlyHistoryRow[] = payload.rows.map((value: unknown) => {
    if (!value || typeof value !== 'object' || Array.isArray(value))
      throw new Error('Histórico inválido.');
    const raw = value as Record<string,unknown>;
    if (!fields.every(field => integer(raw[field]))) throw new Error('Contagens inválidas.');
    const row = Object.fromEntries(fields.map(field=>[field,raw[field]])) as HourlyHistoryRaw;
    if (row.hora > 23 || seen.has(row.hora) || row.dias_atuais > days(range.start,range.end) ||
        row.dias_historicos > days(window.start,window.end) || row.meses_historicos > 6 ||
        row.meses_historicos > row.dias_historicos ||
        (row.meses_historicos === 0) !== (row.dias_historicos === 0) ||
        (!row.dias_atuais && row.total_atual !== 0) ||
        (!row.dias_historicos && row.total_historico !== 0))
      throw new Error('Cobertura ou faixa horária inconsistente.');
    seen.add(row.hora);
    const atual = row.dias_atuais ? row.total_atual / row.dias_atuais : null;
    const historico = row.dias_historicos ? row.total_historico / row.dias_historicos : null;
    const diferenca = atual !== null && historico !== null ? atual - historico : null;
    const variacao = atual !== null && historico !== null && historico > 0 ? (atual / historico - 1) * 100 : null;
    return {...row,atual,historico,diferenca,variacao};
  }).sort((a,b)=>a.hora-b.hora);
  const first = rows[0];
  if (rows.some(row=>row.dias_atuais!==first.dias_atuais || row.dias_historicos!==first.dias_historicos ||
      row.meses_historicos!==first.meses_historicos)) throw new Error('Cobertura divergente entre faixas.');
  const totalAtual = rows.reduce((sum,row)=>sum+row.total_atual,0);
  const totalHistorico = rows.reduce((sum,row)=>sum+row.total_historico,0);
  if (!integer(totalAtual) || !integer(totalHistorico) || totalAtual<first.dias_atuais || totalHistorico<first.dias_historicos)
    throw new Error('Totais inconsistentes.');
  return {rows, window, diasAtuais:first.dias_atuais,diasHistoricos:first.dias_historicos,
    mesesHistoricos:first.meses_historicos, diaAtualParcial:range.end===today};
}
