-- Fase 7C.4: somente leitura; Supabase self-hosted OftalmoPlus.
-- Sem dados individuais. Exportar o resultado inteiro em CSV.
WITH alvos AS (
 SELECT c.oid,c.relname,n.nspname,c.relowner,c.relrowsecurity,c.relforcerowsecurity
 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
 WHERE (n.nspname='auth' AND c.relname='users') OR
       (n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state'))
), funcoes AS (
 SELECT p.*,n.nspname FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
 WHERE (n.nspname='auth' AND p.proname='uid' AND p.pronargs=0)
 OR p.oid=to_regprocedure('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])')
 OR p.oid=to_regprocedure('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])')
)
SELECT '01_AMBIENTE' AS secao,'executor' AS item,jsonb_build_object(
 'versao',current_setting('server_version'),'superusuario',r.rolsuper,
 'pode_criar_role',r.rolcreaterole,'papel_dedicado_existe',EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='drchat_dashboard_reader')) AS detalhe
FROM pg_catalog.pg_roles r WHERE r.rolname=current_user
UNION ALL
SELECT '02_TABELAS',a.nspname||'.'||a.relname,jsonb_build_object(
 'owner',pg_get_userbyid(a.relowner),'rls',a.relrowsecurity,'force_rls',a.relforcerowsecurity,
 'public_select',EXISTS(SELECT 1 FROM aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) x WHERE x.grantee=0 AND x.privilege_type='SELECT'),
 'public_column_grants', (SELECT count(*) FROM pg_catalog.pg_attribute at CROSS JOIN LATERAL aclexplode(at.attacl) x WHERE at.attrelid=a.oid AND x.grantee=0),
 'authenticated_select',has_table_privilege('authenticated',a.oid,'SELECT'),
 'anon_select',has_table_privilege('anon',a.oid,'SELECT'),
 'pk_colunas',coalesce((SELECT jsonb_agg(at.attname ORDER BY x.ord) FROM pg_catalog.pg_constraint k
 CROSS JOIN LATERAL unnest(k.conkey) WITH ORDINALITY x(num,ord)
 JOIN pg_catalog.pg_attribute at ON at.attrelid=k.conrelid AND at.attnum=x.num
 WHERE k.conrelid=a.oid AND k.contype='p'),'[]'::jsonb))
FROM alvos a JOIN pg_catalog.pg_class c ON c.oid=a.oid
UNION ALL
SELECT '03_POLITICAS',a.nspname||'.'||a.relname,jsonb_build_object(
 'total',count(p.oid),'restritivas_public_select',count(p.oid) FILTER(WHERE NOT p.polpermissive AND 0=ANY(p.polroles) AND p.polcmd IN ('r','*')),
 'politicas',coalesce(jsonb_agg(jsonb_build_object('nome',p.polname,'comando',p.polcmd,'permissiva',p.polpermissive,
 'papeis',(SELECT jsonb_agg(CASE WHEN x=0 THEN 'PUBLIC' ELSE pg_get_userbyid(x) END) FROM unnest(p.polroles) x))) FILTER(WHERE p.oid IS NOT NULL),'[]'::jsonb))
FROM alvos a LEFT JOIN pg_catalog.pg_policy p ON p.polrelid=a.oid GROUP BY a.nspname,a.relname
UNION ALL
SELECT '04_FUNCOES',f.nspname||'.'||f.proname,jsonb_build_object(
 'owner',pg_get_userbyid(f.proowner),'definer',f.prosecdef,'config',f.proconfig,'hash_corpo',md5(f.prosrc),
 'authenticated_execute',has_function_privilege('authenticated',f.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',f.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',f.oid,'EXECUTE'))
FROM funcoes f
UNION ALL
SELECT '05_SCHEMAS',n.nspname,jsonb_build_object(
 'public_create',EXISTS(SELECT 1 FROM aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) x WHERE x.grantee=0 AND x.privilege_type='CREATE'),
 'authenticated_usage',has_schema_privilege('authenticated',n.oid,'USAGE'),
 'anon_usage',has_schema_privilege('anon',n.oid,'USAGE'))
FROM pg_catalog.pg_namespace n WHERE n.nspname IN ('auth','drchat','dashboard_private','public')
UNION ALL
SELECT '06_PAPEL','drchat_dashboard_reader',jsonb_build_object('login',r.rolcanlogin,'superusuario',r.rolsuper,'bypassrls',r.rolbypassrls,
 'membros',(SELECT count(*) FROM pg_catalog.pg_auth_members WHERE roleid=r.oid),
 'heranca',(SELECT count(*) FROM pg_catalog.pg_auth_members WHERE member=r.oid))
FROM pg_catalog.pg_roles r WHERE r.rolname='drchat_dashboard_reader'
ORDER BY secao,item;
