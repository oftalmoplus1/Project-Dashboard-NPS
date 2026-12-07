# Call Center — histórico horário e retirada do painel diário

## Incremento 1 — retirada da interface

- Remover `tempos-diarios` da navegação, renderização e registro de dashboards ativos. A URL legada `/chamadas?painel=tempos-diarios` resolve para a visão geral; URLs contextuais antigas redirecionam ao próprio tópico.
- Validar todos os registros retornados pelo catálogo, incluindo vínculos antigos do código `tma-tme-diario`, mas omitir somente esse código das listas ativas. Novas associações via aplicação são recusadas; a API administrativa de desvinculação conserva a possibilidade de limpeza auditada do vínculo antigo.
- Não excluir tabelas, funções, registros históricos, vínculos ou permissões diretamente no banco. Os contadores de vínculos persistidos por tópico podem ainda incluir esse registro até limpeza administrativa. O componente e a API antiga de tempos ficam preservados neste incremento para rollback; não estão na navegação ativa.
- Cards de TMA/TME e outros gráficos permanecem intactos. Nenhuma dependência nova.

## Próximo incremento — comparação horária

Fonte `public.relatorio_chamadas`, chamadas recebidas, faixas de uma hora em America/Sao_Paulo. Média por dia operacional com registros válidos; histórico dos seis meses de calendário anteriores ao mês inicial do filtro, sem sobreposição, com contagem de dias e meses efetivamente observados. Ausência de registros não prova dia operacional com zero chamadas; validar cobertura na base real antes da homologação. Preservar RPC atual e propor RPC específica com permissões equivalentes ou mais restritivas, sem alteração automática do Supabase. Tooltip compartilhado e linha histórica tracejada com contraste por tema; preservar filtros e gráfico diário. Variação percentual não aplicável se histórico ausente ou zero.

## Aceite

Testes unitários de registro e rotas legadas, smoke administrativo com vínculos antigos, lint, typecheck, build e homologação no navegador. Não publicar antes de verificar CI e dados reais.
