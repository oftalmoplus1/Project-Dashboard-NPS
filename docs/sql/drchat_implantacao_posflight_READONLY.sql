-- Somente leitura: executar apos instalacao, antes de habilitar flags.
-- Nao retorna layouts, nomes de equipes, usuarios ou identificadores.
WITH alvo(assinatura,esperado,definer) AS (VALUES
 ('dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)','443524646be5c0d36c9e95cc46131930',true),
 ('public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)','305f4e1f1d2bf137479082ade7ffb361',false),
 ('dashboard_private.drchat_equipes_administrativas()','3cf9b7c3fd4b1a23d1cc51f664ca0840',true),
 ('public.dashboard_drchat_equipes_administrativas()','819da69191c4249af5989868b9eb375a',false),
 ('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])','4780c79ec206422f7ffb1a8fba91cb1b',true),
 ('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])','d21be11ba5dfe85ae7c14becd7c8f929',false)
), funcs AS (
 SELECT a.*,p.oid,p.proowner,p.prosecdef,p.proconfig,p.proacl,md5(replace(p.prosrc,E'\r\n',E'\n')) hash
 FROM alvo a LEFT JOIN pg_proc p ON p.oid=to_regprocedure(a.assinatura)
)
SELECT '01_FUNCAO' AS secao,f.assinatura AS item,jsonb_build_object(
 'existe',f.oid IS NOT NULL,'hash_lf',f.hash,'hash_ok',f.hash IS NOT DISTINCT FROM f.esperado,
 'owner',pg_get_userbyid(f.proowner),'definer_ok',f.prosecdef IS NOT DISTINCT FROM f.definer,
 'search_path_ok',coalesce(f.proconfig @> ARRAY['search_path=""'],false),
 'authenticated_execute',has_function_privilege('authenticated',f.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',f.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',f.oid,'EXECUTE'),
 'public_execute',EXISTS(SELECT 1 FROM aclexplode(coalesce(f.proacl,acldefault('f',f.proowner))) x WHERE x.grantee=0 AND x.privilege_type='EXECUTE')) AS detalhe
FROM funcs f
UNION ALL
SELECT '02_LAYOUT','rascunhos',jsonb_build_object('quantidade',count(*),'max_revisao',max(revisao),
 'com_v3',count(*) FILTER(WHERE jsonb_path_exists(blocos,'$[*] ? (@.source == "drchat_conversas" || exists (@.drchatConfig))')))
FROM dashboard_catalog.editor_layout_rascunhos
UNION ALL
SELECT '03_SEGURANCA','papel leitor',jsonb_build_object(
 'owner_reader',r.rolname,'sem_login',NOT r.rolcanlogin,'sem_superuser',NOT r.rolsuper,'sem_bypassrls',NOT r.rolbypassrls,
 'sem_heranca',NOT r.rolinherit,'sem_associacoes',NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=r.oid OR member=r.oid))
FROM pg_roles r WHERE r.rolname='drchat_dashboard_reader'
UNION ALL
SELECT '04_SEGURANCA',c.oid::regclass::text,jsonb_build_object('rls',c.relrowsecurity,
 'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'authenticated_write',has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE'),
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'),
 'anon_write',has_table_privilege('anon',c.oid,'INSERT,UPDATE,DELETE'))
FROM pg_class c WHERE c.oid IN ('dashboard_catalog.editor_layout_rascunhos'::regclass,'drchat.equipes'::regclass,'drchat.conversas'::regclass,'drchat.sync_state'::regclass)
UNION ALL
SELECT '05_PUBLICACAO','primeira versao',jsonb_build_object(
 'privada_existe',to_regprocedure('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)') IS NOT NULL,
 'publica_existe',to_regprocedure('public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)') IS NOT NULL)
UNION ALL
SELECT '06_EQUIPES','inventario',jsonb_build_object('quantidade',count(*),'empresas',count(DISTINCT company_id),
 'invalidas',count(*) FILTER(WHERE id IS NULL OR btrim(id)='' OR name IS NULL OR btrim(name)=''))
FROM drchat.equipes
ORDER BY secao,item;
