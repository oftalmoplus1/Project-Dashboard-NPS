-- CI efemera somente. Testa ACL, versao ativa e parametros fixos; nao publica em producao.
\set ON_ERROR_STOP on
\ir ../../docs/sql/drchat_fase8b1_resolver_componente_PROPOSTA.sql
DO $guard$
BEGIN
 IF current_database()<>'dashboard_drafts_ci' OR
 has_function_privilege('authenticated','dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)','EXECUTE')
 OR has_function_privilege('anon','dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)','EXECUTE')
 OR has_function_privilege('service_role','dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)','EXECUTE')
 THEN RAISE EXCEPTION 'Helper nao deve nascer acessivel'; END IF;
END
$guard$;
BEGIN;
-- Grant apenas no fixture; sera desfeito pelo ROLLBACK.
GRANT EXECUTE ON FUNCTION dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text) TO authenticated;
INSERT INTO dashboard_catalog.dashboards(id,nome,estado,codigo,criado_por)
VALUES ('00000000-0000-4000-8000-000000000032','Fixture DrChat','rascunho',NULL,'00000000-0000-4000-8000-000000000001');
WITH b AS (SELECT '{"id":"kpi","kind":"kpi","title":"Iniciadas","x":0,"y":0,"w":4,"h":2,"source":"drchat_conversas","metric":"iniciadas","chartOrientation":"vertical","text":"","drchatConfig":{"version":1,"range":{"start":"2026-11-09","end":"2026-12-08"},"selection":{"mode":"all"},"dimension":"total"}}'::jsonb AS v)
INSERT INTO dashboard_catalog.versoes_publicadas(id,dashboard_id,numero,blocos,revisao_origem,origem,criado_por)
SELECT '00000000-0000-4000-8000-000000000132','00000000-0000-4000-8000-000000000032',1,
 jsonb_build_array(v,v||'{"id":"duracao","metric":"tme_media_seg"}',jsonb_set(v||'{"id":"equipe"}','{drchatConfig,selection}','{"mode":"selected","ids":["a"]}'),jsonb_set(v||'{"id":"fora"}','{drchatConfig,range,start}','"2026-11-08"')),
 1,'publicacao_inicial','00000000-0000-4000-8000-000000000001' FROM b;
UPDATE dashboard_catalog.dashboards SET estado='publicado',publicado_em=now(),primeira_publicacao_em=now(),versao_ativa_id='00000000-0000-4000-8000-000000000132',revisao_publicacao=1
 WHERE id='00000000-0000-4000-8000-000000000032';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
DO $test$
BEGIN
 BEGIN
  PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','kpi');
  RAISE EXCEPTION 'Gestor sem ACL aceito';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
INSERT INTO dashboard_catalog.permissoes_dashboard_personalizado(dashboard_id,usuario_id,concedido_por)
VALUES('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000001');
SET LOCAL ROLE authenticated;
DO $test$
DECLARE j jsonb; bad text;
BEGIN
 j:=dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','kpi');
 IF j IS DISTINCT FROM '{"metric":"iniciadas","kind":"kpi","dimension":"total","start":"2026-11-09","end":"2026-12-08"}'::jsonb
 THEN RAISE EXCEPTION 'Parametro nao derivado da versao'; END IF;
 FOREACH bad IN ARRAY ARRAY['duracao','equipe','fora'] LOOP
  BEGIN
   PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132',bad);
   RAISE EXCEPTION 'Componente fora do escopo aceito';
  EXCEPTION WHEN SQLSTATE '55000' THEN NULL; END;
 END LOOP;
 BEGIN
  PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000133','kpi');
  RAISE EXCEPTION 'Versao inexistente aceita';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','outro');
  RAISE EXCEPTION 'Componente inexistente aceito';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
DELETE FROM dashboard_catalog.permissoes_dashboard_personalizado WHERE dashboard_id='00000000-0000-4000-8000-000000000032';
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
 BEGIN
  PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','kpi');
  RAISE EXCEPTION 'Revogacao ignorada';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $test$
BEGIN
 IF dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','kpi')->>'metric' IS DISTINCT FROM 'iniciadas'
 THEN RAISE EXCEPTION 'Admin sem leitura'; END IF;
END
$test$;
RESET ROLE;
UPDATE dashboard_catalog.dashboards SET estado='despublicado' WHERE id='00000000-0000-4000-8000-000000000032';
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
 BEGIN
  PERFORM dashboard_catalog.drchat_resolver_componente_operacional('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000132','kpi');
  RAISE EXCEPTION 'Despublicado acessivel';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
ROLLBACK;
DROP FUNCTION dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text);
SELECT 'DRCHAT_OPERATIONAL_SELECTOR_ACL_PASSED' AS resultado;
