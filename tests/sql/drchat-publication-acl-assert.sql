-- Somente CI; dependencias 8B.1/8B.2 ainda instaladas no banco efemero.
\set ON_ERROR_STOP on
-- As quatro propostas ja foram instaladas pela transacao consolidada.
DO $guard$
BEGIN
 IF current_database()<>'dashboard_drafts_ci'
 OR (SELECT count(*) FROM dashboard_catalog.renderizadores_publicacao_homologados)<>0
 OR has_function_privilege('authenticated','public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)','EXECUTE')
 OR has_function_privilege('authenticated','public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)','EXECUTE')
 OR has_function_privilege('anon','public.dashboard_drchat_acl_ler(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'Ativacao inadvertida'; END IF;
END
$guard$;
BEGIN;
GRANT EXECUTE ON FUNCTION dashboard_catalog.drchat_listar_monitoramentos(),public.dashboard_drchat_listar_monitoramentos() TO authenticated;
GRANT EXECUTE ON FUNCTION dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint),public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint),
 dashboard_catalog.drchat_acl_ler(uuid),public.dashboard_drchat_acl_ler(uuid),dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint),public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint),
 dashboard_private.drchat_indicador_operacional(uuid,uuid,text),public.dashboard_drchat_indicador_operacional(uuid,uuid,text) TO authenticated;
UPDATE drchat.sync_state SET checkpoint_at=CASE WHEN stream='conversas_historico' THEN '2026-12-09 03:00Z'::timestamptz ELSE statement_timestamp()-interval '5 minutes' END;
INSERT INTO drchat.conversas(id,company_id,status,created_at,synced_at,channel_platform,origin) VALUES
 ('pub1','tenant-test',ARRAY['COMPLETED'],'2026-11-09 03:00Z',now(),'WhatsApp','Contato'),
 ('pub2','tenant-test',ARRAY['PENDING'],'2026-12-08 20:00Z',now(),'WebChat','Empresa');
INSERT INTO dashboard_catalog.dashboards(id,nome,estado,codigo,criado_por)
VALUES ('00000000-0000-4000-8000-000000000033','Fixture publicacao DrChat','rascunho',NULL,'00000000-0000-4000-8000-000000000001');
INSERT INTO dashboard_catalog.topico_dashboards(topico_id,dashboard_id,posicao,vinculado_por)
VALUES('00000000-0000-4000-8000-000000000010','00000000-0000-4000-8000-000000000033',99,'00000000-0000-4000-8000-000000000001');
INSERT INTO dashboard_catalog.editor_layout_rascunhos(dashboard_id,revisao,blocos,atualizado_por)
VALUES('00000000-0000-4000-8000-000000000033',7,
 '[{"id":"count","kind":"kpi","title":"Iniciadas","x":0,"y":0,"w":4,"h":2,"source":"drchat_conversas","metric":"iniciadas","chartOrientation":"vertical","text":"","drchatConfig":{"version":1,"range":{"start":"2026-11-09","end":"2026-12-08"},"selection":{"mode":"all"},"dimension":"total"}}]',
 '00000000-0000-4000-8000-000000000001');
-- Publicar conjuntamente KPI, taxa, barras e tabela, usando o mesmo resolvedor.
UPDATE dashboard_catalog.editor_layout_rascunhos SET blocos=blocos||jsonb_build_array(
 (blocos->0)||'{"id":"rate","title":"Conclusao","metric":"taxa_conclusao_pct","x":4}',
 (blocos->0)||'{"id":"platform","title":"Plataforma","kind":"bar","x":0,"y":2,"w":6,"h":5,"drchatConfig":{"version":1,"range":{"start":"2026-11-09","end":"2026-12-08"},"selection":{"mode":"all"},"dimension":"plataforma","sortBy":"metric","direction":"desc","limit":"all"}}',
 (blocos->0)||'{"id":"origin","title":"Origem","kind":"table","x":6,"y":2,"w":6,"h":5,"drchatConfig":{"version":1,"range":{"start":"2026-11-09","end":"2026-12-08"},"selection":{"mode":"all"},"dimension":"origem","sortBy":"name","direction":"asc","limit":"all"}}'
) WHERE dashboard_id='00000000-0000-4000-8000-000000000033';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
DO $test$
BEGIN
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',7,0);
  RAISE EXCEPTION 'Gestor publicou';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $test$
BEGIN
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',7,0);
  RAISE EXCEPTION 'Allowlist vazia publicou';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',6,0);
  RAISE EXCEPTION 'Revisao obsoleta publicada';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
