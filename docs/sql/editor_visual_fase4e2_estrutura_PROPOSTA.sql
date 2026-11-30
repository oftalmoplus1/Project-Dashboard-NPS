-- Fase 4E.2 / PROPOSTA PARA REVISAO: NAO EXECUTAR EM PRODUCAO.
-- Base: inventario SQL self-hosted de 30/11/2026; requer backup recuperavel,
-- preflight novamente na hora da mudanca e teste isolado antes de aplicar.
-- Este script prepara somente estrutura. Nao cria RPC, nao concede acesso
-- a usuarios, nao publica dashboards e nao toca em fontes de chamadas.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

-- Falha fechada se uma instalacao parcial ou revisao conflitante existir.
DO $preflight$
BEGIN
 IF to_regclass('dashboard_catalog.dashboards') IS NULL
 OR to_regclass('dashboard_catalog.editor_layout_rascunhos') IS NULL
 OR to_regclass('dashboard_catalog.auditoria') IS NULL
 OR to_regclass('dashboard_catalog.acesso_dashboards') IS NULL
 OR to_regclass('dashboard_catalog.versoes_publicadas') IS NOT NULL
 OR to_regclass('dashboard_catalog.permissoes_dashboard_personalizado') IS NOT NULL
 OR EXISTS (SELECT 1 FROM information_schema.columns
            WHERE table_schema='dashboard_catalog' AND table_name='dashboards'
              AND column_name IN ('primeira_publicacao_em','versao_ativa_id',
                                  'revisao_publicacao','revisao_permissoes'))
 THEN
  RAISE EXCEPTION 'Estrutura divergente; executar inventario e revisar manualmente';
 END IF;
 IF NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_constraint
   WHERE conrelid='dashboard_catalog.dashboards'::regclass
     AND conname='dashboards_estado_check'
     AND pg_get_constraintdef(oid) =
      'CHECK ((estado = ANY (ARRAY[''rascunho''::text, ''publicado''::text])))'
 ) OR NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_constraint
   WHERE conrelid='dashboard_catalog.dashboards'::regclass
     AND conname='dashboards_publicacao_consistente'
     AND pg_get_constraintdef(oid) =
      'CHECK ((((estado = ''rascunho''::text) AND (publicado_em IS NULL)) OR ((estado = ''publicado''::text) AND (publicado_em IS NOT NULL))))'
 ) THEN
  RAISE EXCEPTION 'Constraints divergem do inventario; abortando';
 END IF;
END;
$preflight$;

ALTER TABLE dashboard_catalog.dashboards
 ADD COLUMN primeira_publicacao_em timestamptz,
 ADD COLUMN versao_ativa_id uuid,
 ADD COLUMN revisao_publicacao bigint NOT NULL DEFAULT 0
   CHECK (revisao_publicacao >= 0),
 ADD COLUMN revisao_permissoes bigint NOT NULL DEFAULT 0
   CHECK (revisao_permissoes >= 0);

-- Legados nao sao convertidos em personalizados: a coluna representa
-- data historica conhecida, mas nao concede ACL ou acesso a versoes.
UPDATE dashboard_catalog.dashboards
SET primeira_publicacao_em = publicado_em
WHERE codigo IS NOT NULL AND estado='publicado' AND publicado_em IS NOT NULL;

CREATE TABLE dashboard_catalog.versoes_publicadas (
 id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
 dashboard_id uuid NOT NULL
   REFERENCES dashboard_catalog.dashboards(id) ON DELETE RESTRICT,
 numero bigint NOT NULL CHECK (numero >= 1),
 blocos jsonb NOT NULL,
 revisao_origem bigint NOT NULL CHECK (revisao_origem >= 0),
 origem text NOT NULL CHECK (origem IN
   ('publicacao_inicial','atualizacao_automatica','restauracao','reativacao')),
 versao_restaurada_id uuid,
 criado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 criado_em timestamptz NOT NULL DEFAULT pg_catalog.now(),
 CONSTRAINT versoes_blocos_validos CHECK (
   pg_catalog.jsonb_typeof(blocos)='array'
   AND pg_catalog.jsonb_array_length(blocos) BETWEEN 1 AND 40
   AND pg_catalog.octet_length(blocos::text) <= 131072
 ),
 CONSTRAINT versoes_numero_unico UNIQUE (dashboard_id, numero),
 CONSTRAINT versoes_dashboard_id_unico UNIQUE (dashboard_id, id),
 CONSTRAINT versoes_restaurada_fk FOREIGN KEY (dashboard_id, versao_restaurada_id)
   REFERENCES dashboard_catalog.versoes_publicadas(dashboard_id, id)
   ON DELETE SET NULL (versao_restaurada_id)
);

ALTER TABLE dashboard_catalog.dashboards
 ADD CONSTRAINT dashboards_versao_ativa_fk
 FOREIGN KEY (id, versao_ativa_id)
 REFERENCES dashboard_catalog.versoes_publicadas(dashboard_id, id)
 DEFERRABLE INITIALLY IMMEDIATE;

CREATE INDEX versoes_publicadas_recentes_idx
 ON dashboard_catalog.versoes_publicadas (dashboard_id, numero DESC);

CREATE TABLE dashboard_catalog.permissoes_dashboard_personalizado (
 dashboard_id uuid NOT NULL REFERENCES dashboard_catalog.dashboards(id)
   ON DELETE CASCADE,
 usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 concedido_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 concedido_em timestamptz NOT NULL DEFAULT pg_catalog.now(),
 PRIMARY KEY (dashboard_id, usuario_id)
);
CREATE INDEX permissoes_dashboard_usuario_idx
 ON dashboard_catalog.permissoes_dashboard_personalizado(usuario_id, dashboard_id);

-- Novo estado, apenas para personalizados. Publicado_em permanece preenchido
-- em despublicado; primeira_publicacao_em guarda a primeira ativacao.
ALTER TABLE dashboard_catalog.dashboards
 DROP CONSTRAINT dashboards_estado_check,
 ADD CONSTRAINT dashboards_estado_check CHECK (
   estado IN ('rascunho','publicado','despublicado')
   AND (estado <> 'despublicado' OR codigo IS NULL)
 ),
 DROP CONSTRAINT dashboards_publicacao_consistente,
 ADD CONSTRAINT dashboards_publicacao_consistente CHECK (
   (estado='rascunho' AND publicado_em IS NULL)
   OR (estado IN ('publicado','despublicado') AND publicado_em IS NOT NULL)
 ),
 ADD CONSTRAINT dashboards_personalizados_publicacao_check CHECK (
   codigo IS NOT NULL OR
   (estado='rascunho' AND primeira_publicacao_em IS NULL
     AND versao_ativa_id IS NULL)
   OR
   (estado IN ('publicado','despublicado')
     AND primeira_publicacao_em IS NOT NULL
     AND versao_ativa_id IS NOT NULL)
 );

-- Somente estrutura privada. Protecao independente de politicas RLS.
ALTER TABLE dashboard_catalog.versoes_publicadas ENABLE ROW LEVEL SECURITY;
ALTER TABLE dashboard_catalog.permissoes_dashboard_personalizado ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE dashboard_catalog.versoes_publicadas,
 dashboard_catalog.permissoes_dashboard_personalizado FROM PUBLIC, anon, authenticated;
-- Nao se concedem grants de INSERT/SELECT/UPDATE/DELETE e nao ha RPC nesta fase.
-- Os procedimentos 4E.3 devem validar admin/manager, versao ativa e grant.
-- Nao adicionar politicas RLS liberais para fazer a API funcionar.
NOTIFY pgrst, 'reload schema';
COMMIT;
