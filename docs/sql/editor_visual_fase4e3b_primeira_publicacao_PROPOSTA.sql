-- FASE 4E.3B / PROPOSTA. NAO INSTALAR NO SUPABASE PRODUTIVO.
-- Requer 4E.2 instalada com backup validado, preflight e posflight.
-- Renderer allowlist nasce VAZIA: PUBLICACAO DESABILITADA ate homologacao.
-- Nunca enviar conteudo de layout ou autorizacao de renderer pelo cliente.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';

DO $preflight$
BEGIN
 IF pg_catalog.to_regclass('dashboard_catalog.versoes_publicadas') IS NULL
 OR pg_catalog.to_regclass('dashboard_catalog.editor_layout_rascunhos') IS NULL
 OR pg_catalog.to_regclass('dashboard_catalog.auditoria') IS NULL
 OR NOT EXISTS (
   SELECT 1 FROM information_schema.columns
   WHERE table_schema='dashboard_catalog' AND table_name='dashboards'
     AND column_name='revisao_publicacao'
 ) OR pg_catalog.to_regclass('dashboard_catalog.renderizadores_publicacao_homologados') IS NOT NULL
 OR pg_catalog.to_regprocedure('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)') IS NOT NULL
 THEN
  RAISE EXCEPTION 'Dependencias 4E.2 ausentes ou 4E.3B ja existente';
 END IF;
END;
$preflight$;

-- Somente operacoes administrativas de homologacao apos renderizador real,
-- testes ponta a ponta e revisao do contrato de fonte.
CREATE TABLE dashboard_catalog.renderizadores_publicacao_homologados (
 kind text NOT NULL CHECK (kind IN ('text','kpi','table','bar')),
 source text NOT NULL CHECK (source IN ('static','listar_filas')),
 data_mode text NOT NULL CHECK (data_mode IN ('static','latest_snapshot')),
 PRIMARY KEY (kind,source,data_mode),
 CONSTRAINT homologacao_combinacao_check CHECK (
   (kind='text' AND source='static' AND data_mode='static')
   OR (kind IN ('kpi','table','bar')
    AND source='listar_filas' AND data_mode='latest_snapshot')
 )
);
ALTER TABLE dashboard_catalog.renderizadores_publicacao_homologados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON dashboard_catalog.renderizadores_publicacao_homologados
 FROM PUBLIC,anon,authenticated;
-- PROPOSITALMENTE SEM INSERT de allowlist.

