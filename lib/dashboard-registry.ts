/**
 * Registro fechado dos dashboards legados realmente implementados no aplicativo.
 * Cada codigo e persistido uma unica vez no catalogo; os topicos referenciam
 * essa definicao sem duplicar a consulta ou o grafico.
 * Inclui as quatro visualizacoes existentes do Call Center, sem adicionar
 * fontes, graficos ou permissoes. Novos graficos do editor visual sao outra fase.
 */
export const existingDashboards = [
  {codigo:'visao-geral-chamadas',nome:'Visão geral de Chamadas',callView:'overview'},
  {codigo:'chamadas-por-mes',nome:'Chamadas por mês',callView:'month'},
  {codigo:'chamadas-por-hora',nome:'Chamadas por hora',callView:'hour'},
  {codigo:'comparativo-anual-chamadas',nome:'Comparativo anual',callView:'annual'},
] as const;

export type ExistingDashboardCode=(typeof existingDashboards)[number]['codigo'];
export type DashboardItem={
 codigo:string;
 nome:string;
 estado:'rascunho'|'publicado';
 posicao:number;
};
export function isExistingDashboardCode(value:unknown):value is ExistingDashboardCode {
 return typeof value==='string' && existingDashboards.some(item=>item.codigo===value);
}
export function isRetiredDashboardCode(value:unknown):boolean {
 return value==='tma-tme-diario';
}
function isStoredDashboardItem(value:unknown):value is DashboardItem {
 if(!value||typeof value!=='object')return false;
 const item=value as Record<string,unknown>;
 return (isExistingDashboardCode(item.codigo)||isRetiredDashboardCode(item.codigo))
  && typeof item.nome==='string' && item.nome.length>=1 && item.nome.length<=120
  && (item.estado==='rascunho'||item.estado==='publicado')
  && typeof item.posicao==='number' && Number.isSafeInteger(item.posicao)&&item.posicao>=0;
}

/** Preserve validation of stored links, but never render a retired view. */
export function isDashboardItem(value:unknown):value is DashboardItem {
 return isStoredDashboardItem(value)&&isExistingDashboardCode(value.codigo);
}
export function parseActiveDashboardItems(value:unknown):DashboardItem[]|null {
 if(!Array.isArray(value)||!value.every(isStoredDashboardItem))return null;
 return value.filter(isDashboardItem);
}