END
$test$;
RESET ROLE;
INSERT INTO dashboard_catalog.renderizadores_publicacao_homologados VALUES('kpi','drchat_conversas','historical_interval'),('bar','drchat_conversas','historical_interval'),('table','drchat_conversas','historical_interval');
-- Falha apos a versao tentativa deve reverter todos os efeitos.
UPDATE dashboard_catalog.editor_layout_rascunhos SET blocos=jsonb_set(blocos,'{0,metric}','"tme_media_seg"') WHERE dashboard_id='00000000-0000-4000-8000-000000000033';
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',7,0);
  RAISE EXCEPTION 'Duracao provisoria publicada';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
END
$test$;
RESET ROLE;
DO $test$
BEGIN
 IF EXISTS(SELECT 1 FROM dashboard_catalog.versoes_publicadas WHERE dashboard_id='00000000-0000-4000-8000-000000000033')
 OR (SELECT estado FROM dashboard_catalog.dashboards WHERE id='00000000-0000-4000-8000-000000000033')<>'rascunho'
 OR EXISTS(SELECT 1 FROM dashboard_catalog.auditoria WHERE objeto_id='00000000-0000-4000-8000-000000000033')
 THEN RAISE EXCEPTION 'Publicacao invalida deixou efeitos'; END IF;
END
$test$;
UPDATE dashboard_catalog.editor_layout_rascunhos SET blocos=jsonb_set(blocos,'{0,metric}','"iniciadas"') WHERE dashboard_id='00000000-0000-4000-8000-000000000033';
SET LOCAL ROLE authenticated;
DO $test$
DECLARE v uuid; n bigint; r bigint; j jsonb;
BEGIN
 SELECT versao_id,numero,revisao_publicacao INTO v,n,r FROM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',7,0);
 IF v IS NULL OR n<>1 OR r<>1 THEN RAISE EXCEPTION 'Publicacao incompleta'; END IF;
 PERFORM set_config('drchat_test.version',v::text,true);
 IF public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',v,'count')->'total' IS DISTINCT FROM '{"observed":2,"value":2}'::jsonb THEN RAISE EXCEPTION 'Monitor publicado divergente'; END IF;
 IF public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',v,'rate')->'total' IS DISTINCT FROM '{"observed":2,"value":50}'::jsonb THEN RAISE EXCEPTION 'Taxa operacional divergente'; END IF;
 IF public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',v,'platform')->'groups' IS DISTINCT FROM '[{"key":"webchat","observed":1,"value":1},{"key":"whatsapp","observed":1,"value":1}]'::jsonb THEN RAISE EXCEPTION 'Plataforma operacional divergente'; END IF;
 IF public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',v,'origin')->'groups' IS DISTINCT FROM '[{"key":"contato","observed":1,"value":1},{"key":"empresa","observed":1,"value":1}]'::jsonb THEN RAISE EXCEPTION 'Origem operacional divergente'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.dashboard_drchat_listar_monitoramentos()) AS item WHERE item->>'id'='00000000-0000-4000-8000-000000000033') THEN RAISE EXCEPTION 'Admin nao descobriu publicado'; END IF;
 j:=public.dashboard_drchat_acl_ler('00000000-0000-4000-8000-000000000033');
 IF j->>'revision'<>'0' OR EXISTS(SELECT 1 FROM jsonb_array_elements(j->'users') u WHERE u->'granted'='true'::jsonb) THEN RAISE EXCEPTION 'ACL automatica inesperada'; END IF;
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao('00000000-0000-4000-8000-000000000033',7,0);
  RAISE EXCEPTION 'Publicacao duplicada';
 EXCEPTION WHEN no_data_found THEN NULL; END;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
DO $test$
BEGIN
 BEGIN
  IF jsonb_array_length(public.dashboard_drchat_listar_monitoramentos())<>0 THEN RAISE EXCEPTION 'Catalogo vazou sem ACL'; END IF;
  PERFORM public.dashboard_drchat_acl_alterar('00000000-0000-4000-8000-000000000033','00000000-0000-4000-8000-000000000002',true,0);
  RAISE EXCEPTION 'Gestor concedeu acesso';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',current_setting('drchat_test.version')::uuid,'count');
  RAISE EXCEPTION 'Leitura sem ACL';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $test$
BEGIN
 IF public.dashboard_drchat_acl_alterar('00000000-0000-4000-8000-000000000033','00000000-0000-4000-8000-000000000002',true,0)<>1 THEN RAISE EXCEPTION 'Grant nao registrado'; END IF;
 IF public.dashboard_drchat_acl_alterar('00000000-0000-4000-8000-000000000033','00000000-0000-4000-8000-000000000002',true,1)<>1 THEN RAISE EXCEPTION 'Grant idempotente alterou revisao'; END IF;
 BEGIN
  PERFORM public.dashboard_drchat_acl_alterar('00000000-0000-4000-8000-000000000033','00000000-0000-4000-8000-000000000002',false,0);
  RAISE EXCEPTION 'ACL concorrente sobrescrita';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
