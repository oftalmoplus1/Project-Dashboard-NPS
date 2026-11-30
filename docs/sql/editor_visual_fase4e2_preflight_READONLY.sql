-- FASE 4E.2 - PREFLIGHT SOMENTE LEITURA
-- Executar exclusivamente no Supabase self-hosted CORRETO.
-- Nao executa DDL, nao altera autorizacoes, nao grava dados.
-- Revisar resultados antes de preparar qualquer migracao.

-- Identidade do ambiente sem expor segredo:
SELECT current_database() AS database_name, current_schema() AS current_schema_name,
       current_setting('server_version') AS postgres_version;

-- Tabelas relevantes e protecao RLS:
SELECT n.nspname AS schema_name, c.relname AS object_name, c.relkind,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='dashboard_catalog' AND c.relkind IN ('r','p','v','m')
ORDER BY c.relname;

-- Colunas e defaults no catalogo existente:
SELECT table_name,column_name,data_type,is_nullable,column_default
FROM information_schema.columns
WHERE table_schema='dashboard_catalog'
  AND table_name IN ('dashboards','editor_layout_rascunhos','acesso_dashboards',
                     'acesso_topicos','auditoria','versoes_publicadas',
                     'permissoes_dashboard_personalizado')
ORDER BY table_name,ordinal_position;

-- Constraints, sobretudo estado/publicado_em e FKs da ACL contextual:
SELECT con.conrelid::regclass::text AS table_name,con.conname AS constraint_name,
       con.contype,pg_catalog.pg_get_constraintdef(con.oid) AS definition
FROM pg_catalog.pg_constraint con
JOIN pg_catalog.pg_namespace n ON n.oid=con.connamespace
WHERE n.nspname='dashboard_catalog'
ORDER BY 1,2;

-- Funcoes do catalogo e wrappers publicos (assinaturas, owners, ACL):
SELECT n.nspname AS schema_name,p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS signature,
       pg_catalog.pg_get_userbyid(p.proowner) AS owner,
       p.prosecdef AS security_definer,p.proconfig AS settings,
       p.proacl AS explicit_grants
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE (n.nspname='dashboard_catalog')
   OR (n.nspname='public' AND p.proname LIKE 'dashboard_%')
ORDER BY 1,2,3;

-- Indexes e triggers existentes:
SELECT schemaname,tablename,indexname,indexdef FROM pg_catalog.pg_indexes
WHERE schemaname='dashboard_catalog' ORDER BY tablename,indexname;

SELECT event_object_table,trigger_name,event_manipulation,action_statement
FROM information_schema.triggers
WHERE trigger_schema='dashboard_catalog'
ORDER BY event_object_table,trigger_name;

-- Grants diretos devem permanecer restritos:
SELECT grantee,table_name,privilege_type
FROM information_schema.role_table_grants
WHERE table_schema='dashboard_catalog'
AND grantee IN ('anon','authenticated','PUBLIC')
ORDER BY table_name,grantee,privilege_type;

-- Contagens agregadas, sem identificadores ou dados pessoais:
SELECT estado, (codigo IS NULL) AS personalizado,
       count(*) AS quantidade,
       count(*) FILTER (WHERE publicado_em IS NOT NULL) AS com_publicado_em
FROM dashboard_catalog.dashboards
GROUP BY estado,(codigo IS NULL)
ORDER BY estado,personalizado;

-- A versao instalada deve ser confrontada com o fonte versionado:
-- SELECT pg_get_functiondef('dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure);
-- Executar manualmente somente depois de confirmar a assinatura via lista acima.
