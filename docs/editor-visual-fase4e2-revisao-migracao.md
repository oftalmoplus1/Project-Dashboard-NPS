# Fase 4E.2 — parecer de migração e testes pendentes

## Evidência analisada (30/11/2026)

CSV do Supabase self-hosted encaminhado pelo responsável:
- 5 dashboards legados publicados e 1 personalizado em rascunho;
- 26 colunas das quatro tabelas centrais, 30 constraints, 27 assinaturas de funções;
- definições completas de `editor_layout_ler` e `editor_layout_salvar` (checagem admin e rascunho, revisão CAS);
- 7 tabelas catalogadas com RLS ativa e sem privilégios diretos de leitura/escrita para `anon` e `authenticated`;
- consulta `pg_policies` retornou zero políticas: modelo atual é deny-by-default nas tabelas e acesso por funções privilegiadas.

**Limite da evidência:** inventários não demonstram execução de testes com sessões reais, recuperação de backup, nem código completo das demais RPCs legadas. Não certificam deploy/instalação.

## Entregáveis da proposta

1. `docs/sql/editor_visual_fase4e2_estrutura_PROPOSTA.sql`: migração transacional, com precondition fail-closed, novas tabelas privadas de versões e ACL, ponteiro de versão ativa por FK composta, revisões de publicação/ACL e novo estado despublicado apenas para personalizados.
2. `docs/sql/editor_visual_fase4e2_rollback_CONDICIONAL.sql`: reversão só para instalação ainda sem versões, ACL nem personalizados publicados; bloqueia perda de dados.
3. `docs/sql/editor_visual_fase4e2_posflight_READONLY.sql`: conferência posterior de estados, RLS, grants e constraints.
4. `docs/sql/editor_visual_fase4e2_preflight_READONLY.sql`: inventário antes de aplicar.

## Separação de fases

Esta proposta **não** adiciona endpoint, trigger de publicação, mutação de grants, restauração ou retenção em execução. A tabela de versões ainda não impede todas as mutações pelo próprio proprietário; as invariantes de imutabilidade, serialização, elegibilidade, numeração/limite de 50 e auditoria por operação serão implementadas e testadas no pipeline transacional 4E.3/4E.5, não devem ser consideradas ativas apenas pelo DDL.

Para o requisito de acesso individual a gestores, a tabela de ACL nova é distinta de `acesso_dashboards` legada. A elegibilidade de gestor deve ser verificada em `auth.users.raw_app_meta_data` no momento da concessão e da leitura, não só por FK.

## Gates obrigatórios

- Verificar nome/host do **self-hosted**; nunca aplicar no projeto cloud `patrimind-dev`.
- Confirmar backup restaurável e SHA de aplicação vigente, desabilitando deploy automático imprevisto.
- Confrontar inventário imediatamente anterior à alteração com o preflight original; revisar outras RPCs que dependam dos estados e qualquer trigger/índice não capturado.
- Executar migração em PostgreSQL efêmero **com esquema-base realista**, incluindo 5 legados publicados e 1 rascunho, verificando bloqueio do acesso direto e ausência de mudança nos dados; validar rollback em base vazia e bloqueio com registros.
- Somente após evidências de testes e revisão do responsável: aplicar SQL na instância correta e executar posflight.
- Até 4E.3/4E.5, preservar `Publicar` desabilitado e não gravar versões nem permissões manualmente.

## Plano de teste isolado

- Pré-requisito: postgres 15+ com schemas `auth`, `dashboard_catalog`, roles `anon`/`authenticated` e o catálogo legado restaurado de ambiente sintético.
- Assert após migração: 5 legados continuam `publicado`; personalizado continua `rascunho`; grants legados sem alterações; duas tabelas novas com RLS ativa; `authenticated` e `anon` sem SELECT direto; FK recusa versão ativa de outro dashboard; estado `despublicado` recusa dashboard legado; rascunho personalizado não aceita versão ativa.
- Assert rollback: com tabelas vazias retorna ao estado anterior; com ao menos uma versão ou grant, deve falhar sem apagar nada.
- Testes a realizar também via CI: lint, typecheck, build e suites de Editor Visual, Call Center (linha média/tooltip), catálogo e login.

**Status:** proposta no GitHub; nenhum teste PostgreSQL efêmero ou SQL de produção executado nesta sessão.
