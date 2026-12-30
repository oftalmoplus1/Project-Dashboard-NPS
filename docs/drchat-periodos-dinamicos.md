# DrChat — consolidação e períodos dinâmicos

Data: 30/12/2026. Base Git: 33ce54621ba618cc5cceafc4818b7c5b566071f3. O responsável aprovou visualmente as três telas integradas na categoria DrChat (PR #73), em produção. Evidência nas capturas: 24.989 iniciadas, 24.846 concluídas, 17 pendentes, 126 em andamento, 0 outras, 99,43%; plataformas 19.558 + 5.431; origens 14.203 + 10.786. Totais coerentes nas capturas. Não constitui verificação de ACL, completude de dados, acessibilidade ou hover.

## Escopo aprovado
- Consolidar interface atual, padronizar tooltip compartilhado e preservar linha branca tracejada, sem mudar layout aprovado.
- Preparar períodos dinâmicos Hoje, Ontem, Últimos 7 dias, Este mês e Personalizado, com recorte compartilhado pelas três abas, em America/Sao_Paulo.
- Remover dependência da geometria e dos blocos do editor na leitura nativa. Preservar a fonte publicada, a ACL vigente e o monitor legado enquanto houver dependências.
- Manter seis métricas quantitativas e dimensões total/plataforma/origem, todas as equipes. Equipes, durações e novas análises temporais são incrementos posteriores.
- Não modificar Call Center nem retomar Editor Visual.

## Sequência
1. Cobertura: executar `docs/sql/drchat_periodos_dinamicos_preflight_READONLY.sql` no self-hosted correto. Conferir escopo empresarial único, integridade de IDs e datas, checkpoints, continuidade entre streams, janelas, divergências de ingestão, contagens por dia, inclusive dias sem registros. Comparar com relatório externo de recorte equivalente. Zero observado não certifica ausência de conversas na origem; checkpoint por atualização não comprova sozinho cobertura por criação. Hoje é parcial até o corte de ingestão; não apresentar dia completo.
2. Verificar CI: na base indicada, job SQL aprovado; job verificar interrompido antes dos testes em npm audit (semver e minimatch, moderadas). Corrigir dependências transitivas em incremento próprio, com lockfile regenerado, sem desativar auditoria nem mudar componentes Call Center. Reexecutar CI integral. Não confundir aprovação visual com sucesso da CI.
3. Contrato novo de leitura nativa: validar sessão, papel, dashboard/associação autorizados e ACL da fonte em cada requisição; avaliar autorização contextual sem ampliá-la implicitamente. Restringir range a cobertura verificada e limite de duração aprovado. Sem filtros livres de empresa/equipe/métrica; agregar seis métricas e grupos no mesmo snapshot, retorno somente agregado. Reusar papel de leitura mínimo quando possível, nenhuma concessão direta de tabela. Definir contingência e testes SQL antes de propor ativação.
4. Interface: reusar controles de período do padrão Call Center sem editar arquivos específicos do Call Center; preservar seleção ao alternar abas, mostrar recorte e atualização, bloquear intervalos sem cobertura. Tooltip compartilhado com foco e proximidade SVG na média. Não trocar a fonte atual até validar paridade.
5. Aceite: total = soma de status e de cada dimensão, taxa calculada sem arredondamento intermediário, nulos/zeros distintos, revogação e erros limpam dados, rejeição de períodos fora da cobertura, paridade no recorte original e reconciliação externa de novos períodos, CI e regressão visual. Implantação protegida por ativação separada e rollback não destrutivo.

## Estado
Somente diagnóstico e documentação nesta etapa; nenhum SQL de escrita, código funcional, merge, deploy ou ampliação de permissões. A expansão de datas está bloqueada até conferir evidência real do banco e da origem. O intervalo original permanece ativo e inalterado.

## Resultado do preflight — 30/12/2026

CSV recebido: Supabase Snippet Untitled query 960 (1).csv, 61 linhas, consulta 13:25:22 UTC (10:25:22 BRT). 52 dias de 09/11 a 30/12, todos com registros. Empresa única. Histórico: 2.384 execuções bem-sucedidas, 26/05 03:00 UTC a 09/12 03:00 UTC; incremental: 1.638 execuções bem-sucedidas, 09/12 03:00 UTC a 30/12 13:10 UTC; fronteira coincidente, nenhuma lacuna, janela inválida, divergência, falha ou reserva ativa nos resultados. Lag incremental 15,37 min. Sem criação nula, futura ou não finita. Todos os 52 agregados diários têm registros = IDs distintos = sincronizadas, sem não sincronizadas; status, origem e plataforma reconciliam aritmeticamente por dia. Não prova unicidade entre dias nem completude externa.

| Recorte de criação (BRT) | Iniciadas | Concluídas | Pendentes | Em andamento | Outras | Contato | Empresa | WhatsApp | WebChat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 09/11–08/12 | 24989 | 24846 | 17 | 126 | 0 | 14203 | 10786 | 19558 | 5431 |
| 09/12–30/12 (hoje parcial) | 13194 | 12865 | 244 | 85 | 0 | 7591 | 5603 | 9597 | 3597 |
| 09/11–30/12 (hoje parcial) | 38183 | 37711 | 261 | 211 | 0 | 21794 | 16389 | 29155 | 9028 |

Hoje: 123 conversas observadas até a consulta, não total do dia; último checkpoint 10:10 BRT. Recorte novo de dias fechados 09/12–29/12: 13.071 conversas observadas. Reconciliar relatório original DrChat por data de criação, todas as equipes, mesma empresa, todas as situações/plataformas/origens, 09/12–29/12 inclusive, fuso São Paulo. Comparar marginais diárias e totais; status podem evoluir entre snapshots. Não exigir equivalência de status de exportações distantes.

RPCs públicas de catálogo nativo e indicador operacional existem, invoker, authenticated EXECUTE=true, anon/service_role=false; resolvedor interno existe e nenhum dos três papéis de cliente tem EXECUTE. Não prova autorização por JWT nem permissões de todas as funções/tabelas. Próximo bloqueio para ativar períodos adicionais: conciliação externa, contrato de leitura nativo e CI. Não mudar SQL de produção ou permissões com esta evidência isolada. O resultado original coincide com as capturas aprovadas.

## Conciliação externa do novo período e contrato inicial

Captura fornecida pelo responsável em 30/12/2026: relatório de atendimentos DrChat com filtro Data criação 09/12/2026 a 29/12/2026, 13.071 atendimentos encontrados. O responsável confirmou os demais parâmetros solicitados. Supabase no preflight: 13.071. Diferença absoluta e percentual zero. Total consolidado reconciliado; captura não contém totais diários ou marginais por plataforma/origem, nem prova equivalência individual. Não reproduzir dados pessoais da captura no repositório.

Iniciado contrato puro em lib/drchat-native-period.ts: presets Hoje, Ontem, Últimos 7 dias, Este mês, Personalizado; validação civil e de intervalo inclusivo, limite explícito de duração e fronteiras de cobertura confiáveis fornecidas pelo servidor, bloqueio de futuro e campos extras, dia corrente somente se permitido explicitamente como parcial. Presets indisponíveis não são silenciosamente truncados. Testes adicionados à suíte existente; ainda não executados. O contrato não é endpoint, ACL, filtro ativo nem prova de cobertura. Nenhum range novo habilitado na aplicação.

Próximo: preparar leitura agregada nativa e validação de autorização sem dependência de blocos, com SQL/contrato/testes e ativação separada; conciliar distribuição diária/plataforma/origem antes de habilitar as respectivas análises. Para completar evidência externa, preferir totais agregados sem dados pessoais (por dia, plataforma e origem) do mesmo relatório; não é necessário repetir a conferência do total. CI continua pendente da correção de dependências.
