-- PROPOSTA para homologacao, nao executar em producao antes dos testes.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TABLE dashboard_catalog.drchat_native_associations (
 topico_id uuid NOT NULL REFERENCES dashboard_catalog.topicos(id) ON DELETE CASCADE,
 dashboard_id uuid NOT NULL REFERENCES dashboard_catalog.dashboards(id) ON DELETE CASCADE,
 codigo text NOT NULL CHECK (codigo IN ('drchat-visao-geral','drchat-plataformas','drchat-origens')),
 criado_em timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(topico_id,dashboard_id,codigo)
);
CREATE INDEX drchat_native_associations_source_idx ON dashboard_catalog.drchat_native_associations(dashboard_id);
ALTER TABLE dashboard_catalog.drchat_native_associations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON dashboard_catalog.drchat_native_associations FROM PUBLIC,anon,authenticated,service_role;
-- Seed only when the existing DrChat category has exactly one eligible source.
DO $$
DECLARE n integer;
BEGIN
 SELECT count(*) INTO n FROM dashboard_catalog.topicos t
 JOIN dashboard_catalog.topico_dashboards td ON td.topico_id=t.id
 JOIN dashboard_catalog.dashboards d ON d.id=td.dashboard_id
 JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
 WHERE t.slug='drchat' AND d.codigo IS NULL AND d.estado='publicado'
 AND d.primeira_publicacao_em IS NOT NULL AND jsonb_array_length(v.blocos)>0
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas');
 IF n<>1 THEN RAISE EXCEPTION 'Fonte DrChat ambigua ou ausente'; END IF;
 INSERT INTO dashboard_catalog.drchat_native_associations(topico_id,dashboard_id,codigo)
 SELECT t.id,d.id,c.codigo FROM dashboard_catalog.topicos t
 JOIN dashboard_catalog.topico_dashboards td ON td.topico_id=t.id
 JOIN dashboard_catalog.dashboards d ON d.id=td.dashboard_id
 JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
 CROSS JOIN (VALUES ('drchat-visao-geral'),('drchat-plataformas'),('drchat-origens')) c(codigo)
 WHERE t.slug='drchat' AND d.codigo IS NULL AND d.estado='publicado'
 AND d.primeira_publicacao_em IS NOT NULL AND jsonb_array_length(v.blocos)>0
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas');
 IF (SELECT count(*) FROM dashboard_catalog.drchat_native_associations)<>3 THEN RAISE EXCEPTION 'Seed inconsistente'; END IF;
END $$;
-- Deliberately no client grants or RPC activation until authorization tests.
-- Rollback in test environment: DROP TABLE dashboard_catalog.drchat_native_associations;
COMMIT;
