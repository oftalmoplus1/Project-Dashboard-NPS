-- PROPOSTA 8E: instalacao consolidada FECHADA, nao ativar em producao antes da revisao.
-- Substitui a execucao isolada das quatro propostas 8B.1/8B.2/8D.1/8D.2.
-- Nao execute a proposta legada 4E.3B em conjunto. Nao publica, nao concede ACL.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
-- Origem: docs/sql/drchat_fase8b1_resolver_componente_PROPOSTA.sql
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('dashboard_catalog.ler_versao_ativa(uuid)')
 AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""']
 AND md5(replace(p.prosrc,E'\r\n',E'\n'))='504c6021941ff35352d91c837ad905bf')
 OR has_function_privilege('anon','dashboard_catalog.ler_versao_ativa(uuid)','EXECUTE')
 OR has_function_privilege('service_role','dashboard_catalog.ler_versao_ativa(uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'Leitor ativo 4E.3A divergente; revisar antes de instalar'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE oid IN ('dashboard_catalog.versoes_publicadas'::regclass,
 'dashboard_catalog.permissoes_dashboard_personalizado'::regclass) AND relrowsecurity)<>2
 THEN RAISE EXCEPTION 'RLS de publicacao obrigatoria'; END IF;
END
$guard$;

CREATE FUNCTION dashboard_catalog.drchat_resolver_componente_operacional(
 p_dashboard_id uuid,p_versao_id uuid,p_bloco_id text
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $fn$
DECLARE
 v_blocos jsonb;
 v_bloco jsonb;
 v_cfg jsonb;
 v_inicio date;
 v_fim date;
 v_kind text;
 v_metric text;
 v_dim text;
BEGIN
 IF p_dashboard_id IS NULL OR p_versao_id IS NULL OR p_bloco_id IS NULL
 OR length(p_bloco_id) NOT BETWEEN 1 AND 128 OR btrim(p_bloco_id)<>p_bloco_id
 OR p_bloco_id~'[[:cntrl:]]' THEN
  RAISE EXCEPTION 'Seletor invalido' USING ERRCODE='22023';
 END IF;
 -- Revalidar sessao/papel atual/ACL/status e versao ativa em TODA chamada.
 SELECT v.blocos INTO v_blocos
 FROM dashboard_catalog.ler_versao_ativa(p_dashboard_id) v
 WHERE v.versao_id=p_versao_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Componente indisponivel' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(v_blocos) b WHERE b->>'id'=p_bloco_id)<>1
 THEN RAISE EXCEPTION 'Componente indisponivel' USING ERRCODE='42501'; END IF;
 SELECT b INTO v_bloco FROM jsonb_array_elements(v_blocos) b WHERE b->>'id'=p_bloco_id;
 v_cfg:=v_bloco->'drchatConfig';v_kind:=v_bloco->>'kind';v_metric:=v_bloco->>'metric';v_dim:=v_cfg->>'dimension';
 IF jsonb_typeof(v_bloco) IS DISTINCT FROM 'object'
 OR v_bloco->>'source' IS DISTINCT FROM 'drchat_conversas'
 OR coalesce(v_kind,'') NOT IN ('kpi','table','bar')
 OR coalesce(v_metric,'') NOT IN ('iniciadas','concluidas','pendentes','em_andamento','outras','taxa_conclusao_pct')
 OR jsonb_typeof(v_cfg) IS DISTINCT FROM 'object'
 OR v_cfg->'version' IS DISTINCT FROM '1'::jsonb
 OR v_cfg->'selection' IS DISTINCT FROM '{"mode":"all"}'::jsonb
 OR (v_kind='kpi' AND v_dim IS DISTINCT FROM 'total')
 OR (v_kind IN ('table','bar') AND coalesce(v_dim,'') NOT IN ('origem','plataforma'))
 OR (v_kind='kpi' AND (SELECT count(*) FROM jsonb_object_keys(v_cfg))<>4)
 OR (v_kind IN ('table','bar') AND ((SELECT count(*) FROM jsonb_object_keys(v_cfg))<>7
 OR coalesce(v_cfg->>'sortBy','') NOT IN ('name','metric')
 OR coalesce(v_cfg->>'direction','') NOT IN ('asc','desc')
 OR coalesce(v_cfg->'limit','null'::jsonb) NOT IN ('5'::jsonb,'10'::jsonb,'20'::jsonb,'"all"'::jsonb)))
 THEN RAISE EXCEPTION 'Componente fora do escopo candidato' USING ERRCODE='55000'; END IF;
 IF jsonb_typeof(v_cfg->'range') IS DISTINCT FROM 'object'
 OR (SELECT count(*) FROM jsonb_object_keys(v_cfg->'range'))<>2
 OR jsonb_typeof(v_cfg->'range'->'start') IS DISTINCT FROM 'string'
 OR jsonb_typeof(v_cfg->'range'->'end') IS DISTINCT FROM 'string'
 OR coalesce(v_cfg->'range'->>'start','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
 OR coalesce(v_cfg->'range'->>'end','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
 THEN RAISE EXCEPTION 'Periodo invalido' USING ERRCODE='22023'; END IF;
 BEGIN
  v_inicio:=(v_cfg->'range'->>'start')::date;
  v_fim:=(v_cfg->'range'->>'end')::date;
 EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN
  RAISE EXCEPTION 'Periodo invalido' USING ERRCODE='22023';
 END;
 IF v_inicio<date '2026-11-09' OR v_fim>date '2026-12-08' OR v_fim<v_inicio
 OR v_fim >= (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date
 THEN RAISE EXCEPTION 'Periodo fora do escopo candidato' USING ERRCODE='55000'; END IF;
 RETURN jsonb_build_object('metric',v_metric,'kind',v_kind,'dimension',v_dim,'start',v_inicio,'end',v_fim);
END
$fn$;
REVOKE ALL ON FUNCTION dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- Deliberadamente sem wrapper publico e sem GRANT EXECUTE. Somente futura RPC
-- dedicada, apos revisao, podera receber acesso a este helper.

-- Origem: docs/sql/drchat_fase8b2_indicador_operacional_PROPOSTA.sql
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='drchat_operational_reader')
 OR to_regprocedure('dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)') IS NULL
 OR (SELECT count(*) FROM pg_class WHERE oid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass) AND relrowsecurity)<>3
 THEN RAISE EXCEPTION 'Fundacao operacional divergente'; END IF;
 IF EXISTS(SELECT 1 FROM pg_policy WHERE polrelid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND NOT polpermissive AND 0=ANY(polroles) AND polcmd IN ('r','*'))
 THEN RAISE EXCEPTION 'Policy restritiva PUBLIC exige revisao'; END IF;
END
$guard$;
CREATE ROLE drchat_operational_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT;
GRANT USAGE ON SCHEMA drchat,dashboard_catalog,dashboard_private TO drchat_operational_reader;
GRANT EXECUTE ON FUNCTION dashboard_catalog.ler_versao_ativa(uuid),dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text) TO drchat_operational_reader;
GRANT SELECT(company_id,status,created_at,synced_at,channel_platform,origin) ON drchat.conversas TO drchat_operational_reader;
GRANT SELECT(company_id) ON drchat.equipes TO drchat_operational_reader;
GRANT SELECT(stream,checkpoint_at) ON drchat.sync_state TO drchat_operational_reader;
CREATE POLICY drchat_operational_reader_select ON drchat.conversas FOR SELECT TO drchat_operational_reader USING(true);
CREATE POLICY drchat_operational_reader_select ON drchat.equipes FOR SELECT TO drchat_operational_reader USING(true);
CREATE POLICY drchat_operational_reader_select ON drchat.sync_state FOR SELECT TO drchat_operational_reader USING(true);

CREATE FUNCTION dashboard_private.drchat_indicador_operacional(p_dashboard_id uuid,p_versao_id uuid,p_bloco_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE
 v_cfg jsonb; v_empresa text; v_empresas bigint; v_hist timestamptz; v_inc timestamptz;
 v_de timestamptz; v_ate timestamptz; v_metric text; v_dim text;
 v_total jsonb; v_groups jsonb; v_now timestamptz:=statement_timestamp();
BEGIN
 -- Invoca leitor 4E.3A: auth.uid e papel atual, ACL, dashboard publicado e versao ativa.
 v_cfg:=dashboard_catalog.drchat_resolver_componente_operacional(p_dashboard_id,p_versao_id,p_bloco_id);
 v_metric:=v_cfg->>'metric';v_dim:=v_cfg->>'dimension';
 v_de:=(v_cfg->>'start')::date::timestamp AT TIME ZONE 'America/Sao_Paulo';
 v_ate:=((v_cfg->>'end')::date+1)::timestamp AT TIME ZONE 'America/Sao_Paulo';
 SELECT count(*),min(company_id) INTO v_empresas,v_empresa
 FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) x;
 IF v_empresas<>1 OR nullif(btrim(v_empresa),'') IS NULL THEN
  RAISE EXCEPTION 'Escopo empresarial nao homologado' USING ERRCODE='55000'; END IF;
 SELECT checkpoint_at INTO v_hist FROM drchat.sync_state WHERE stream='conversas_historico';
 SELECT checkpoint_at INTO v_inc FROM drchat.sync_state WHERE stream='conversas_incremental';
 IF v_hist IS NULL OR v_inc IS NULL OR NOT isfinite(v_hist) OR NOT isfinite(v_inc)
 OR v_hist<v_ate OR v_inc<v_hist OR v_inc>v_now OR v_inc<v_now-interval '30 minutes'
 OR EXISTS(SELECT 1 FROM drchat.conversas WHERE company_id=v_empresa AND created_at>=v_de AND created_at<v_ate AND synced_at IS NULL)
 THEN RAISE EXCEPTION 'Cobertura ou atualizacao indisponivel' USING ERRCODE='55000'; END IF;
 -- Sem nomes de equipe, IDs individuais, duracoes ou metricas nao selecionadas.
 WITH base AS (
  SELECT CASE WHEN cardinality(status)=1 AND status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN status[1] ELSE 'OUTRAS' END situacao,
  CASE WHEN v_dim='origem' THEN
    CASE WHEN lower(btrim(origin)) IN ('contato','empresa') THEN lower(btrim(origin)) WHEN nullif(btrim(origin),'') IS NULL THEN 'sem_origem' ELSE 'outra_origem' END
   WHEN v_dim='plataforma' THEN
    CASE WHEN lower(btrim(channel_platform)) IN ('whatsapp','webchat') THEN lower(btrim(channel_platform)) WHEN nullif(btrim(channel_platform),'') IS NULL THEN 'sem_plataforma' ELSE 'outra_plataforma' END
   ELSE 'total' END grupo
  FROM drchat.conversas WHERE company_id=v_empresa AND created_at>=v_de AND created_at<v_ate AND synced_at IS NOT NULL
 ), agregados AS (
  SELECT CASE WHEN grouping(grupo)=1 THEN 'total' ELSE grupo END chave,grouping(grupo) total_row,count(*) n,
  count(*) FILTER(WHERE situacao='COMPLETED') completed,
  count(*) FILTER(WHERE situacao='PENDING') pending,
  count(*) FILTER(WHERE situacao='IN_PROGRESS') ongoing,
  count(*) FILTER(WHERE situacao='OUTRAS') other
  FROM base GROUP BY GROUPING SETS ((),(grupo))
 ), valores AS (
  SELECT chave,total_row,n,CASE v_metric WHEN 'iniciadas' THEN n::numeric WHEN 'concluidas' THEN completed::numeric
  WHEN 'pendentes' THEN pending::numeric WHEN 'em_andamento' THEN ongoing::numeric WHEN 'outras' THEN other::numeric
  WHEN 'taxa_conclusao_pct' THEN 100.0*completed/nullif(n,0) END valor
  FROM agregados
 )
 SELECT (SELECT jsonb_build_object('observed',n,'value',valor) FROM valores WHERE total_row=1),
 coalesce((SELECT jsonb_agg(jsonb_build_object('key',chave,'observed',n,'value',valor) ORDER BY chave)
 FROM valores WHERE total_row=0 AND v_dim<>'total'),'[]'::jsonb)
 INTO v_total,v_groups;
 RETURN jsonb_build_object('version',1,'dashboardId',p_dashboard_id,'versionId',p_versao_id,'blockId',p_bloco_id,
 'metric',v_metric,'dimension',v_dim,'start',v_cfg->>'start','end',v_cfg->>'end',
 'consultedAt',v_now,'checkpoint',v_inc,'total',v_total,'groups',v_groups);
END
$fn$;
ALTER FUNCTION dashboard_private.drchat_indicador_operacional(uuid,uuid,text) OWNER TO drchat_operational_reader;
CREATE FUNCTION public.dashboard_drchat_indicador_operacional(p_dashboard_id uuid,p_versao_id uuid,p_bloco_id text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$
 SELECT dashboard_private.drchat_indicador_operacional(p_dashboard_id,p_versao_id,p_bloco_id);
$fn$;
REVOKE ALL ON FUNCTION dashboard_private.drchat_indicador_operacional(uuid,uuid,text),public.dashboard_drchat_indicador_operacional(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
DO $check$
DECLARE r oid; t regclass;
BEGIN
 SELECT oid INTO r FROM pg_roles WHERE rolname='drchat_operational_reader';
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=r OR member=r)
 OR EXISTS(SELECT 1 FROM pg_roles WHERE oid=r AND (rolcanlogin OR rolsuper OR rolbypassrls OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication))
 OR EXISTS(SELECT 1 FROM pg_namespace WHERE nspname IN ('drchat','dashboard_catalog','dashboard_private','public','auth') AND has_schema_privilege(r,oid,'CREATE'))
 THEN RAISE EXCEPTION 'Papel operacional privilegiado'; END IF;
 FOREACH t IN ARRAY ARRAY['drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass,'auth.users'::regclass,'dashboard_catalog.versoes_publicadas'::regclass,'dashboard_catalog.permissoes_dashboard_personalizado'::regclass] LOOP
  IF has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
  OR has_any_column_privilege(r,t,'INSERT,UPDATE,REFERENCES')
  THEN RAISE EXCEPTION 'Grant amplo inesperado: %',t; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_attribute a WHERE a.attnum>0 AND NOT a.attisdropped
 AND a.attrelid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass,'auth.users'::regclass,'dashboard_catalog.versoes_publicadas'::regclass,'dashboard_catalog.permissoes_dashboard_personalizado'::regclass)
 AND has_column_privilege(r,a.attrelid,a.attnum,'SELECT')
 AND NOT CASE a.attrelid WHEN 'drchat.conversas'::regclass THEN a.attname IN ('company_id','status','created_at','synced_at','channel_platform','origin')
 WHEN 'drchat.equipes'::regclass THEN a.attname='company_id'
 WHEN 'drchat.sync_state'::regclass THEN a.attname IN ('stream','checkpoint_at') ELSE false END)
 THEN RAISE EXCEPTION 'Coluna indevida'; END IF;
END
$check$;
-- Sem grant de cliente ate a etapa de ativacao. Nao aplicar em producao.

-- Origem: docs/sql/drchat_fase8d1_primeira_publicacao_PROPOSTA.sql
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

-- Origem: docs/sql/drchat_fase8d2_acl_PROPOSTA.sql
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF to_regprocedure('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)') IS NULL
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='dashboard_catalog.permissoes_dashboard_personalizado'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION 'Fundacao de publicacao ausente'; END IF;
END
$guard$;
CREATE FUNCTION dashboard_catalog.drchat_acl_ler(p_dashboard_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE v_user uuid:=auth.uid();v_revision bigint;v_rows jsonb;
BEGIN
 IF v_user IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=v_user AND raw_app_meta_data->>'dashboard_role'='admin')
 THEN RAISE EXCEPTION 'Somente admin' USING ERRCODE='42501'; END IF;
 SELECT d.revisao_permissoes INTO v_revision FROM dashboard_catalog.dashboards d
 JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
 WHERE d.id=p_dashboard_id AND d.codigo IS NULL AND d.estado IN ('publicado','despublicado')
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas');
 IF NOT FOUND THEN RAISE EXCEPTION 'Dashboard indisponivel' USING ERRCODE='P0002'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'email',email,'manager',manager,'granted',granted) ORDER BY email NULLS LAST,id),'[]'::jsonb) INTO v_rows
 FROM (
  SELECT u.id,u.email,coalesce(u.raw_app_meta_data->>'dashboard_role'='manager',false) manager,a.usuario_id IS NOT NULL granted
  FROM auth.users u LEFT JOIN dashboard_catalog.permissoes_dashboard_personalizado a ON a.usuario_id=u.id AND a.dashboard_id=p_dashboard_id
  WHERE u.raw_app_meta_data->>'dashboard_role'='manager' OR a.usuario_id IS NOT NULL
  LIMIT 201
 ) s;
 IF jsonb_array_length(v_rows)>200 THEN RAISE EXCEPTION 'Diretorio exige paginacao' USING ERRCODE='55000'; END IF;
 RETURN jsonb_build_object('revision',v_revision,'users',v_rows);
