-- Fase 8A: inventario de somente leitura antes de qualquer migracao de publicacao.
-- Executar no Supabase self-hosted do Dashboard; nao retorna layouts, IDs ou nomes de usuarios.
WITH tabelas(nome) AS (VALUES
 ('dashboard_catalog.dashboards'),('dashboard_catalog.editor_layout_rascunhos'),
 ('dashboard_catalog.versoes_publicadas'),('dashboard_catalog.permissoes_dashboard_personalizado'),
 ('dashboard_catalog.renderizadores_publicacao_homologados'),('dashboard_catalog.auditoria'),
 ('drchat.conversas'),('drchat.equipes'),('drchat.sync_state')
), funcoes(assinatura) AS (VALUES
 ('dashboard_catalog.ler_versao_ativa(uuid)'),('public.dashboard_editor_versao_ativa(uuid)'),
 ('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)'),
 ('public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)'),
 ('dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'),
 ('public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)'),
 ('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])'),
 ('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])'),
 ('dashboard_private.drchat_equipes_administrativas()'),('public.dashboard_drchat_equipes_administrativas()')
), inventario AS (
 SELECT '01_TABELAS' secao,t.nome item,jsonb_build_object(
 'existe',c.oid IS NOT NULL,'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
 'owner',pg_get_userbyid(c.relowner),
 'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'authenticated_write',has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE'),
 'authenticated_column_select',has_any_column_privilege('authenticated',c.oid,'SELECT'),
 'authenticated_column_write',has_any_column_privilege('authenticated',c.oid,'INSERT,UPDATE'),
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'),
 'anon_write',has_table_privilege('anon',c.oid,'INSERT,UPDATE,DELETE'),
 'anon_column_select',has_any_column_privilege('anon',c.oid,'SELECT'),
 'anon_column_write',has_any_column_privilege('anon',c.oid,'INSERT,UPDATE')) detalhe
 FROM tabelas t LEFT JOIN pg_class c ON c.oid=to_regclass(t.nome)
 UNION ALL
 SELECT '02_FUNCOES',f.assinatura,jsonb_build_object(
 'existe',p.oid IS NOT NULL,'owner',pg_get_userbyid(p.proowner),'definer',p.prosecdef,
 'config',p.proconfig,'hash_lf',md5(replace(p.prosrc,E'\r\n',E'\n')),
 'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',p.oid,'EXECUTE'),
 'public_execute',EXISTS(SELECT 1 FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE'))
 FROM funcoes f LEFT JOIN pg_proc p ON p.oid=to_regprocedure(f.assinatura)
 UNION ALL
 SELECT '03_COLUNAS',a.attname,jsonb_build_object('tipo',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull)
 FROM pg_attribute a WHERE a.attrelid=to_regclass('dashboard_catalog.dashboards') AND a.attnum>0 AND NOT a.attisdropped
 AND a.attname IN ('primeira_publicacao_em','versao_ativa_id','revisao_publicacao','revisao_permissoes')
 UNION ALL
 SELECT '04_CONSTRAINTS',c.conrelid::regclass::text||':'||c.conname,jsonb_build_object('definicao',pg_get_constraintdef(c.oid))
 FROM pg_constraint c WHERE c.conrelid IN (to_regclass('dashboard_catalog.dashboards'),to_regclass('dashboard_catalog.versoes_publicadas'),to_regclass('dashboard_catalog.permissoes_dashboard_personalizado'),to_regclass('dashboard_catalog.renderizadores_publicacao_homologados'))
 UNION ALL
 SELECT '05_DASHBOARDS',d.estado||':'||CASE WHEN d.codigo IS NULL THEN 'personalizado' ELSE 'legado' END,
 jsonb_build_object('quantidade',count(*),'versao_ativa',count(*) FILTER(WHERE nullif(to_jsonb(d)->>'versao_ativa_id','') IS NOT NULL))
 FROM dashboard_catalog.dashboards d GROUP BY d.estado,d.codigo IS NULL
 UNION ALL
 SELECT '06_RASCUNHOS','resumo',jsonb_build_object('quantidade',count(*),'max_revisao',max(revisao),
 'com_drchat',count(*) FILTER(WHERE jsonb_path_exists(blocos,'$[*] ? (@.source == "drchat_conversas")')))
 FROM dashboard_catalog.editor_layout_rascunhos
 UNION ALL
 SELECT '07_SINCRONIZACAO','estado',jsonb_build_object(
 'historico',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_historico'),
 'incremental',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'atraso_min',(SELECT round(extract(epoch FROM statement_timestamp()-checkpoint_at)/60,2) FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'reservas_ativas',(SELECT count(*) FROM drchat.sync_state WHERE lease_expires_at>statement_timestamp()),
 'empresas',(SELECT count(*) FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) x))
)
SELECT secao,item,detalhe FROM inventario ORDER BY secao,item;
