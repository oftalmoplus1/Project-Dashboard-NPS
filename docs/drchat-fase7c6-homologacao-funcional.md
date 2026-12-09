# DrChat — Fase 7C.6: homologação funcional em snapshot

Status: script preparado; aplicação do menor privilégio em produção ainda não confirmada. Não alterar catálogo, API, renderizadores ou workflows publicados nesta etapa.

## Execução
1. Confirmar backup e aplicar, se ainda não aplicado, o SQL 7C.4 aprovado no commit 07273ab505cac2df3e0998144e4bc0ad4e2fcf98 (não reexecutar uma instalação já bem-sucedida).
2. Executar docs/sql/drchat_fase7c5_posflight_READONLY.sql; enviar CSV. Conferir owner, ausência de login/BYPASSRLS/superuser, grants de 18 colunas, policies, RLS e hash.
3. Após conferência do posflight e CI aprovado, executar docs/sql/drchat_fase7c6_homologacao_funcional_READONLY.sql; exportar o resultado SELECT em CSV. O script usa REPEATABLE READ READ ONLY, timeout de 30s, guard de owner/roles/grants/RLS/empresa, e não instala objetos. Identidades são selecionadas e usadas apenas dentro da transação; nenhum UUID individual, token ou registro bruto é exportado. Claims são simuladas pelo executor administrativo com SET LOCAL ROLE; não equivalem a autenticação HTTP. Não criar usuário de teste em produção. Se não houver não administrador, o teste correspondente registra NAO_TESTADO_SEM_USUARIO.
4. Conciliação de 26–31/05/2026: referência independente de conversas sincronizadas, total e somas/denominadores por equipe, plataforma e origem. Período e resultados são provisórios. Testes de erro para período/dimensão inválidos, identidade inexistente, ausência de sessão, não administrador quando disponível e anon. Latência é medida no banco, não end-to-end. Se houver erro, interromper e analisar; não afrouxar grants.
5. Ainda será necessário validar a rota real com JWT de administrador, sem compartilhar tokens, e testar negativas reais conforme disponibilidade de perfis. A conclusão da homologação das fórmulas exige cobertura histórica e incremental, relatório DrChat conciliado. Manter publicacao_permitida=false.

## CI
O workflow dedicado executa primeiro os testes existentes em PostgreSQL 15.8 descartável e depois a consulta 7C.6 na fixture endurecida. Execução vinculada ao commit 785506af74b19d716a90df4f39865f2c3fee4506: https://github.com/oftalmoplus1/Project-Dashboard-NPS/actions/runs/48331755603. Validar a conclusão do CI antes de recomendar execução do script 7C.6 em produção. Nenhum SQL foi executado no banco real pelo agente.