CREATE FUNCTION dashboard_catalog.publicar_primeira_versao(
 p_dashboard_id uuid,p_revisao_layout bigint,p_revisao_publicacao bigint
)
RETURNS TABLE (versao_id uuid,numero bigint,revisao_publicacao bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE
 v_usuario uuid := auth.uid();
 v_perfil text;
 v_dashboard dashboard_catalog.dashboards%ROWTYPE;
 v_layout dashboard_catalog.editor_layout_rascunhos%ROWTYPE;
 v_item jsonb;
 v_kind text;
 v_source text;
 v_mode text;
 v_versao uuid;
BEGIN
 IF v_usuario IS NULL THEN
  RAISE EXCEPTION 'Sessao obrigatoria' USING ERRCODE='42501';
 END IF;
 SELECT u.raw_app_meta_data->>'dashboard_role' INTO v_perfil
 FROM auth.users u WHERE u.id=v_usuario;
 IF v_perfil IS DISTINCT FROM 'admin' THEN
  RAISE EXCEPTION 'Somente admin' USING ERRCODE='42501';
 END IF;
 IF p_dashboard_id IS NULL OR p_revisao_layout IS NULL OR p_revisao_layout<1
 OR p_revisao_publicacao IS DISTINCT FROM 0 THEN
  RAISE EXCEPTION 'Revisoes invalidas' USING ERRCODE='22023';
 END IF;

 -- Lock obrigatorio, serializa a publicacao e uma gravacao concorrente do layout.
 SELECT d.* INTO v_dashboard FROM dashboard_catalog.dashboards d
 WHERE d.id=p_dashboard_id FOR UPDATE;
 IF NOT FOUND OR v_dashboard.codigo IS NOT NULL
 OR v_dashboard.estado IS DISTINCT FROM 'rascunho'
 OR v_dashboard.publicado_em IS NOT NULL
 OR v_dashboard.primeira_publicacao_em IS NOT NULL
 OR v_dashboard.versao_ativa_id IS NOT NULL THEN
  RAISE EXCEPTION 'Dashboard indisponivel para primeira publicacao'
   USING ERRCODE='P0002';
 END IF;
 IF v_dashboard.revisao_publicacao<>p_revisao_publicacao THEN
  RAISE EXCEPTION 'Revisao de publicacao conflitante' USING ERRCODE='40001';
 END IF;

 SELECT l.* INTO v_layout
 FROM dashboard_catalog.editor_layout_rascunhos l
 WHERE l.dashboard_id=p_dashboard_id;
 IF NOT FOUND OR v_layout.revisao<>p_revisao_layout THEN
  RAISE EXCEPTION 'Revisao de layout conflitante' USING ERRCODE='40001';
 END IF;
 IF pg_catalog.jsonb_typeof(v_layout.blocos) IS DISTINCT FROM 'array'
 OR pg_catalog.jsonb_array_length(v_layout.blocos) NOT BETWEEN 1 AND 40 THEN
  RAISE EXCEPTION 'Layout incompleto' USING ERRCODE='22023';
 END IF;
 -- Validacao adicional server-side sobre snapshot que ja passou pela RPC
 -- de autosave V2. Registro de homologacao SEM linhas sempre bloqueia.
 FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(v_layout.blocos)
 LOOP
  IF pg_catalog.jsonb_typeof(v_item) IS DISTINCT FROM 'object'
  OR pg_catalog.jsonb_typeof(v_item->'title') IS DISTINCT FROM 'string'
  OR pg_catalog.char_length(pg_catalog.btrim(v_item->>'title'))=0
  OR pg_catalog.jsonb_typeof(v_item->'kind') IS DISTINCT FROM 'string' THEN
   RAISE EXCEPTION 'Componente incompleto' USING ERRCODE='22023';
  END IF;
  v_kind := v_item->>'kind';
  v_source := CASE WHEN v_kind='text' AND v_item->>'source' IS NULL
    THEN 'static' ELSE v_item->>'source' END;
  v_mode := CASE WHEN v_kind='text' THEN 'static'
    WHEN v_source='listar_filas' THEN 'latest_snapshot'
    ELSE NULL END;
  IF (v_kind='text' AND
     (pg_catalog.char_length(pg_catalog.btrim(COALESCE(v_item->>'text','')))=0
      OR v_item->>'metric'<>''))
  OR (v_source='listar_filas'
      AND (v_kind NOT IN ('kpi','table','bar')
       OR v_item->>'metric' NOT IN ('','received','answered','abandoned')))
  OR NOT EXISTS (
    SELECT 1 FROM dashboard_catalog.renderizadores_publicacao_homologados h
    WHERE h.kind=v_kind AND h.source=v_source AND h.data_mode=v_mode
  ) THEN
   RAISE EXCEPTION 'Renderer ou metrica ainda nao homologado'
    USING ERRCODE='55000';
  END IF;
 END LOOP;

 -- Uma unica transacao: historico, ponteiro, estado e auditoria.
 INSERT INTO dashboard_catalog.versoes_publicadas
  (dashboard_id,numero,blocos,revisao_origem,origem,criado_por)
 VALUES (p_dashboard_id,1,v_layout.blocos,v_layout.revisao,
  'publicacao_inicial',v_usuario)
 RETURNING id INTO v_versao;

 UPDATE dashboard_catalog.dashboards d
 SET estado='publicado',publicado_em=pg_catalog.clock_timestamp(),
 primeira_publicacao_em=pg_catalog.clock_timestamp(),
 versao_ativa_id=v_versao,revisao_publicacao=d.revisao_publicacao+1,
 atualizado_em=pg_catalog.clock_timestamp()
 WHERE d.id=p_dashboard_id;

 INSERT INTO dashboard_catalog.auditoria
  (operador_id,acao,tipo_objeto,objeto_id,contexto)
 VALUES (v_usuario,'publicar_primeira_versao','dashboard',p_dashboard_id,
  pg_catalog.jsonb_build_object('versao_id',v_versao,
   'numero',1,'revisao_layout',v_layout.revisao,
   'quantidade_blocos',pg_catalog.jsonb_array_length(v_layout.blocos)));
 RETURN QUERY SELECT v_versao,1::bigint,1::bigint;
END;
$function$;

CREATE FUNCTION public.dashboard_editor_publicar_primeira_versao(
 p_dashboard_id uuid,p_revisao_layout bigint,p_revisao_publicacao bigint
)
RETURNS TABLE (versao_id uuid,numero bigint,revisao_publicacao bigint)
LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $function$
 SELECT versao_id,numero,revisao_publicacao
 FROM dashboard_catalog.publicar_primeira_versao(
  p_dashboard_id,p_revisao_layout,p_revisao_publicacao);
$function$;

REVOKE ALL ON FUNCTION dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)
 FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)
 TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
