-- Fase 4E.2: rollback conservador, NAO EXECUTAR AUTOMATICAMENTE.
-- Somente quando NENHUM dashboard personalizado foi publicado ou recebeu ACL,
-- e nenhuma das tabelas novas guarda dados. NAO e rollback de 4E.3+.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
DO $guard$
BEGIN
 IF EXISTS (SELECT 1 FROM dashboard_catalog.versoes_publicadas)
 OR EXISTS (SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado)
 OR EXISTS (
  SELECT 1 FROM dashboard_catalog.dashboards
  WHERE codigo IS NULL AND (estado <> 'rascunho'
   OR primeira_publicacao_em IS NOT NULL OR versao_ativa_id IS NOT NULL)
 ) THEN
  RAISE EXCEPTION 'Rollback bloqueado: ha versoes, permissoes ou dashboards personalizados publicados';
 END IF;
END;
$guard$;
ALTER TABLE dashboard_catalog.dashboards
 DROP CONSTRAINT dashboards_personalizados_publicacao_check,
 DROP CONSTRAINT dashboards_versao_ativa_fk,
 DROP CONSTRAINT dashboards_estado_check,
 ADD CONSTRAINT dashboards_estado_check
   CHECK (estado IN ('rascunho','publicado')),
 DROP CONSTRAINT dashboards_publicacao_consistente,
 ADD CONSTRAINT dashboards_publicacao_consistente CHECK (
  (estado='rascunho' AND publicado_em IS NULL)
  OR (estado='publicado' AND publicado_em IS NOT NULL)
 );
DROP TABLE dashboard_catalog.permissoes_dashboard_personalizado;
DROP TABLE dashboard_catalog.versoes_publicadas;
ALTER TABLE dashboard_catalog.dashboards
 DROP COLUMN primeira_publicacao_em,
 DROP COLUMN versao_ativa_id,
 DROP COLUMN revisao_publicacao,
 DROP COLUMN revisao_permissoes;
NOTIFY pgrst, 'reload schema';
COMMIT;
