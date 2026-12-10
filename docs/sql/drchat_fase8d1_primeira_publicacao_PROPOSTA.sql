-- 8D.1 PROPOSTA: substitui a proposta 4E.3B ainda nao instalada; NAO aplicar ambas.
-- Nasce bloqueada por allowlist vazia e ausencia de grants de cliente.
-- Publicacao inicial SOMENTE DrChat quantitativo; legados inalterados.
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
 ) OR to_regprocedure('dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)') IS NULL
 OR to_regprocedure('dashboard_private.drchat_indicador_operacional(uuid,uuid,text)') IS NULL
 OR pg_catalog.to_regclass('dashboard_catalog.renderizadores_publicacao_homologados') IS NOT NULL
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
 source text NOT NULL CHECK (source IN ('static','listar_filas','drchat_conversas')),
 data_mode text NOT NULL CHECK (data_mode IN ('static','latest_snapshot','historical_interval')),
 PRIMARY KEY (kind,source,data_mode),
 CONSTRAINT homologacao_combinacao_check CHECK (
   (kind='text' AND source='static' AND data_mode='static')
   OR (kind IN ('kpi','table','bar')
    AND source='listar_filas' AND data_mode='latest_snapshot')
   OR (kind IN ('kpi','table','bar') AND source='drchat_conversas' AND data_mode='historical_interval')
 )
);
ALTER TABLE dashboard_catalog.renderizadores_publicacao_homologados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON dashboard_catalog.renderizadores_publicacao_homologados
 FROM PUBLIC,anon,authenticated,service_role;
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
 v_id text;
 v_key text;
 v_x int; v_y int; v_w int; v_h int;
 v_old jsonb;
 v_frames jsonb := '[]'::jsonb;
 v_ids text[] := ARRAY[]::text[];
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
 OR v_dashboard.versao_ativa_id IS NOT NULL
 OR v_dashboard.revisao_permissoes<>0
 OR EXISTS(SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado a WHERE a.dashboard_id=p_dashboard_id)
 OR EXISTS(SELECT 1 FROM dashboard_catalog.versoes_publicadas v WHERE v.dashboard_id=p_dashboard_id) THEN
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
 -- Validacao integral independente do cliente: contrato V3, geometria,
 -- escopo do renderer e identidade unica. Nenhum componente e descartado.
 IF octet_length(v_layout.blocos::text)>131072 THEN
  RAISE EXCEPTION 'Layout excede limite' USING ERRCODE='22023';
 END IF;
 LOCK TABLE dashboard_catalog.renderizadores_publicacao_homologados IN SHARE MODE;
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_layout.blocos) LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
  OR NOT(v_item ?& ARRAY['id','kind','title','x','y','w','h','source','metric','chartOrientation','text','drchatConfig'])
  OR (SELECT count(*) FROM jsonb_object_keys(v_item))<>12
  OR EXISTS(SELECT 1 FROM unnest(ARRAY['id','kind','title','source','metric','chartOrientation','text']) k WHERE jsonb_typeof(v_item->k) IS DISTINCT FROM 'string')
  THEN RAISE EXCEPTION 'Componente invalido' USING ERRCODE='22023'; END IF;
  v_id:=v_item->>'id';v_kind:=v_item->>'kind';
  IF v_id !~ '^[a-zA-Z0-9_-]{1,64}$' OR v_id=ANY(v_ids)
  OR length(btrim(v_item->>'title')) NOT BETWEEN 1 AND 80
  OR length(v_item->>'title')>80 OR length(v_item->>'text')>2000
  OR v_item->>'chartOrientation' NOT IN ('vertical','horizontal')
  THEN RAISE EXCEPTION 'Componente invalido' USING ERRCODE='22023'; END IF;
  IF v_item->>'source'<>'drchat_conversas' OR v_kind NOT IN ('kpi','table','bar')
  OR NOT EXISTS(SELECT 1 FROM dashboard_catalog.renderizadores_publicacao_homologados h
   WHERE h.kind=v_kind AND h.source='drchat_conversas' AND h.data_mode='historical_interval')
  THEN RAISE EXCEPTION 'Renderer nao homologado' USING ERRCODE='55000'; END IF;
  v_ids := pg_catalog.array_append(v_ids, v_id);
  FOR v_key IN SELECT pg_catalog.unnest(ARRAY['x','y','w','h']) LOOP
   IF pg_catalog.jsonb_typeof(v_item->v_key) IS DISTINCT FROM 'number'
     OR COALESCE((v_item->>v_key) ~ '^[0-9]{1,2}$', false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Coordenada invalida' USING ERRCODE = '22023';
   END IF;
  END LOOP;
  v_x := (v_item->>'x')::int;
  v_y := (v_item->>'y')::int;
  v_w := (v_item->>'w')::int;
  v_h := (v_item->>'h')::int;
  IF v_w < 2 OR v_h < 2 OR v_x + v_w > 12 OR v_y + v_h > 50 THEN
   RAISE EXCEPTION 'Componente fora da grade' USING ERRCODE = '22023';
  END IF;
  FOR v_old IN SELECT value FROM pg_catalog.jsonb_array_elements(v_frames) LOOP
   IF v_x < (v_old->>'x')::int + (v_old->>'w')::int
    AND v_x + v_w > (v_old->>'x')::int
    AND v_y < (v_old->>'y')::int + (v_old->>'h')::int
    AND v_y + v_h > (v_old->>'y')::int THEN
    RAISE EXCEPTION 'Blocos sobrepostos' USING ERRCODE = '22023';
   END IF;
  END LOOP;
  v_frames := v_frames || pg_catalog.jsonb_build_array(
    pg_catalog.jsonb_build_object('x',v_x,'y',v_y,'w',v_w,'h',v_h)
  );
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

 -- A versao tentativa permanece invisivel a outras transacoes.
 -- O mesmo resolvedor e a mesma consulta do monitor validam cada componente.
 -- Qualquer falha reverte INSERT, ponteiro, estado e auditoria integralmente.
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_layout.blocos) LOOP
  PERFORM dashboard_private.drchat_indicador_operacional(p_dashboard_id,v_versao,v_item->>'id');
 END LOOP;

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
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
-- Somente o owner administrativo que instala esta proposta pode executar a validacao interna.
GRANT EXECUTE ON FUNCTION dashboard_private.drchat_indicador_operacional(uuid,uuid,text) TO CURRENT_USER;
-- NENHUM grant de cliente. Ativacao em transacao posterior, apos homologacao real.
NOTIFY pgrst,'reload schema';
COMMIT;
