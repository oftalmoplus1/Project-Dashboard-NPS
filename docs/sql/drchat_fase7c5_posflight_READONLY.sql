-- Fase 7C.5: posflight somente leitura; executar apos aplicar 7C.4.
-- Nao retorna dados de usuarios, pacientes ou credenciais.
WITH alvo AS (
 SELECT 'auth.users'::regclass AS t, ARRAY['id','raw_app_meta_data']::text[] AS colunas
 UNION ALL SELECT 'drchat.conversas'::regclass,ARRAY['id','company_id','status','created_at','synced_at','department_id','channel_platform','origin','time_wait','time_service','first_response_at']
 UNION ALL SELECT 'drchat.equipes'::regclass,ARRAY['id','company_id','name']
 UNION ALL SELECT 'drchat.sync_state'::regclass,ARRAY['stream','checkpoint_at']
), leitor AS (SELECT * FROM pg_roles WHERE rolname='drchat_dashboard_reader'),
funcoes AS (
 SELECT p.*,n.nspname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE p.oid IN (to_regprocedure('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])'),
 to_regprocedure('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])'))
)
SELECT '01_PAPEL' AS secao,'drchat_dashboard_reader' AS item,jsonb_build_object(
 'existe',r.oid IS NOT NULL,'login',r.rolcanlogin,'superusuario',r.rolsuper,
 'bypassrls',r.rolbypassrls,'herda',r.rolinherit,'cria_role',r.rolcreaterole,'cria_db',r.rolcreatedb,
 'replicacao',r.rolreplication,'membros',(SELECT count(*) FROM pg_auth_members WHERE roleid=r.oid),
 'associacoes',(SELECT count(*) FROM pg_auth_members WHERE member=r.oid)) AS detalhe
FROM (SELECT 1) x LEFT JOIN leitor r ON true
UNION ALL
SELECT '02_FUNCOES',f.nspname||'.'||f.proname,jsonb_build_object(
 'owner',pg_get_userbyid(f.proowner),'definer',f.prosecdef,'config',f.proconfig,
 'hash_corpo',md5(f.prosrc),'authenticated_execute',has_function_privilege('authenticated',f.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',f.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',f.oid,'EXECUTE'),
 'public_execute',EXISTS(SELECT 1 FROM aclexplode(coalesce(f.proacl,acldefault('f',f.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE'))
FROM funcoes f
UNION ALL
SELECT '03_TABELAS',a.t::text,jsonb_build_object(
 'rls',c.relrowsecurity,'anon_select',has_table_privilege('anon',a.t,'SELECT'),
 'authenticated_select',has_table_privilege('authenticated',a.t,'SELECT'),
 'service_role_select',has_table_privilege('service_role',a.t,'SELECT'),
 'leitor_select_tabela',has_table_privilege(r.oid,a.t,'SELECT'),
 'leitor_escrita_tabela',has_table_privilege(r.oid,a.t,'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
 'leitor_escrita_coluna',has_any_column_privilege(r.oid,a.t,'INSERT,UPDATE,REFERENCES'),
 'colunas_previstas',to_jsonb(a.colunas),
 'colunas_acessiveis',coalesce((SELECT jsonb_agg(at.attname ORDER BY at.attname)
 FROM pg_attribute at WHERE at.attrelid=a.t AND at.attnum>0 AND NOT at.attisdropped
 AND has_column_privilege(r.oid,a.t,at.attnum,'SELECT')),'[]'::jsonb))
FROM alvo a JOIN pg_class c ON c.oid=a.t LEFT JOIN leitor r ON true
UNION ALL
SELECT '04_POLITICAS',a.t::text,jsonb_build_object(
 'total',(SELECT count(*) FROM pg_policy p WHERE p.polrelid=a.t),
 'papel_leitor',(SELECT count(*) FROM pg_policy p WHERE p.polrelid=a.t AND r.oid=ANY(p.polroles)),
 'restritiva_leitor',(SELECT count(*) FROM pg_policy p WHERE p.polrelid=a.t AND r.oid=ANY(p.polroles) AND NOT p.polpermissive),
 'policies_leitor',coalesce((SELECT jsonb_agg(jsonb_build_object('nome',p.polname,'comando',p.polcmd,'permissiva',p.polpermissive,'usando',pg_get_expr(p.polqual,p.polrelid)) ORDER BY p.polname) FROM pg_policy p WHERE p.polrelid=a.t AND r.oid=ANY(p.polroles)),'[]'::jsonb))
FROM alvo a LEFT JOIN leitor r ON true
UNION ALL
SELECT '05_SCHEMAS',n.nspname,jsonb_build_object(
 'leitor_usage',has_schema_privilege(r.oid,n.oid,'USAGE'),'leitor_create',has_schema_privilege(r.oid,n.oid,'CREATE'),
 'authenticated_usage',has_schema_privilege('authenticated',n.oid,'USAGE'),'anon_usage',has_schema_privilege('anon',n.oid,'USAGE'))
FROM pg_namespace n LEFT JOIN leitor r ON true WHERE n.nspname IN ('auth','drchat','dashboard_private','public')
ORDER BY secao,item;
