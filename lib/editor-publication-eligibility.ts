import { parseEditorDraftV3 } from './editor-layout-v3-proposal';
import { localToday } from './call-chart-data';
import type { VisualKind, VisualSource } from './editor-visual-layout';

/**
 * Fase 4E.1: a pure diagnostic, NEVER an authorization or publish endpoint.
 *
 * Keep the approved renderer registry empty until an authenticated, ACL-checked
 * publication pipeline and real consumer renderer have been implemented and
 * tested end-to-end. Approval must come from trusted application code, never
 * from a request body or an editor setting.
 */
export type PublicationRenderer = Readonly<{
 kind: VisualKind;
 source: VisualSource;
 dataMode: 'static' | 'latest_snapshot' | 'historical_interval';
}>;
export const HOMOLOGATED_PUBLICATION_RENDERERS: readonly PublicationRenderer[] = Object.freeze([]);

export type PublicationIssueCode =
 | 'INVALID_LAYOUT'
 | 'EMPTY_DASHBOARD'
 | 'EMPTY_TITLE'
 | 'EMPTY_TEXT'
 | 'SOURCE_REQUIRED'
 | 'KIND_NOT_HOMOLOGATED'
 | 'METRIC_NOT_HOMOLOGATED'
 | 'DRCHAT_PREVIEW_ONLY'
 | 'HISTORICAL_SOURCE_NOT_HOMOLOGATED'
 | 'RENDERER_NOT_HOMOLOGATED';

export type PublicationIssue = Readonly<{
 code: PublicationIssueCode;
 blockId: string | null;
 blockTitle: string | null;
 message: string;
}>;
export type PublicationAssessment = Readonly<{
 eligible: boolean;
 componentCount: number;
 blockedComponents: number;
 issues: readonly PublicationIssue[];
}>;

const QUEUE_KINDS: readonly VisualKind[] = ['kpi', 'table', 'bar'];
const QUEUE_METRICS = ['', 'received', 'answered', 'abandoned'];

function approved(
 capabilities: readonly PublicationRenderer[], kind: VisualKind,
 source: VisualSource, dataMode: PublicationRenderer['dataMode'],
): boolean {
 return capabilities.some(item => item.kind === kind
  && item.source === source && item.dataMode === dataMode);
}

/**
 * Validate the entire document, not a selected widget or a filtered subset.
 * The existing V1/V2 parser guards layout, source, queue configuration and
 * arbitrary extra fields before this more restrictive publication check.
 *
 * The current `listar_filas` contract only describes the latest snapshot:
 * a validated snapshot never qualifies as historical results for a date range.
 * `relatorio_chamadas` cannot be published before its event/date semantics
 * and historical renderer are explicitly implemented and homologated.
 */
export function assessEditorPublication(
 input: unknown,
 capabilities: readonly PublicationRenderer[] = HOMOLOGATED_PUBLICATION_RENDERERS,
): PublicationAssessment {
 const blocks = parseEditorDraftV3(input,localToday(new Date()));
 if (blocks === null) return {
  eligible: false, componentCount: 0, blockedComponents: 0,
  issues: [{ code: 'INVALID_LAYOUT', blockId: null, blockTitle: null,
   message: 'Layout ou configurações inválidos. Revise os componentes antes de publicar.' }],
 };
 if (blocks.length === 0) return {
  eligible: false, componentCount: 0, blockedComponents: 0,
  issues: [{ code: 'EMPTY_DASHBOARD', blockId: null, blockTitle: null,
   message: 'Adicione pelo menos um componente antes de publicar.' }],
 };

 const issues: PublicationIssue[] = [];
 const blocked = new Set<string>();
 for (const block of blocks) {
  const add = (code: PublicationIssueCode, message: string) => {
   blocked.add(block.id);
   issues.push({ code, blockId: block.id, blockTitle: block.title.trim() || 'Sem título', message });
  };
  if (!block.title.trim()) add('EMPTY_TITLE', 'Informe o título do componente.');

  if (block.kind === 'text') {
   if (!block.text.trim()) add('EMPTY_TEXT', 'Preencha o conteúdo do texto.');
   if (!approved(capabilities, 'text', null, 'static')) {
    add('RENDERER_NOT_HOMOLOGATED',
     'A visualização de texto publicada ainda não foi homologada.');
   }
   continue;
  }

  if (block.source === null) {
   add('SOURCE_REQUIRED', 'Selecione uma fonte de dados.');
   continue;
  }

  if (block.source === 'drchat_conversas') {
   add('DRCHAT_PREVIEW_ONLY','DrChat está em prévia administrativa: cobertura, durações, autorização real e leitura operacional ainda não homologadas.');
   continue;
  }
  if (block.source === 'relatorio_chamadas') {
   add('HISTORICAL_SOURCE_NOT_HOMOLOGATED',
    'A fonte histórica e o intervalo de datas ainda não foram homologados.');
   continue;
  }

  if (!QUEUE_KINDS.includes(block.kind)) {
   add('KIND_NOT_HOMOLOGATED',
    'Este tipo de gráfico ainda não possui visualização operacional homologada.');
   continue;
  }

  if (!QUEUE_METRICS.includes(block.metric)) {
   add('METRIC_NOT_HOMOLOGATED',
    'Selecione recebidas, atendidas, abandonadas ou todas as três métricas.');
   continue;
  }

  if (!approved(capabilities, block.kind, 'listar_filas', 'latest_snapshot')) {
   add('RENDERER_NOT_HOMOLOGATED',
    'A prévia de filas utiliza apenas a última coleta; o monitoramento publicado ainda não foi homologado.');
  }
 }
 return {
  eligible: issues.length === 0,
  componentCount: blocks.length,
  blockedComponents: blocked.size,
  issues,
 };
}