DO $test$
BEGIN
 IF jsonb_array_length(public.dashboard_drchat_listar_monitoramentos())<>1 THEN RAISE EXCEPTION 'Gestor autorizado sem catalogo'; END IF;
 IF public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',current_setting('drchat_test.version')::uuid,'count')->'total' IS DISTINCT FROM '{"observed":2,"value":2}'::jsonb THEN RAISE EXCEPTION 'Gestor autorizado sem leitura'; END IF;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $test$
BEGIN
 IF public.dashboard_drchat_acl_alterar('00000000-0000-4000-8000-000000000033','00000000-0000-4000-8000-000000000002',false,1)<>2 THEN RAISE EXCEPTION 'Revogacao nao registrada'; END IF;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
DO $test$
BEGIN
 IF jsonb_array_length(public.dashboard_drchat_listar_monitoramentos())<>0 THEN RAISE EXCEPTION 'Revogacao ignorada no catalogo'; END IF;
 BEGIN
  PERFORM public.dashboard_drchat_indicador_operacional('00000000-0000-4000-8000-000000000033',current_setting('drchat_test.version')::uuid,'count');
  RAISE EXCEPTION 'Revogacao ignorada';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
DO $test$
BEGIN
 IF (SELECT count(*) FROM dashboard_catalog.versoes_publicadas WHERE dashboard_id='00000000-0000-4000-8000-000000000033')<>1
 OR (SELECT count(*) FROM dashboard_catalog.auditoria WHERE objeto_id='00000000-0000-4000-8000-000000000033')<>3
 OR EXISTS(SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado WHERE dashboard_id='00000000-0000-4000-8000-000000000033')
 THEN RAISE EXCEPTION 'Auditoria ou ACL divergente'; END IF;
END
$test$;
ROLLBACK;
\ir ../../docs/sql/drchat_publicacao_posflight_READONLY.sql
\ir ../../docs/sql/drchat_publicacao_ATIVACAO_PROPOSTA.sql
DO $activation$
BEGIN
 IF (SELECT count(*) FROM dashboard_catalog.renderizadores_publicacao_homologados WHERE source='drchat_conversas')<>3
 OR NOT has_function_privilege('authenticated','public.dashboard_drchat_listar_monitoramentos()','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.dashboard_drchat_indicador_operacional(uuid,uuid,text)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)','EXECUTE')
 OR has_function_privilege('authenticated','dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)','EXECUTE')
 OR has_function_privilege('anon','public.dashboard_drchat_listar_monitoramentos()','EXECUTE')
 OR has_function_privilege('service_role','public.dashboard_drchat_indicador_operacional(uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'Ativacao divergente'; END IF;
END
$activation$;
\ir ../../docs/sql/drchat_publicacao_posflight_READONLY.sql
\ir ../../docs/sql/drchat_publicacao_SUSPENSAO_PROPOSTA.sql
DO $suspension$
BEGIN
 IF EXISTS(SELECT 1 FROM dashboard_catalog.renderizadores_publicacao_homologados WHERE source='drchat_conversas')
 OR has_function_privilege('authenticated','public.dashboard_drchat_listar_monitoramentos()','EXECUTE')
 OR has_function_privilege('authenticated','public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)','EXECUTE')
 OR has_function_privilege('authenticated','public.dashboard_drchat_indicador_operacional(uuid,uuid,text)','EXECUTE')
 OR has_function_privilege('authenticated','public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)','EXECUTE')
 THEN RAISE EXCEPTION 'Suspensao divergente'; END IF;
END
$suspension$;
\ir ../../docs/sql/drchat_publicacao_posflight_READONLY.sql
DROP FUNCTION public.dashboard_drchat_listar_monitoramentos();
DROP FUNCTION dashboard_catalog.drchat_listar_monitoramentos();
DROP FUNCTION public.dashboard_drchat_acl_ler(uuid),public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint);
DROP FUNCTION dashboard_catalog.drchat_acl_ler(uuid),dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint);
DROP FUNCTION public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint);
DROP FUNCTION dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint);
DROP TABLE dashboard_catalog.renderizadores_publicacao_homologados;
SELECT 'DRCHAT_PUBLICATION_AND_ACL_PASSED' AS resultado;
