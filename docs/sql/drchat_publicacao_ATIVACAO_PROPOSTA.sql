-- PROPOSTA DE ATIVACAO: executar SOMENTE apos instalacao fechada, posflight,
-- revisao de seguranca, backup e autorizacao explicita do responsavel.
-- NAO publica, NAO concede ACL individual. Apos COMMIT as RPCs ja ficam acessiveis
-- a authenticated (independentemente das flags Next); cada RPC valida a autorizacao.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
LOCK TABLE dashboard_catalog.renderizadores_publicacao_homologados IN SHARE ROW EXCLUSIVE MODE;
DO $guard$
DECLARE f regprocedure;r oid;
BEGIN
 IF EXISTS(SELECT 1 FROM dashboard_catalog.renderizadores_publicacao_homologados)
 OR (SELECT count(*) FROM pg_class WHERE oid IN ('dashboard_catalog.renderizadores_publicacao_homologados'::regclass,
 'dashboard_catalog.dashboards'::regclass,'dashboard_catalog.versoes_publicadas'::regclass,'dashboard_catalog.permissoes_dashboard_personalizado'::regclass,
 'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass) AND relrowsecurity)<>7
 THEN RAISE EXCEPTION 'Allowlist ou RLS divergente'; END IF;
 SELECT oid INTO r FROM pg_roles WHERE rolname='drchat_operational_reader' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolinherit AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication;
 IF r IS NULL OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=r OR member=r)
 THEN RAISE EXCEPTION 'Papel leitor divergente'; END IF;
 FOREACH f IN ARRAY ARRAY[
 'dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)'::regprocedure,
 'dashboard_private.drchat_indicador_operacional(uuid,uuid,text)'::regprocedure,
 'public.dashboard_drchat_indicador_operacional(uuid,uuid,text)'::regprocedure,
 'dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)'::regprocedure,
 'public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)'::regprocedure,
 'dashboard_catalog.drchat_acl_ler(uuid)'::regprocedure,
 'public.dashboard_drchat_acl_ler(uuid)'::regprocedure,
 'dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint)'::regprocedure,
 'public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)'::regprocedure,
 'dashboard_catalog.drchat_listar_monitoramentos()'::regprocedure,
 'public.dashboard_drchat_listar_monitoramentos()'::regprocedure
 ] LOOP
  IF has_function_privilege('anon',f,'EXECUTE') OR has_function_privilege('authenticated',f,'EXECUTE') OR has_function_privilege('service_role',f,'EXECUTE')
  OR EXISTS(SELECT 1 FROM pg_proc p,LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=f AND a.grantee=0 AND a.privilege_type='EXECUTE')
  OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=f AND p.proconfig @> ARRAY['search_path=""'])
  THEN RAISE EXCEPTION 'Funcao ou grant divergente: %',f; END IF;
 END LOOP;
END
$guard$;
-- Somente os tres renderers quantitativos DrChat. Escopo/datas e metricas continuam
-- validados no banco; a allowlist nao libera duracoes ou agrupamento por equipe.
INSERT INTO dashboard_catalog.renderizadores_publicacao_homologados(kind,source,data_mode)
VALUES('kpi','drchat_conversas','historical_interval'),('bar','drchat_conversas','historical_interval'),('table','drchat_conversas','historical_interval');
GRANT EXECUTE ON FUNCTION
 dashboard_private.drchat_indicador_operacional(uuid,uuid,text),
 public.dashboard_drchat_indicador_operacional(uuid,uuid,text),
 dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint),
 public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint),
 dashboard_catalog.drchat_acl_ler(uuid),
 public.dashboard_drchat_acl_ler(uuid),
 dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint),
 public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint),
 dashboard_catalog.drchat_listar_monitoramentos(),
 public.dashboard_drchat_listar_monitoramentos()
 TO authenticated;
-- Helper resolvedor continua privado.
NOTIFY pgrst,'reload schema';
COMMIT;
SELECT 'DRCHAT_PUBLICACAO_ATIVADA_SEM_ACL_AUTOMATICA' AS resultado;
