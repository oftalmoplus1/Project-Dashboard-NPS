# DrChat — Fase 7C.2: validação pré-instalação

Data: 09/12/2026. A RPC ainda não foi instalada no Supabase self-hosted.

## Evidências verificadas
- Preflight CSV: 13 linhas. Schemas dashboard_private, drchat e public presentes. authenticated tem USAGE no schema privado, anon não; ambos sem USAGE em drchat. RLS nas três tabelas; anon/authenticated sem SELECT, service_role com SELECT. Uma empresa, nenhum ID empresarial vazio. Uma PK em cada tabela. Padrão existente de definer privado e invoker público confirmado. O CSV informa pgrst.db_schemas NULL, insuficiente para provar exposição.
- Sondagem HTTP real no workflow auxiliar inativo UeYCWeWZ7UVgLR90, execução 51086: GET sync_state?select=stream&limit=0, credencial existente. Accept-Profile drchat: HTTP 200, array vazio. Accept-Profile dashboard_private: HTTP 406, PGRST106. Schema privado não exposto pelo PostgREST naquele momento. Sem dados pessoais lidos/gravados. Não altera workflows publicados.
- CI dedicado .github/workflows/drchat-sql-test.yml, commit df962f78e91e822e616a7110293cd97423747813. Execução https://github.com/oftalmoplus1/Project-Dashboard-NPS/actions/runs/48327569561, job 148386771944: conclusão success, log PASS - agregado, grupos, datas, amostras, filtros, autorizacao e escopo. PostgreSQL 15.8 descartável, fixtures/identidades sintéticas. Não equivale à validação do Auth e RLS de produção.
- SQL testado: docs/sql/drchat_fase7c1_indicadores_diagnostico_PROPOSTA.sql, blob 372dc860efe064be1751f4746c80b13d1abee1f2, sem alteração no conteúdo. Confirmar backup/ponto seguro e uso do self-hosted antes de instalar. Não ampliar grants, não criar novas roles, não instalar em patrimind-dev.

## Próximo procedimento
1. Conferir ambiente, backup e identidade administrativa do SQL Editor, manter dashboard_private não exposto. A função SECURITY DEFINER terá como owner o executor do CREATE; usa o padrão existente, mas deve ter ownership auditado. Não conceder privilégios a novos papéis para solucionar falhas.
2. Executar apenas o script de instalação testado, que cria duas funções em transação, sem alterar dados/tabelas. Se houver erro, não substituir por CREATE OR REPLACE ou alterar permissões sem revisar a causa.
3. Executar docs/sql/drchat_fase7c2_posflight_READONLY.sql e devolver CSV. Conferir assinatura, owner, config, grants, PK exata (id, id, stream), RLS, escopo e referência agregada. service_role pode ter privilégios herdados em configuração específica: investigar se o grant efetivo divergir do esperado.
4. Homologar chamada com JWT real de admin e negação de gestor/anon, verificar latência e conciliar totais com referência do mesmo snapshot/período. Ainda sem publicação operacional. O owner elevado deve ser revisado antes de permitir consulta pelo aplicativo; não tratar teste de CI como validação de configuração produtiva.
5. A carga histórica continua separada. A RPC devolve sempre indicadores provisórios e publicacao_permitida=false. Nenhum merge automático.