END
$fn$;

CREATE FUNCTION dashboard_catalog.drchat_acl_alterar(p_dashboard_id uuid,p_usuario_id uuid,p_conceder boolean,p_revisao_permissoes bigint)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE v_user uuid:=auth.uid();v_dashboard dashboard_catalog.dashboards%ROWTYPE;v_rows bigint;v_revision bigint;
BEGIN
 IF v_user IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=v_user AND raw_app_meta_data->>'dashboard_role'='admin')
 THEN RAISE EXCEPTION 'Somente admin' USING ERRCODE='42501'; END IF;
 IF p_dashboard_id IS NULL OR p_usuario_id IS NULL OR p_conceder IS NULL OR p_revisao_permissoes IS NULL OR p_revisao_permissoes<0
 THEN RAISE EXCEPTION 'Parametros invalidos' USING ERRCODE='22023'; END IF;
 SELECT d.* INTO v_dashboard FROM dashboard_catalog.dashboards d WHERE d.id=p_dashboard_id FOR UPDATE;
 IF NOT FOUND OR v_dashboard.codigo IS NOT NULL OR v_dashboard.estado NOT IN ('publicado','despublicado')
 OR NOT EXISTS(SELECT 1 FROM dashboard_catalog.versoes_publicadas v WHERE v.dashboard_id=p_dashboard_id AND v.id=v_dashboard.versao_ativa_id
  AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas'))
 THEN RAISE EXCEPTION 'Dashboard indisponivel' USING ERRCODE='P0002'; END IF;
 IF v_dashboard.revisao_permissoes<>p_revisao_permissoes THEN RAISE EXCEPTION 'Revisao de permissoes conflitante' USING ERRCODE='40001'; END IF;
 IF p_conceder THEN
  IF v_dashboard.estado<>'publicado' OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=p_usuario_id AND raw_app_meta_data->>'dashboard_role'='manager')
  THEN RAISE EXCEPTION 'Gestor atual ou dashboard publicado obrigatorio' USING ERRCODE='22023'; END IF;
  INSERT INTO dashboard_catalog.permissoes_dashboard_personalizado(dashboard_id,usuario_id,concedido_por)
  VALUES(p_dashboard_id,p_usuario_id,v_user) ON CONFLICT(dashboard_id,usuario_id) DO NOTHING;
 ELSE
  -- Revogacao permitida mesmo apos despublicar ou alterar o papel do usuario.
  DELETE FROM dashboard_catalog.permissoes_dashboard_personalizado WHERE dashboard_id=p_dashboard_id AND usuario_id=p_usuario_id;
 END IF;
 GET DIAGNOSTICS v_rows=ROW_COUNT;
 IF v_rows=0 THEN RETURN v_dashboard.revisao_permissoes; END IF;
 UPDATE dashboard_catalog.dashboards SET revisao_permissoes=revisao_permissoes+1,atualizado_em=clock_timestamp() WHERE id=p_dashboard_id RETURNING revisao_permissoes INTO v_revision;
 INSERT INTO dashboard_catalog.auditoria(operador_id,acao,tipo_objeto,objeto_id,contexto)
 VALUES(v_user,CASE WHEN p_conceder THEN 'drchat_conceder_acesso' ELSE 'drchat_revogar_acesso' END,'dashboard',p_dashboard_id,
 jsonb_build_object('usuario_id',p_usuario_id,'revisao_permissoes',v_revision));
 RETURN v_revision;
