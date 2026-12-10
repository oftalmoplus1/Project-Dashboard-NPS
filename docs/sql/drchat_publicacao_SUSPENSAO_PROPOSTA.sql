-- CONTINGENCIA PROPOSTA: suspende o DrChat operacional sem apagar dados,
-- versoes, auditoria, rascunhos ou ACL. Nao altera as RPCs legadas/diagnosticas.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
REVOKE ALL ON FUNCTION
 dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text),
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
 FROM PUBLIC,anon,authenticated,service_role;
DELETE FROM dashboard_catalog.renderizadores_publicacao_homologados WHERE source='drchat_conversas';
NOTIFY pgrst,'reload schema';
COMMIT;
SELECT 'DRCHAT_OPERACIONAL_SUSPENSO_DADOS_PRESERVADOS' AS resultado;
