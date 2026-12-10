-- 4E.3A: teste no PostgreSQL sintetico depois da migracao 4E.2.
\ir ../../docs/sql/editor_visual_fase4e3a_active_read_PROPOSTA.sql
\ir drchat-operational-selector-assert.sql
-- Uma versao foi criada no teste da 4E.2 para o dashboard 030.
UPDATE dashboard_catalog.dashboards d
SET estado='publicado',publicado_em=now(),primeira_publicacao_em=now(),
 versao_ativa_id=(SELECT id FROM dashboard_catalog.versoes_publicadas v
 WHERE v.dashboard_id=d.id LIMIT 1)
WHERE id='00000000-0000-4000-8000-000000000030';

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM public.dashboard_editor_versao_ativa(
  '00000000-0000-4000-8000-000000000030')) THEN
  RAISE EXCEPTION 'Manager sem grant conseguiu ler';
 END IF;
END $$;
RESET ROLE;

INSERT INTO dashboard_catalog.permissoes_dashboard_personalizado
 (dashboard_id,usuario_id,concedido_por)
VALUES ('00000000-0000-4000-8000-000000000030',
 '00000000-0000-4000-8000-000000000002',
 '00000000-0000-4000-8000-000000000001');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
DO $$
BEGIN
 IF (SELECT COUNT(*) FROM public.dashboard_editor_versao_ativa(
  '00000000-0000-4000-8000-000000000030')) <> 1
 OR EXISTS (SELECT 1 FROM public.dashboard_editor_versao_ativa(
  '00000000-0000-4000-8000-000000000020')) THEN
  RAISE EXCEPTION 'Leitura autorizada ou isolamento legado incorreto';
 END IF;
END $$;
RESET ROLE;

DELETE FROM dashboard_catalog.permissoes_dashboard_personalizado
WHERE dashboard_id='00000000-0000-4000-8000-000000000030';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM public.dashboard_editor_versao_ativa(
  '00000000-0000-4000-8000-000000000030')) THEN
  RAISE EXCEPTION 'Revogacao nao bloqueou leitura imediatamente';
 END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
DO $$
BEGIN
 IF (SELECT COUNT(*) FROM public.dashboard_editor_versao_ativa(
  '00000000-0000-4000-8000-000000000030')) <> 1 THEN
  RAISE EXCEPTION 'Administrador nao conseguiu ler publicado';
 END IF;
END $$;
RESET ROLE;

UPDATE dashboard_catalog.dashboards SET estado='despublicado'
WHERE id='00000000-0000-4000-8000-000000000030';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM public.dashboard_editor_versao_ativa(
 '00000000-0000-4000-8000-000000000030')) THEN
  RAISE EXCEPTION 'Despublicacao deixou versao acessivel';
 END IF;
END $$;
RESET ROLE;

-- Teardown para validar rollback conservador 4E.2 no mesmo banco.
UPDATE dashboard_catalog.dashboards
SET estado='rascunho',publicado_em=NULL,primeira_publicacao_em=NULL,
 versao_ativa_id=NULL
WHERE id='00000000-0000-4000-8000-000000000030';
DROP FUNCTION public.dashboard_editor_versao_ativa(uuid);
DROP FUNCTION dashboard_catalog.ler_versao_ativa(uuid);
\echo 'SQL_EDITOR_4E3A_READ_ACL_PASSED'