END
$fn$;

CREATE FUNCTION public.dashboard_drchat_acl_ler(p_dashboard_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_acl_ler(p_dashboard_id); $fn$;
CREATE FUNCTION public.dashboard_drchat_acl_alterar(p_dashboard_id uuid,p_usuario_id uuid,p_conceder boolean,p_revisao_permissoes bigint)
RETURNS bigint LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_acl_alterar(p_dashboard_id,p_usuario_id,p_conceder,p_revisao_permissoes); $fn$;
REVOKE ALL ON FUNCTION dashboard_catalog.drchat_acl_ler(uuid),dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint),
 public.dashboard_drchat_acl_ler(uuid),public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
-- Origem: docs/sql/drchat_fase8e1_catalogo_PROPOSTA.sql
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE FUNCTION dashboard_catalog.drchat_listar_monitoramentos()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE v_user uuid:=auth.uid(); v_role text; v_rows jsonb;
BEGIN
 IF v_user IS NULL THEN RAISE EXCEPTION 'Sessao obrigatoria' USING ERRCODE='42501'; END IF;
 SELECT raw_app_meta_data->>'dashboard_role' INTO v_role FROM auth.users WHERE id=v_user;
 IF v_role IS NULL OR v_role NOT IN ('admin','manager') THEN RAISE EXCEPTION 'Perfil nao autorizado' USING ERRCODE='42501'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nome',nome,'topicSlug',slug,'topicName',topic_name,'position',posicao)
  ORDER BY topic_position,slug,posicao,id),'[]'::jsonb) INTO v_rows
 FROM (
  SELECT d.id,d.nome,t.slug,t.nome topic_name,t.posicao topic_position,td.posicao
  FROM dashboard_catalog.dashboards d
  JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
  JOIN dashboard_catalog.topico_dashboards td ON td.dashboard_id=d.id
  JOIN dashboard_catalog.topicos t ON t.id=td.topico_id
  WHERE d.codigo IS NULL AND d.estado='publicado' AND d.primeira_publicacao_em IS NOT NULL
  AND (v_role='admin' OR EXISTS(SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado a WHERE a.dashboard_id=d.id AND a.usuario_id=v_user))
  AND jsonb_array_length(v.blocos)>0
  AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas')
  ORDER BY t.posicao,t.slug,td.posicao,d.id LIMIT 501
 ) s;
 IF jsonb_array_length(v_rows)>500 THEN RAISE EXCEPTION 'Catalogo exige paginacao' USING ERRCODE='55000'; END IF;
 RETURN v_rows;
