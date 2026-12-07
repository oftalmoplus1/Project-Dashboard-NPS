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

## Incremento 2 — backend versionado
- SQL de instalação revisável em `docs/sql/dashboard_chamadas_hora_historico.sql` (não executado). A API nova é `GET /api/chamadas/por-hora/historico?start=YYYY-MM-DD&end=YYYY-MM-DD`; a antiga segue intacta.
- Janela histórica: seis meses de calendário anteriores ao mês da data inicial. Ex.: 01–07/12/2026 → 01/06–30/11/2026. Não sobrepor períodos; ignorar o intervalo entre o início do mês e o filtro. Média ponderada pelos dias observados, não média simples de médias mensais.
- Denominador provisório: dia com pelo menos uma chamada recebida com ID não nulo, em horário de Brasília. Dias com zero chamadas e lacunas de coleta não são identificáveis por essa fonte isolada. Meses observados não significam meses completos. Hoje é parcial e exclui timestamps futuros.
- A RPC devolve 24 faixas e contagens inteiras; a API valida limites e consistência e calcula médias, diferenças e percentuais sem arredondamento intermediário. Nulos representam ausência de observação; zero em faixa observada é válido. Percentual nulo se média histórica zero.
- Segurança: role admin atual em auth.users e verificação na API; wrapper invoker, definer privado, search_path vazio, sem service_role, sem novas permissões de tabela. Conferir schema privado não exposto e grants antes da instalação. Nenhum dado bruto é devolvido.
- Homologação: verificar tipo de init_time, unicidade de id, cobertura diária, conciliar totais com RPC antiga para dias fechados, verificar 24 linhas e contagens por mês, testar admin/gestor/anon e latência. Executar testes sintéticos via CI; não equivalem a testar SQL real.
- Próximo incremento: integrar a API ao SVG existente, exibir dias observados/meses disponíveis e aviso de parcialidade, manter interação sobre toda a faixa e a linha histórica. Não substituir erros por zeros.

## Incremento 3 — interface
- O usuário informou que executou o script SQL; instalação e cobertura ainda não foram verificadas independentemente.
- Apenas a aba Por hora passa a consumir a nova API. Reutiliza o SVG, cor institucional de recebidas e ChartTooltip; linha tracejada usa var(--text), com marcadores circulares. 24 alvos contíguos por hora cobrem também toda a linha, inclusive entre marcadores. Foco, clique e Escape permitem interação sem depender do mouse. Sem controles de série adicionais.
- A legenda e o tooltip distinguem atual, histórico, diferença, variação, dias e meses observados. O dia atual parcial é explicitado: horas futuras podem retornar zero observado; não há inferência de completude. Erros não viram zeros; somente o último snapshot do mesmo filtro pode ser mantido em falha transitória, nunca após 401/403.
- Atualizados smoke HTTP e navegador, inclusive a navegação retirada no primeiro incremento. Pendente: CI, revisão do comportamento em ambos os temas e teste de dados reais no ambiente autorizado.

## Incremento 4 — revisão de CI
- Execução do commit b0b135b: testes unitários, lint, typecheck, build, smoke HTTP e administrativo e editor visual aprovados. Smoke de navegador do Call Center falhou na asserção isVisible() sobre a linha vertical SVG (largura geométrica zero), após passar as asserções de tooltip na barra, marcador e trecho da linha.
- Corrigir teste para exigir geometria, stroke e posicionamento da faixa selecionada, sem remover a verificação. Foco por teclado limpa hover anterior para que a faixa focalizada tenha precedência.
- Nova execução obrigatória antes de merge. O job SQL de rascunhos não valida a nova RPC histórica; homologação no self-hosted continua pendente.
