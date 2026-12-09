-- 7C.1: preflight SOMENTE LEITURA. Executar no self-hosted correto, nao no patrimind-dev.
-- Exportar CSV; nenhuma linha de auth.users ou identificador individual e devolvido.
SELECT '01_SCHEMA' AS secao,n.nspname AS item,jsonb_build_object(
 'existe',true,'authenticated_usage',has_schema_privilege('authenticated',n.oid,'USAGE'),
 'anon_usage',has_schema_privilege('anon',n.oid,'USAGE')) AS detalhe
FROM pg_catalog.pg_namespace n WHERE n.nspname IN ('dashboard_private','drchat','public')
UNION ALL
SELECT '02_TABELA',n.nspname||'.'||c.relname,jsonb_build_object(
 'rls',c.relrowsecurity,'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'),
 'service_role_select',has_table_privilege('service_role',c.oid,'SELECT'))
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state')
UNION ALL
SELECT '03_FUNCAO',n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')',
 jsonb_build_object('definer',p.prosecdef,'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),'config',p.proconfig)
FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname IN ('public','dashboard_private') AND p.proname IN
 ('dashboard_drchat_indicadores_diagnostico','drchat_indicadores_diagnostico','dashboard_chamadas_hora_historico','chamadas_hora_historico')
UNION ALL
SELECT '04_ESCOPO','empresa',jsonb_build_object('empresas_distintas',count(*),
 'empresa_vazia',count(*) FILTER (WHERE company_id IS NULL OR btrim(company_id)=''))
FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) x
UNION ALL
SELECT '05_CHAVE',c.relname,jsonb_build_object('pk',count(*) FILTER (WHERE k.contype='p'))
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
LEFT JOIN pg_catalog.pg_constraint k ON k.conrelid=c.oid
WHERE n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state') GROUP BY c.relname
UNION ALL
SELECT '06_CONFIG','data_api',jsonb_build_object(
 'pgrst_db_schemas_visivel',current_setting('pgrst.db_schemas',true),
 'observacao','NULL nao comprova schema privado; verificar configuracao efetiva do PostgREST fora do SQL')
ORDER BY secao,item;
