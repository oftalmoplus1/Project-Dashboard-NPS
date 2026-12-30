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
