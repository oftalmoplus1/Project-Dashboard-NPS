-- Fase 7E.1B: somente leitura. Supabase self-hosted.
WITH alvos(esquema,nome,assinatura) AS (
 VALUES ('dashboard_catalog','editor_layout_salvar','uuid,bigint,jsonb'),
 ('public','dashboard_editor_layout_salvar','uuid,bigint,jsonb'),
 ('dashboard_catalog','publicar_primeira_versao','uuid,bigint,bigint'),
 ('public','dashboard_editor_publicar_primeira_versao','uuid,bigint,bigint')
), funcs AS (
 SELECT a.*,to_regprocedure(format('%I.%I(%s)',esquema,nome,assinatura))::oid oid FROM alvos a
)
SELECT '01_FUNCOES' AS secao,f.esquema||'.'||f.nome AS item,jsonb_build_object(
 'existe',f.oid IS NOT NULL,'owner',pg_get_userbyid(p.proowner),'definer',p.prosecdef,
 'config',p.proconfig,'hash_lf',md5(replace(p.prosrc,E'\r\n',E'\n')),
 'authenticated_execute',has_function_privilege('authenticated',f.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',f.oid,'EXECUTE'),
 'public_execute',EXISTS(SELECT 1 FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE x.grantee=0 AND x.privilege_type='EXECUTE')) AS detalhe
FROM funcs f LEFT JOIN pg_proc p ON p.oid=f.oid
UNION ALL
SELECT '02_LAYOUT','rascunhos',jsonb_build_object('quantidade',count(*),
 'com_v3',count(*) FILTER(WHERE jsonb_path_exists(blocos,'$[*] ? (@.source == "drchat_conversas" || exists (@.drchatConfig))')),
 'max_revisao',max(revisao)) FROM dashboard_catalog.editor_layout_rascunhos
UNION ALL
SELECT '03_TABELA','editor_layout_rascunhos',jsonb_build_object('rls',c.relrowsecurity,
 'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'authenticated_write',has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE'),
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'))
FROM pg_class c WHERE c.oid='dashboard_catalog.editor_layout_rascunhos'::regclass
UNION ALL
SELECT '04_CONTRATO','V2 esperado',jsonb_build_object('hash_lf','b28b60a50138eef14d47c992584c96d0')
ORDER BY secao,item;
