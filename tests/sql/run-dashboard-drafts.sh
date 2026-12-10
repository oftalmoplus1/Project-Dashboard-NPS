#!/usr/bin/env bash
# Teste destrutivo APENAS no banco Postgres temporario criado pelo GitHub Actions.
set -euo pipefail
: "${PGHOST:?Configurar PGHOST do servico Postgres temporario}"
: "${PGDATABASE:?Configurar PGDATABASE do servico Postgres temporario}"
: "${PGUSER:?Configurar PGUSER do servico Postgres temporario}"
: "${PGPASSWORD:?Configurar PGPASSWORD do servico Postgres temporario}"
if [[ "${PGHOST}" != "127.0.0.1" || "${PGDATABASE}" != "dashboard_drafts_ci" ]]; then
  echo "ERRO: recusado executar contra banco nao temporario" >&2
  exit 2
fi

psql -X -v ON_ERROR_STOP=1 -f tests/sql/dashboard-drafts-bootstrap.sql
psql -X -v ON_ERROR_STOP=1 -f docs/sql/dashboard_catalogo_fase2_estrutura.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/dashboard-drafts-seed.sql
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase1_criar_rascunho_20261124.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/dashboard-drafts-assert.sql

# Duas sessoes distintas criam rascunhos simultaneamente no mesmo topico.
# O SELECT FOR UPDATE do topico precisa serializar a alocacao de posicao.
psql -X -v ON_ERROR_STOP=1 -c  "SET ROLE authenticated;
  SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
  SELECT public.dashboard_catalogo_criar_personalizado('Simultaneo A',NULL,'relatorios');"   >/tmp/dashboard-drafts-parallel-a.log 2>&1 &
pid_a=$!
psql -X -v ON_ERROR_STOP=1 -c  "SET ROLE authenticated;
  SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
  SELECT public.dashboard_catalogo_criar_personalizado('Simultaneo B',NULL,'relatorios');"   >/tmp/dashboard-drafts-parallel-b.log 2>&1 &
pid_b=$!
failed=0
wait "$pid_a" || { cat /tmp/dashboard-drafts-parallel-a.log; failed=1; }
wait "$pid_b" || { cat /tmp/dashboard-drafts-parallel-b.log; failed=1; }
if (( failed != 0 )); then exit 1; fi

psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  v_count bigint;
  v_unique bigint;
BEGIN
  SELECT COUNT(*),COUNT(DISTINCT posicao)
  INTO v_count,v_unique
  FROM dashboard_catalog.topico_dashboards
  WHERE topico_id='00000000-0000-4000-8000-000000000010';

  IF v_count <> 4 OR v_unique <> 4 THEN
    RAISE EXCEPTION 'Concorrencia nao atribuiu posicoes unicas: % e %', v_count, v_unique;
  END IF;
  IF (SELECT count(*) FROM dashboard_catalog.auditoria WHERE acao='criar_rascunho') <> 3 THEN
    RAISE EXCEPTION 'Eventos de auditoria ausentes apos concorrencia';
  END IF;
  IF (SELECT count(*) FROM dashboard_catalog.dashboards WHERE estado='publicado') <> 1
     OR (SELECT count(*) FROM dashboard_catalog.acesso_dashboards) <> 0 THEN
    RAISE EXCEPTION 'Publicacao ou grant inesperado';
  END IF;
END
$$;
SQL
# Fase 3B: executar preflight/posflight no banco EFEMERO de CI.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase3b_preflight_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase3b_layout_rascunho_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase3b_posflight_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/editor-layout-assert.sql
# Fase 4D: contrato V2 aplicado SOMENTE no Postgres efemero da CI.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase4d_queue_config_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/editor-queue-config-assert.sql
# V3 proposto: testar no banco descartavel, restaurar V2 somente apos ROLLBACK dos fixtures V3.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_fase7e1b_layout_preflight_READONLY.sql
# Exercitar o mesmo arquivo consolidado que sera aplicado em producao.
psql -X -v ON_ERROR_STOP=1 -f tests/sql/drchat-implantacao-consolidada-bootstrap.sql
# Validar primeiro a instalacao normal, sem alterar atributos do papel leitor.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_implantacao_consolidada_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_implantacao_posflight_READONLY.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/drchat-equipes-assert.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/editor-drchat-v3-assert.sql
# Inventory must also work when the publication foundation/RPCs are absent.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_fase8a_publicacao_preflight_READONLY.sql
# Rollback seguro apenas depois de os fixtures V3 serem revertidos pelos testes.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_implantacao_ROLLBACK_PROPOSTA.sql
# Falha deliberada na segunda metade, depois de substituir V2 por V3 na transacao.
psql -X -v ON_ERROR_STOP=1 -c "ALTER ROLE drchat_dashboard_reader INHERIT"
if psql -X -v ON_ERROR_STOP=1 -f docs/sql/drchat_implantacao_consolidada_PROPOSTA.sql >/tmp/drchat-atomic-failure.log 2>&1; then
  echo "ERRO: instalacao deveria abortar no guard do leitor" >&2
  exit 1
fi
grep -q 'Menor privilegio 7C.4 nao confirmado' /tmp/drchat-atomic-failure.log
psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $assert$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure
 AND md5(replace(prosrc,E'\r\n',E'\n'))='b28b60a50138eef14d47c992584c96d0')
 OR to_regprocedure('public.dashboard_drchat_equipes_administrativas()') IS NOT NULL
 OR to_regprocedure('dashboard_private.drchat_equipes_administrativas()') IS NOT NULL
 THEN RAISE EXCEPTION 'Instalacao parcial nao revertida'; END IF;
END
$assert$;
ALTER ROLE drchat_dashboard_reader NOINHERIT;
SQL
echo "DRCHAT_ATOMIC_ROLLBACK_PASSED"
# Exercicio de rollback, depois que o layout V2 foi substituido por legado no teste.
psql -X -v ON_ERROR_STOP=1 -f docs/sql/editor_visual_fase4d_queue_config_ROLLBACK_PROPOSTA.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/editor-queue-rollback-assert.sql
psql -X -v ON_ERROR_STOP=1 -f tests/sql/editor-4e2-foundation-assert.sql
echo "POSTGRESQL_EDITOR_4E2_FOUNDATION_PASSED"
echo "POSTGRESQL_DRAFTS_INTEGRATION_PASSED"
echo "POSTGRESQL_EDITOR_LAYOUT_INTEGRATION_PASSED"
echo "POSTGRESQL_EDITOR_QUEUE_CONFIG_V2_PASSED"
echo "POSTGRESQL_EDITOR_QUEUE_CONFIG_ROLLBACK_PASSED"