END
$fn$;
CREATE FUNCTION public.dashboard_drchat_listar_monitoramentos()
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_listar_monitoramentos(); $fn$;
REVOKE ALL ON FUNCTION dashboard_catalog.drchat_listar_monitoramentos(),public.dashboard_drchat_listar_monitoramentos()
 FROM PUBLIC,anon,authenticated,service_role;
DO $final_guard$
DECLARE f regprocedure;
BEGIN
 IF EXISTS(SELECT 1 FROM dashboard_catalog.renderizadores_publicacao_homologados)
 THEN RAISE EXCEPTION 'Allowlist deve permanecer vazia'; END IF;
 FOREACH f IN ARRAY ARRAY[
 'dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)'::regprocedure,
 'dashboard_private.drchat_indicador_operacional(uuid,uuid,text)'::regprocedure,
 'public.dashboard_drchat_indicador_operacional(uuid,uuid,text)'::regprocedure,
 'dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)'::regprocedure,
 'public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)'::regprocedure,
 'dashboard_catalog.drchat_acl_ler(uuid)'::regprocedure,
 'dashboard_catalog.drchat_acl_alterar(uuid,uuid,boolean,bigint)'::regprocedure,
 'public.dashboard_drchat_acl_ler(uuid)'::regprocedure,
 'public.dashboard_drchat_acl_alterar(uuid,uuid,boolean,bigint)'::regprocedure,
 'dashboard_catalog.drchat_listar_monitoramentos()'::regprocedure,
 'public.dashboard_drchat_listar_monitoramentos()'::regprocedure
 ] LOOP
  IF has_function_privilege('anon',f,'EXECUTE') OR has_function_privilege('authenticated',f,'EXECUTE')
  OR has_function_privilege('service_role',f,'EXECUTE')
  OR EXISTS(SELECT 1 FROM pg_proc p,LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=f AND a.grantee=0 AND a.privilege_type='EXECUTE')
  THEN RAISE EXCEPTION 'Funcao operacional nasceu exposta: %',f; END IF;
 END LOOP;
END
$final_guard$;
NOTIFY pgrst,'reload schema';
COMMIT;
SELECT 'DRCHAT_PUBLICACAO_INSTALADA_FECHADA' AS resultado;
