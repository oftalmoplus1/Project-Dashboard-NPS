-- 4E.2 / posflight READ ONLY. Resultados requerem revisao humana.
SELECT d.estado, (d.codigo IS NULL) AS personalizado,
 count(*) AS quantidade,
 count(*) FILTER (WHERE d.versao_ativa_id IS NOT NULL) AS ativos_com_versao
FROM dashboard_catalog.dashboards d
GROUP BY 1,2 ORDER BY 1,2;

SELECT n.nspname,c.relname,c.relrowsecurity,c.relforcerowsecurity
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='dashboard_catalog'
AND c.relname IN ('versoes_publicadas','permissoes_dashboard_personalizado')
ORDER BY c.relname;

SELECT 'anon' AS role,has_table_privilege('anon','dashboard_catalog.versoes_publicadas','SELECT') AS versoes_select,
 has_table_privilege('anon','dashboard_catalog.permissoes_dashboard_personalizado','SELECT') AS permissoes_select
UNION ALL
SELECT 'authenticated',has_table_privilege('authenticated','dashboard_catalog.versoes_publicadas','SELECT'),
 has_table_privilege('authenticated','dashboard_catalog.permissoes_dashboard_personalizado','SELECT');

SELECT con.conrelid::regclass::text AS tabela,con.conname,pg_catalog.pg_get_constraintdef(con.oid) AS definicao
FROM pg_catalog.pg_constraint con
WHERE con.conrelid IN ('dashboard_catalog.dashboards'::regclass,
 'dashboard_catalog.versoes_publicadas'::regclass,
 'dashboard_catalog.permissoes_dashboard_personalizado'::regclass)
ORDER BY 1,2;
