-- Somente leitura. Executar depois da instalacao fechada e apos ativacao/suspensao.
WITH f(assinatura) AS (VALUES ('dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)'),
('dashboard_private.drchat_indicador_operacional(uuid,uuid,text)'),
('public.dashboard_drchat_indicador_operacional(uuid,uuid,text)'),
('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)'),
('public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)'),
('dashboard_catalog.drchat_acl_ler(uuid)'),
('public.dashboard_drchat_acl_ler(uuid)'),
('dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint)'),
('public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)'),
('dashboard_catalog.drchat_listar_monitoramentos()'),
('public.dashboard_drchat_listar_monitoramentos()')),
r AS (
 SELECT '01_FUNCOES' secao,f.assinatura item,jsonb_build_object('existe',p.oid IS NOT NULL,'owner',pg_get_userbyid(p.proowner),
 'definer',p.prosecdef,'config',p.proconfig,'hash_lf',md5(replace(p.prosrc,E'\r\n',E'\n')),
 'authenticated',has_function_privilege('authenticated',p.oid,'EXECUTE'),'anon',has_function_privilege('anon',p.oid,'EXECUTE'),'service_role',has_function_privilege('service_role',p.oid,'EXECUTE'),
 'public',EXISTS(SELECT 1 FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE')) detalhe
 FROM f LEFT JOIN pg_proc p ON p.oid=to_regprocedure(f.assinatura)
 UNION ALL
 SELECT '02_ALLOWLIST','renderers',jsonb_build_object('total',count(*),'drchat',count(*) FILTER(WHERE source='drchat_conversas'))
 FROM dashboard_catalog.renderizadores_publicacao_homologados
 UNION ALL
 SELECT '03_ESTADO','personalizados',jsonb_build_object('rascunhos',count(*) FILTER(WHERE estado='rascunho'),'publicados',count(*) FILTER(WHERE estado='publicado'),'despublicados',count(*) FILTER(WHERE estado='despublicado'),'acl',(SELECT count(*) FROM dashboard_catalog.permissoes_dashboard_personalizado))
 FROM dashboard_catalog.dashboards WHERE codigo IS NULL
 UNION ALL
 SELECT '04_ROLE','drchat_operational_reader',jsonb_build_object('login',rolcanlogin,'superuser',rolsuper,'bypassrls',rolbypassrls,'inherit',rolinherit,
 'memberships',(SELECT count(*) FROM pg_auth_members WHERE roleid=p.oid OR member=p.oid))
 FROM pg_roles p WHERE rolname='drchat_operational_reader'
)
SELECT secao,item,detalhe FROM r ORDER BY secao,item;
