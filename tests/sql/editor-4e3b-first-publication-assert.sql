-- Fase 4E.3B. Somente Postgres sintetico na CI.
\ir ../../docs/sql/editor_visual_fase4e3b_primeira_publicacao_PROPOSTA.sql

DO $$
BEGIN
 IF (SELECT COUNT(*) FROM dashboard_catalog.renderizadores_publicacao_homologados)<>0
 OR has_table_privilege('authenticated','dashboard_catalog.renderizadores_publicacao_homologados','INSERT')
 OR has_table_privilege('anon','dashboard_catalog.renderizadores_publicacao_homologados','SELECT')
 OR has_function_privilege('anon',
  'public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)','EXECUTE') THEN
  RAISE EXCEPTION 'Allowlist/grants nao nascem fechados';
 END IF;
END $$;

-- Layout sintetico com texto completo em dashboard exclusivo, sem versao anterior.
INSERT INTO dashboard_catalog.dashboards (id,nome,estado,codigo,criado_por)
VALUES ('00000000-0000-4000-8000-000000000031',
 'Publicacao sintetica 4E.3B','rascunho',NULL,
 '00000000-0000-4000-8000-000000000001');
-- Nao valida renderer real.
INSERT INTO dashboard_catalog.editor_layout_rascunhos
 (dashboard_id,blocos,revisao,atualizado_por)
VALUES ('00000000-0000-4000-8000-000000000031',
 '[{"id":"intro","kind":"text","title":"Aviso","x":0,"y":0,"w":3,"h":2,"source":null,"metric":"","chartOrientation":"vertical","text":"Ola"}]'::jsonb,
 7,'00000000-0000-4000-8000-000000000001')
ON CONFLICT (dashboard_id) DO UPDATE SET
 blocos=EXCLUDED.blocos,revisao=EXCLUDED.revisao,atualizado_por=EXCLUDED.atualizado_por;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
DO $$
BEGIN
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao(
   '00000000-0000-4000-8000-000000000031',7,0);
  RAISE EXCEPTION 'Gestor conseguiu publicar';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END $$;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
DO $$
BEGIN
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao(
   '00000000-0000-4000-8000-000000000031',7,0);
  RAISE EXCEPTION 'Allowlist vazia permitiu publicacao';
 EXCEPTION WHEN SQLSTATE '55000' THEN NULL;
 END;
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao(
   '00000000-0000-4000-8000-000000000031',6,0);
  RAISE EXCEPTION 'Revisao obsoleta foi aceita';
 EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
 END;
END $$;
RESET ROLE;

DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM dashboard_catalog.versoes_publicadas
  WHERE dashboard_id='00000000-0000-4000-8000-000000000031')
 OR (SELECT estado FROM dashboard_catalog.dashboards
  WHERE id='00000000-0000-4000-8000-000000000031') <> 'rascunho'
 THEN RAISE EXCEPTION 'Tentativa bloqueada modificou publicacao'; END IF;
END $$;

-- Abertura apenas no fixture para exercitar transacao positiva; NUNCA em prod.
INSERT INTO dashboard_catalog.renderizadores_publicacao_homologados(kind,source,data_mode)
VALUES('text','static','static');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
DO $$
DECLARE v_id uuid;v_num bigint;v_rev bigint;
BEGIN
 SELECT p.versao_id,p.numero,p.revisao_publicacao INTO v_id,v_num,v_rev
 FROM public.dashboard_editor_publicar_primeira_versao(
  '00000000-0000-4000-8000-000000000031',7,0) p;
 IF v_id IS NULL OR v_num<>1 OR v_rev<>1 THEN
  RAISE EXCEPTION 'Primeira publicacao incompleta'; END IF;
 BEGIN
  PERFORM public.dashboard_editor_publicar_primeira_versao(
   '00000000-0000-4000-8000-000000000031',7,0);
  RAISE EXCEPTION 'Publicacao duplicada';
 EXCEPTION WHEN no_data_found THEN NULL;
 END;
END $$;
RESET ROLE;

DO $$
BEGIN
 IF (SELECT COUNT(*) FROM dashboard_catalog.versoes_publicadas
  WHERE dashboard_id='00000000-0000-4000-8000-000000000031')<>1
 OR (SELECT COUNT(*) FROM dashboard_catalog.auditoria
  WHERE acao='publicar_primeira_versao'
   AND objeto_id='00000000-0000-4000-8000-000000000031')<>1
 OR (SELECT estado FROM dashboard_catalog.dashboards
  WHERE id='00000000-0000-4000-8000-000000000031')<>'publicado'
 OR (SELECT revisao_publicacao FROM dashboard_catalog.dashboards
  WHERE id='00000000-0000-4000-8000-000000000031')<>1
 OR (SELECT COUNT(*) FROM dashboard_catalog.permissoes_dashboard_personalizado)<>0
 OR (SELECT COUNT(*) FROM dashboard_catalog.dashboards
  WHERE codigo IS NOT NULL AND estado='publicado')<>5 THEN
  RAISE EXCEPTION 'Versao, auditoria, grants ou legados divergentes';
 END IF;
END $$;

-- Fixture precisa voltar ao estado anterior para a prova de rollback 4E.2.
UPDATE dashboard_catalog.dashboards SET
 estado='rascunho',publicado_em=NULL,primeira_publicacao_em=NULL,
 versao_ativa_id=NULL,revisao_publicacao=0
WHERE id='00000000-0000-4000-8000-000000000031';
DELETE FROM dashboard_catalog.versoes_publicadas
WHERE dashboard_id='00000000-0000-4000-8000-000000000031';
DROP FUNCTION public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint);
DROP FUNCTION dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint);
DROP TABLE dashboard_catalog.renderizadores_publicacao_homologados;
\echo 'SQL_EDITOR_4E3B_PUBLICATION_CAS_RBAC_PASSED'
