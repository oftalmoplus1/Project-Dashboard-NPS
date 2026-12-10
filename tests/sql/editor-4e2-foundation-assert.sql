-- Exclusivo ao PostgreSQL efemero da CI. Dados sinteticos.
\set ON_ERROR_STOP on
INSERT INTO dashboard_catalog.dashboards(id,nome,codigo,estado,publicado_em,criado_por)
SELECT ('00000000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
       'Legado sintético ' || n,'legado-teste-' || n,'publicado',now(),
       '00000000-0000-4000-8000-000000000001'::uuid
FROM generate_series(40,43) AS n;
DO $$
BEGIN
 IF (SELECT count(*) FROM dashboard_catalog.dashboards WHERE codigo IS NOT NULL AND estado='publicado')<>5
 THEN RAISE EXCEPTION 'Fixture deveria conter cinco legados'; END IF;
END $$;

\ir ../../docs/sql/editor_visual_fase4e2_estrutura_PROPOSTA.sql
\ir ../../docs/sql/drchat_fase8a_publicacao_preflight_READONLY.sql

DO $$
DECLARE v_versao uuid;
BEGIN
 IF (SELECT count(*) FROM dashboard_catalog.dashboards WHERE codigo IS NOT NULL AND estado='publicado') <>5
 OR (SELECT count(*) FROM dashboard_catalog.dashboards WHERE codigo IS NULL AND estado='rascunho')<1
 OR (SELECT count(*) FROM dashboard_catalog.dashboards WHERE codigo IS NOT NULL AND primeira_publicacao_em IS NOT NULL)<>5
 OR EXISTS(SELECT 1 FROM dashboard_catalog.dashboards WHERE versao_ativa_id IS NOT NULL)
 THEN RAISE EXCEPTION 'Migração alterou catalogo legado ou publicou versoes'; END IF;

 IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='dashboard_catalog.versoes_publicadas'::regclass)
 OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='dashboard_catalog.permissoes_dashboard_personalizado'::regclass)
 OR has_table_privilege('authenticated','dashboard_catalog.versoes_publicadas','SELECT')
 OR has_table_privilege('authenticated','dashboard_catalog.permissoes_dashboard_personalizado','SELECT')
 OR has_table_privilege('anon','dashboard_catalog.versoes_publicadas','SELECT')
 OR has_table_privilege('anon','dashboard_catalog.permissoes_dashboard_personalizado','SELECT')
 THEN RAISE EXCEPTION 'RLS ou grants perigosos'; END IF;

 BEGIN
  UPDATE dashboard_catalog.dashboards SET estado='despublicado'
  WHERE id='00000000-0000-4000-8000-000000000020';
  RAISE EXCEPTION 'Legado despublicado indevidamente';
 EXCEPTION WHEN check_violation THEN NULL;
 END;

 BEGIN
  UPDATE dashboard_catalog.dashboards SET estado='publicado',publicado_em=now()
  WHERE id='00000000-0000-4000-8000-000000000030';
  RAISE EXCEPTION 'Personalizado publicado sem versao';
 EXCEPTION WHEN check_violation THEN NULL;
 END;

 INSERT INTO dashboard_catalog.versoes_publicadas
  (dashboard_id,numero,blocos,revisao_origem,origem,criado_por)
 VALUES ('00000000-0000-4000-8000-000000000030',1,
   '[{"id":"x","kind":"text","title":"T","text":"ok"}]'::jsonb,1,
   'publicacao_inicial','00000000-0000-4000-8000-000000000001')
 RETURNING id INTO v_versao;

 BEGIN
  UPDATE dashboard_catalog.dashboards SET versao_ativa_id=v_versao
  WHERE id='00000000-0000-4000-8000-000000000020';
  RAISE EXCEPTION 'Versao de outro dashboard atribuida';
 EXCEPTION WHEN foreign_key_violation THEN NULL;
 END;

 -- A insercao de versao nao pode alterar a publicacao automaticamente.
 IF (SELECT estado FROM dashboard_catalog.dashboards
 WHERE id='00000000-0000-4000-8000-000000000030')<>'rascunho'
 THEN RAISE EXCEPTION 'Estado mudou sem RPC'; END IF;
END $$;

\ir editor-4e3a-read-assert.sql
\ir editor-4e3b-first-publication-assert.sql

-- Um rollback que apagaria uma versao deve falhar ANTES de remover a estrutura.
-- Usamos psql com ON_ERROR_STOP desativado somente na verificacao do erro esperado.
\set ON_ERROR_STOP off
\o /tmp/4e2-rollback-protection.log
\ir ../../docs/sql/editor_visual_fase4e2_rollback_CONDICIONAL.sql
\o
\set ON_ERROR_STOP on
-- O script anterior tenta abrir transacao e falha; rollback explicito.
ROLLBACK;
DO $$
BEGIN
 IF to_regclass('dashboard_catalog.versoes_publicadas') IS NULL
 THEN RAISE EXCEPTION 'Rollback apagou versoes existentes'; END IF;
END $$;
DELETE FROM dashboard_catalog.versoes_publicadas;
\ir ../../docs/sql/editor_visual_fase4e2_rollback_CONDICIONAL.sql
DO $$
BEGIN
 IF to_regclass('dashboard_catalog.versoes_publicadas') IS NOT NULL
 OR to_regclass('dashboard_catalog.permissoes_dashboard_personalizado') IS NOT NULL
 OR EXISTS (SELECT 1 FROM information_schema.columns
 WHERE table_schema='dashboard_catalog' AND table_name='dashboards'
 AND column_name='versao_ativa_id')
 OR (SELECT count(*) FROM dashboard_catalog.dashboards WHERE estado='publicado')<>5
 THEN RAISE EXCEPTION 'Rollback limpo nao restaurou estrutura'; END IF;
END $$;
\echo 'SQL_EDITOR_4E2_FOUNDATION_AND_ROLLBACK_PASSED'
