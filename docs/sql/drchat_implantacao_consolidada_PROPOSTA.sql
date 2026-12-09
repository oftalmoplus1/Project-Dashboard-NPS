-- INSTALACAO CONSOLIDADA DRCHAT: NAO EXECUTAR ATE CI APROVADO, BACKUP E APP COMPATIVEL COM FLAGS FALSE.
-- Executar inteiro em uma sessao no Supabase self-hosted correto. Nao inclui publicacao.
-- Corpos provenientes das propostas V3 e equipes ja testadas; transacao compartilhada.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
-- Guardas de implantacao: nenhum dado de layout ou permissao de publicacao alterado.
LOCK TABLE dashboard_catalog.editor_layout_rascunhos IN SHARE ROW EXCLUSIVE MODE;
DO $deploy_before$
DECLARE r oid; t regclass; f regprocedure;
BEGIN
 IF EXISTS(SELECT 1 FROM dashboard_catalog.editor_layout_rascunhos l
  WHERE jsonb_path_exists(l.blocos,'$[*] ? (@.source == "drchat_conversas" || exists (@.drchatConfig))'))
 THEN RAISE EXCEPTION 'Ja existem rascunhos V3; nao executar a primeira instalacao'; END IF;
 IF to_regprocedure('dashboard_private.drchat_equipes_administrativas()') IS NOT NULL
 OR to_regprocedure('public.dashboard_drchat_equipes_administrativas()') IS NOT NULL
 THEN RAISE EXCEPTION 'Catalogo de equipes ja existe; revisar instalacao anterior'; END IF;
 IF to_regprocedure('dashboard_catalog.publicar_primeira_versao(uuid,bigint,bigint)') IS NOT NULL
 OR to_regprocedure('public.dashboard_editor_publicar_primeira_versao(uuid,bigint,bigint)') IS NOT NULL
 THEN RAISE EXCEPTION 'Pipeline de publicacao mudou; revisar antes de instalar'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='dashboard_catalog.editor_layout_rascunhos'::regclass AND relrowsecurity)
 OR has_table_privilege('authenticated','dashboard_catalog.editor_layout_rascunhos','SELECT,INSERT,UPDATE,DELETE')
 OR has_table_privilege('anon','dashboard_catalog.editor_layout_rascunhos','SELECT,INSERT,UPDATE,DELETE')
 OR has_any_column_privilege('authenticated','dashboard_catalog.editor_layout_rascunhos','SELECT,INSERT,UPDATE')
 OR has_any_column_privilege('anon','dashboard_catalog.editor_layout_rascunhos','SELECT,INSERT,UPDATE')
 THEN RAISE EXCEPTION 'Permissoes de rascunho divergentes'; END IF;
 FOREACH f IN ARRAY ARRAY['dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure,
  'public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure] LOOP
  IF NOT has_function_privilege('authenticated',f,'EXECUTE')
   OR has_function_privilege('anon',f,'EXECUTE')
   OR EXISTS(SELECT 1 FROM pg_proc p,LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x
    WHERE p.oid=f AND x.grantee=0 AND x.privilege_type='EXECUTE')
  THEN RAISE EXCEPTION 'Grants de salvamento divergentes'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure
  AND NOT p.prosecdef AND p.proconfig @> ARRAY['search_path=""'])
 THEN RAISE EXCEPTION 'Wrapper de salvamento divergente'; END IF;
 SELECT oid INTO r FROM pg_roles WHERE rolname='drchat_dashboard_reader';
 IF r IS NULL OR EXISTS(SELECT 1 FROM pg_namespace WHERE nspname IN ('auth','drchat','dashboard_private','public') AND has_schema_privilege(r,oid,'CREATE'))
 THEN RAISE EXCEPTION 'Papel leitor ausente ou com CREATE'; END IF;
 FOREACH t IN ARRAY ARRAY['auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=t AND relrowsecurity)
  OR has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
  OR has_any_column_privilege(r,t,'INSERT,UPDATE,REFERENCES')
  THEN RAISE EXCEPTION 'RLS ou grants de leitura divergentes'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM pg_attribute a WHERE a.attnum>0 AND NOT a.attisdropped AND a.attrelid IN
 ('auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND has_column_privilege(r,a.attrelid,a.attnum,'SELECT'))<>18
 OR EXISTS(SELECT 1 FROM pg_attribute a WHERE a.attnum>0 AND NOT a.attisdropped
 AND a.attrelid IN ('auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND has_column_privilege(r,a.attrelid,a.attnum,'SELECT')
 AND NOT CASE a.attrelid
 WHEN 'auth.users'::regclass THEN a.attname IN ('id','raw_app_meta_data')
 WHEN 'drchat.conversas'::regclass THEN a.attname IN ('id','company_id','status','created_at','synced_at','department_id','channel_platform','origin','time_wait','time_service','first_response_at')
 WHEN 'drchat.equipes'::regclass THEN a.attname IN ('id','company_id','name')
 WHEN 'drchat.sync_state'::regclass THEN a.attname IN ('stream','checkpoint_at') ELSE false END)
 THEN RAISE EXCEPTION 'Colunas do leitor divergentes'; END IF;
 PERFORM set_config('drchat_deploy.layout_fingerprint',(SELECT md5(coalesce(string_agg(md5(to_jsonb(l)::text),',' ORDER BY l.dashboard_id),'')) FROM dashboard_catalog.editor_layout_rascunhos l),true);
 PERFORM set_config('drchat_deploy.save_identity',(SELECT jsonb_build_array(proowner,proacl,prosecdef,proconfig)::text FROM pg_proc WHERE oid='dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure),true);
END
$deploy_before$;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $v3_preflight$
BEGIN
 IF pg_catalog.to_regprocedure('dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)') IS NULL
 OR pg_catalog.to_regprocedure('public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)') IS NULL
 OR pg_catalog.to_regclass('dashboard_catalog.editor_layout_rascunhos') IS NULL THEN
  RAISE EXCEPTION 'Fase 3B ausente; interrompendo upgrade V2';
 END IF;
 IF current_setting('server_encoding')<>'UTF8' OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)') AND prosecdef AND proconfig @> ARRAY['search_path=""'] AND md5(replace(prosrc,E'\r\n',E'\n'))='b28b60a50138eef14d47c992584c96d0') THEN
  RAISE EXCEPTION 'Corpo V2 ou encoding divergente; nao substituir';
 END IF;
 IF NOT pg_catalog.has_function_privilege('authenticated',
     'public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)','EXECUTE')
 OR pg_catalog.has_function_privilege('anon',
     'public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)','EXECUTE') THEN
  RAISE EXCEPTION 'Grants divergentes; revisar antes do upgrade V2';
 END IF;
END
$v3_preflight$;

CREATE OR REPLACE FUNCTION dashboard_catalog.editor_layout_salvar(
 p_dashboard_id uuid, p_revisao_esperada bigint, p_blocos jsonb
)
RETURNS TABLE (revisao bigint, blocos jsonb)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
 v_user uuid := auth.uid();
 v_role text;
 v_dashboard uuid;
 v_current bigint := 0;
 v_next bigint;
 v_item jsonb;
 v_old jsonb;
 v_frames jsonb := '[]'::jsonb;
 v_ids text[] := ARRAY[]::text[];
 v_id text;
 v_kind text;
 v_source text;
 v_metric text;
 v_x int;
 v_y int;
 v_w int;
 v_h int;
 v_name text;
 v_key text;
 v_cfg jsonb;
 v_selection jsonb;
 v_queue_item jsonb;
 v_queue_ids bigint[];
 v_queue_id bigint;
 v_range jsonb;
 v_start date;
 v_end date;
 v_team_ids text[];
 v_team_item jsonb;
 v_team text;
 v_char text;
 v_i int;
 v_code int;
 v_utf16 int;
 v_url_size int;
 v_trim_codes int[] := ARRAY[9,10,11,12,13,32,160,5760,8192,8193,8194,8195,8196,8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288,65279];
BEGIN
 IF v_user IS NULL THEN
  RAISE EXCEPTION 'Sessao obrigatoria' USING ERRCODE = '42501';
 END IF;
 SELECT u.raw_app_meta_data->>'dashboard_role' INTO v_role
 FROM auth.users u WHERE u.id = v_user;
 IF v_role IS DISTINCT FROM 'admin' THEN
  RAISE EXCEPTION 'Somente admin' USING ERRCODE = '42501';
 END IF;
 IF p_revisao_esperada IS NULL OR p_revisao_esperada < 0 OR
    p_blocos IS NULL OR pg_catalog.jsonb_typeof(p_blocos) <> 'array' OR
    pg_catalog.jsonb_array_length(p_blocos) > 40 OR
    pg_catalog.octet_length(p_blocos::text) > 131072 THEN
  RAISE EXCEPTION 'Layout ou revisao invalido' USING ERRCODE = '22023';
 END IF;

 -- Defende o banco mesmo se a aplicacao for contornada.
 FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(p_blocos)
 LOOP
  IF pg_catalog.jsonb_typeof(v_item) IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Componente invalido' USING ERRCODE = '22023';
  END IF;
  IF NOT (v_item ?& ARRAY['id','kind','title','x','y','w','h','source','metric','chartOrientation','text']) OR
     (SELECT COUNT(*) FROM pg_catalog.jsonb_object_keys(v_item)) NOT IN (11,12) OR
     EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_object_keys(v_item) AS k
      WHERE k NOT IN ('id','kind','title','x','y','w','h',
       'source','metric','chartOrientation','text','queueConfig','drchatConfig')
     ) OR (
      ((v_item ? 'queueConfig') OR (v_item ? 'drchatConfig')) AND
      (SELECT COUNT(*) FROM pg_catalog.jsonb_object_keys(v_item)) <> 12
     ) THEN
   RAISE EXCEPTION 'Campos nao permitidos' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.jsonb_typeof(v_item->'id') IS DISTINCT FROM 'string' OR
     pg_catalog.jsonb_typeof(v_item->'kind') IS DISTINCT FROM 'string' OR
     pg_catalog.jsonb_typeof(v_item->'title') IS DISTINCT FROM 'string' OR
     pg_catalog.jsonb_typeof(v_item->'metric') IS DISTINCT FROM 'string' OR
     pg_catalog.jsonb_typeof(v_item->'chartOrientation') IS DISTINCT FROM 'string' OR
     pg_catalog.jsonb_typeof(v_item->'text') IS DISTINCT FROM 'string' THEN
   RAISE EXCEPTION 'Tipos nao permitidos' USING ERRCODE = '22023';
  END IF;
  v_id := v_item->>'id';
  v_kind := v_item->>'kind';
  v_name := v_item->>'title';
  v_source := v_item->>'source';
  v_metric := v_item->>'metric';
  IF v_id !~ '^[a-zA-Z0-9_-]{1,64}$' OR v_id = ANY(v_ids)
   OR v_kind NOT IN ('kpi','line','bar','area','pie','donut','table','text')
   OR pg_catalog.char_length(v_name) > 80 OR
   pg_catalog.char_length(v_item->>'text') > 2000 OR
   v_item->>'chartOrientation' NOT IN ('vertical','horizontal') OR
   pg_catalog.jsonb_typeof(v_item->'source') NOT IN ('null','string') OR
   (v_source IS NOT NULL AND v_source NOT IN ('listar_filas','relatorio_chamadas','drchat_conversas')) OR
   (v_source IS NULL AND v_metric <> '') OR
   (v_source = 'listar_filas' AND v_metric NOT IN (
     '', 'received','answered','abandoned','waiting_calls','abandon_less_30s',
     'abandon_more_30s','tma','tme')) OR
   (v_source = 'relatorio_chamadas' AND v_metric NOT IN ('','quantidade_chamadas')) OR
   (v_kind = 'text' AND (v_source IS NOT NULL OR v_metric <> '')) THEN
   RAISE EXCEPTION 'Componente nao permitido' USING ERRCODE = '22023';
  END IF;
  -- V3: only explicit DrChat configuration, no operational query.
  IF (v_source = 'drchat_conversas') IS TRUE THEN
   IF NOT (v_item ? 'drchatConfig') OR v_item ? 'queueConfig'
      OR v_kind NOT IN ('kpi','table','bar')
      OR v_metric NOT IN ('iniciadas','concluidas','pendentes','em_andamento','outras',
       'taxa_conclusao_pct','tme_media_seg','tma_media_seg','resposta_media_seg') THEN
    RAISE EXCEPTION 'Componente DrChat invalido' USING ERRCODE='22023';
   END IF;
   v_cfg := v_item->'drchatConfig';
   IF jsonb_typeof(v_cfg) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Configuracao DrChat invalida' USING ERRCODE='22023';
   END IF;
   IF NOT (v_cfg ?& ARRAY['version','range','selection','dimension'])
      OR (SELECT count(*) FROM jsonb_object_keys(v_cfg)) <> (CASE WHEN v_kind='kpi' THEN 4 ELSE 7 END)
      OR EXISTS (SELECT 1 FROM jsonb_object_keys(v_cfg) k
        WHERE k NOT IN ('version','range','selection','dimension','sortBy','direction','limit'))
      OR v_cfg->'version' IS DISTINCT FROM '1'::jsonb
      OR jsonb_typeof(v_cfg->'dimension') IS DISTINCT FROM 'string'
      OR (v_kind='kpi' AND v_cfg->>'dimension' IS DISTINCT FROM 'total')
      OR (v_kind<>'kpi' AND (NOT(v_cfg ?& ARRAY['sortBy','direction','limit'])
       OR coalesce(v_cfg->>'dimension','') NOT IN ('equipe','plataforma','origem')
       OR coalesce(v_cfg->>'sortBy','') NOT IN ('name','metric')
       OR coalesce(v_cfg->>'direction','') NOT IN ('asc','desc')
       OR coalesce(v_cfg->'limit' IN ('5'::jsonb,'10'::jsonb,'20'::jsonb,'"all"'::jsonb),false) IS NOT TRUE)) THEN
    RAISE EXCEPTION 'Campos DrChat invalidos' USING ERRCODE='22023';
   END IF;
   v_range := v_cfg->'range';
   IF jsonb_typeof(v_range) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Periodo DrChat invalido' USING ERRCODE='22023';
   END IF;
   IF (SELECT count(*) FROM jsonb_object_keys(v_range))<>2
      OR NOT(v_range ?& ARRAY['start','end'])
      OR jsonb_typeof(v_range->'start') IS DISTINCT FROM 'string'
      OR jsonb_typeof(v_range->'end') IS DISTINCT FROM 'string'
      OR coalesce(v_range->>'start','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      OR coalesce(v_range->>'end','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
    RAISE EXCEPTION 'Periodo DrChat invalido' USING ERRCODE='22023';
   END IF;
   BEGIN
    v_start := (v_range->>'start')::date;
    v_end := (v_range->>'end')::date;
   EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN
    RAISE EXCEPTION 'Data DrChat invalida' USING ERRCODE='22023';
   END;
   IF v_start < date '2026-05-26' OR v_end < v_start OR v_end-v_start>365
      OR v_end >= (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date THEN
    RAISE EXCEPTION 'Periodo DrChat fora do limite' USING ERRCODE='22023';
   END IF;
   v_selection := v_cfg->'selection';
   IF jsonb_typeof(v_selection) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Selecao DrChat invalida' USING ERRCODE='22023';
   END IF;
   IF v_selection->>'mode'='all' THEN
    IF (SELECT count(*) FROM jsonb_object_keys(v_selection))<>1 THEN
     RAISE EXCEPTION 'Selecao todas invalida' USING ERRCODE='22023';
    END IF;
   ELSIF v_selection->>'mode'='selected' THEN
    IF (SELECT count(*) FROM jsonb_object_keys(v_selection))<>2
       OR NOT(v_selection ?& ARRAY['mode','ids'])
       OR jsonb_typeof(v_selection->'ids') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'Selecao equipes invalida' USING ERRCODE='22023';
    END IF;
    IF jsonb_array_length(v_selection->'ids') NOT BETWEEN 1 AND 100 THEN
     RAISE EXCEPTION 'Quantidade equipes invalida' USING ERRCODE='22023';
    END IF;
    v_team_ids := ARRAY[]::text[];
    v_url_size := length('start='||(v_range->>'start')||'&end='||(v_range->>'end')||'&dimension='||(v_cfg->>'dimension'));
    FOR v_team_item IN SELECT value FROM jsonb_array_elements(v_selection->'ids') LOOP
     IF jsonb_typeof(v_team_item) IS DISTINCT FROM 'string' THEN
      RAISE EXCEPTION 'ID equipe invalido' USING ERRCODE='22023';
     END IF;
     v_team := v_team_item #>> '{}';
     IF v_team='' OR ascii(left(v_team,1))=ANY(v_trim_codes) OR ascii(right(v_team,1))=ANY(v_trim_codes)
       OR v_team COLLATE "C"=ANY(v_team_ids) THEN
      RAISE EXCEPTION 'ID equipe vazio ou duplicado' USING ERRCODE='22023';
     END IF;
     v_utf16 := 0; v_url_size := v_url_size+6;
     FOR v_i IN 1..char_length(v_team) LOOP
      v_char := substr(v_team,v_i,1);
      v_code := ascii(v_char);
      IF v_code<32 OR v_code=127 THEN
       RAISE EXCEPTION 'ID equipe com controle' USING ERRCODE='22023';
      END IF;
      v_utf16 := v_utf16 + CASE WHEN v_code>65535 THEN 2 ELSE 1 END;
      v_url_size := v_url_size + CASE WHEN v_char COLLATE "C" ~ '^[a-zA-Z0-9*_. -]$' THEN 1 ELSE 3*octet_length(v_char) END;
     END LOOP;
     IF v_utf16>128 OR v_url_size>16000 THEN
      RAISE EXCEPTION 'ID ou consulta DrChat excede limite' USING ERRCODE='22023';
     END IF;
     v_team_ids := array_append(v_team_ids,v_team);
    END LOOP;
   ELSE
    RAISE EXCEPTION 'Modo equipes invalido' USING ERRCODE='22023';
   END IF;
  ELSIF v_item ? 'drchatConfig' THEN
   RAISE EXCEPTION 'Configuracao DrChat fora da fonte' USING ERRCODE='22023';
  END IF;
  -- V2 field is optional for legacy blocks; never accepted for nonqueue widgets.
  IF v_item ? 'queueConfig' THEN
   v_cfg := v_item->'queueConfig';
   IF v_source IS DISTINCT FROM 'listar_filas'
    OR v_kind NOT IN ('kpi','table','bar')
    OR pg_catalog.jsonb_typeof(v_cfg) IS DISTINCT FROM 'object'
    OR (SELECT COUNT(*) FROM pg_catalog.jsonb_object_keys(v_cfg)) <> 4
    OR EXISTS (
     SELECT 1 FROM pg_catalog.jsonb_object_keys(v_cfg) AS k
     WHERE k NOT IN ('selection','sortBy','direction','limit')
    )
    OR v_cfg->>'sortBy' NOT IN ('name','received','answered','abandoned','answerRate')
    OR v_cfg->>'direction' NOT IN ('asc','desc')
    OR (
     NOT (
      (pg_catalog.jsonb_typeof(v_cfg->'limit')='number'
        AND v_cfg->>'limit' IN ('5','10','20'))
       OR
      (pg_catalog.jsonb_typeof(v_cfg->'limit')='string'
        AND v_cfg->>'limit'='all')
     )
    )
    OR pg_catalog.jsonb_typeof(v_cfg->'selection') IS DISTINCT FROM 'object'
   THEN
    RAISE EXCEPTION 'Configuracao de filas invalida'
     USING ERRCODE='22023';
   END IF;
   v_selection := v_cfg->'selection';
   IF v_selection->>'mode'='all' THEN
    IF (SELECT COUNT(*) FROM pg_catalog.jsonb_object_keys(v_selection)) <> 1
     OR EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_object_keys(v_selection) AS k
      WHERE k <> 'mode'
     ) THEN
     RAISE EXCEPTION 'Filtro de todas as filas invalido'
      USING ERRCODE='22023';
    END IF;
   ELSIF v_selection->>'mode'='selected' THEN
    IF (SELECT COUNT(*) FROM pg_catalog.jsonb_object_keys(v_selection)) <> 2
     OR EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_object_keys(v_selection) AS k
      WHERE k NOT IN ('mode','ids')
     )
     OR pg_catalog.jsonb_typeof(v_selection->'ids') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_array_length(v_selection->'ids') NOT BETWEEN 1 AND 200
    THEN
     RAISE EXCEPTION 'Filtro de filas selecionadas invalido'
      USING ERRCODE='22023';
    END IF;
    v_queue_ids := ARRAY[]::bigint[];
    FOR v_queue_item IN
     SELECT value FROM pg_catalog.jsonb_array_elements(v_selection->'ids')
    LOOP
     IF pg_catalog.jsonb_typeof(v_queue_item) IS DISTINCT FROM 'number'
      OR v_queue_item::text !~ '^[1-9][0-9]{0,9}$' THEN
      RAISE EXCEPTION 'ID de fila invalido' USING ERRCODE='22023';
     END IF;
     v_queue_id := (v_queue_item::text)::bigint;
     IF v_queue_id>2147483647 OR v_queue_id=ANY(v_queue_ids) THEN
      RAISE EXCEPTION 'ID de fila duplicado ou fora de faixa'
       USING ERRCODE='22023';
     END IF;
     v_queue_ids := pg_catalog.array_append(v_queue_ids,v_queue_id);
    END LOOP;
   ELSE
    RAISE EXCEPTION 'Modo de selecao de filas invalido'
     USING ERRCODE='22023';
   END IF;
  END IF;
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

 -- Lock do dashboard serializa escritas, inclusive se nao houver linha de layout.
 SELECT d.id INTO v_dashboard FROM dashboard_catalog.dashboards d
 WHERE d.id = p_dashboard_id AND d.estado = 'rascunho'
   AND d.codigo IS NULL AND d.publicado_em IS NULL
 FOR UPDATE;
 IF v_dashboard IS NULL THEN
  RAISE EXCEPTION 'Rascunho nao localizado' USING ERRCODE = 'P0002';
 END IF;
 SELECT l.revisao INTO v_current FROM dashboard_catalog.editor_layout_rascunhos l
 WHERE l.dashboard_id = p_dashboard_id;
 v_current := COALESCE(v_current, 0);
 IF v_current <> p_revisao_esperada THEN
  RAISE EXCEPTION 'Revisao modificada em outra sessao'
   USING ERRCODE = '40001';
 END IF;
 IF v_current >= 9223372036854775806::bigint THEN
  RAISE EXCEPTION 'Limite de revisoes atingido' USING ERRCODE = '22023';
 END IF;
 v_next := v_current + 1;
 INSERT INTO dashboard_catalog.editor_layout_rascunhos AS l
  (dashboard_id,blocos,revisao,atualizado_por,atualizado_em)
 VALUES (p_dashboard_id,p_blocos,v_next,v_user,pg_catalog.clock_timestamp())
 ON CONFLICT (dashboard_id) DO UPDATE SET
  blocos = excluded.blocos,
  revisao = excluded.revisao,
  atualizado_por = excluded.atualizado_por,
  atualizado_em = excluded.atualizado_em;

 INSERT INTO dashboard_catalog.auditoria
  (operador_id,acao,tipo_objeto,objeto_id,contexto)
 VALUES (v_user,'salvar_layout_rascunho','dashboard',p_dashboard_id,
  pg_catalog.jsonb_build_object('revisao',v_next,
   'quantidade_blocos',pg_catalog.jsonb_array_length(p_blocos)));
 RETURN QUERY SELECT v_next, p_blocos;
END;
$$;

SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles r WHERE rolname='drchat_dashboard_reader'
   AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcanlogin AND NOT rolinherit
   AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication
   AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.roleid=r.oid OR m.member=r.oid))
 OR NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_roles r ON r.oid=p.proowner
   WHERE p.oid=to_regprocedure('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])')
   AND r.rolname='drchat_dashboard_reader' AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""'])
 OR (SELECT count(*) FROM pg_class WHERE oid IN ('auth.users'::regclass,'drchat.equipes'::regclass,'drchat.conversas'::regclass) AND relrowsecurity)<>3
 THEN RAISE EXCEPTION 'Menor privilegio 7C.4 nao confirmado'; END IF;
END
$guard$;
CREATE FUNCTION dashboard_private.drchat_equipes_administrativas()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE
 v_uid uuid:=auth.uid();
 v_empresa text;
 v_empresas bigint;
 v_total bigint;
 v_resultado jsonb;
BEGIN
 IF v_uid IS NULL OR NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=v_uid
   AND u.raw_app_meta_data->>'dashboard_role'='admin') THEN
  RAISE EXCEPTION 'Acesso negado' USING ERRCODE='42501';
 END IF;
 SELECT count(*),min(q.company_id) INTO v_empresas,v_empresa
 FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) q;
 IF v_empresas<>1 OR v_empresa IS NULL OR btrim(v_empresa)='' THEN
  RAISE EXCEPTION 'Escopo empresarial nao homologado' USING ERRCODE='42501';
 END IF;
 SELECT count(*),coalesce(jsonb_agg(jsonb_build_object('id',e.id,'nome',e.name) ORDER BY e.id),'[]'::jsonb)
 INTO v_total,v_resultado FROM drchat.equipes e WHERE e.company_id=v_empresa;
 IF v_total>1000 OR EXISTS(SELECT 1 FROM drchat.equipes e WHERE e.company_id=v_empresa AND
 (e.id IS NULL OR btrim(e.id)='' OR length(e.id)>128 OR e.id~'[[:cntrl:]]'
  OR e.name IS NULL OR btrim(e.name)='' OR length(e.name)>256 OR e.name~'[[:cntrl:]]')) THEN
  RAISE EXCEPTION 'Catalogo de equipes inconsistente' USING ERRCODE='22023';
 END IF;
 RETURN v_resultado;
END
$fn$;
ALTER FUNCTION dashboard_private.drchat_equipes_administrativas() OWNER TO drchat_dashboard_reader;
CREATE FUNCTION public.dashboard_drchat_equipes_administrativas()
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$
 SELECT dashboard_private.drchat_equipes_administrativas();
$fn$;
REVOKE ALL ON FUNCTION dashboard_private.drchat_equipes_administrativas() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.dashboard_drchat_equipes_administrativas() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION dashboard_private.drchat_equipes_administrativas() TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_drchat_equipes_administrativas() TO authenticated;

DO $deploy_after$
DECLARE f regprocedure;
BEGIN
 IF current_setting('drchat_deploy.layout_fingerprint') IS DISTINCT FROM
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(l)::text),',' ORDER BY l.dashboard_id),'')) FROM dashboard_catalog.editor_layout_rascunhos l)
 OR current_setting('drchat_deploy.save_identity') IS DISTINCT FROM
 (SELECT jsonb_build_array(proowner,proacl,prosecdef,proconfig)::text FROM pg_proc WHERE oid='dashboard_catalog.editor_layout_salvar(uuid,bigint,jsonb)'::regprocedure)
 THEN RAISE EXCEPTION 'Integridade dos rascunhos ou da funcao de gravacao alterada'; END IF;
 FOREACH f IN ARRAY ARRAY['dashboard_private.drchat_equipes_administrativas()'::regprocedure,
 'public.dashboard_drchat_equipes_administrativas()'::regprocedure] LOOP
  IF NOT has_function_privilege('authenticated',f,'EXECUTE')
   OR has_function_privilege('anon',f,'EXECUTE')
   OR has_function_privilege('service_role',f,'EXECUTE')
   OR EXISTS(SELECT 1 FROM pg_proc p,LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x
    WHERE p.oid=f AND x.grantee=0 AND x.privilege_type='EXECUTE')
  THEN RAISE EXCEPTION 'Grants de equipes divergentes'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_roles r ON r.oid=p.proowner
 WHERE p.oid='dashboard_private.drchat_equipes_administrativas()'::regprocedure
 AND r.rolname='drchat_dashboard_reader' AND p.prosecdef AND p.provolatile='s' AND p.proconfig @> ARRAY['search_path=""'])
 OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.dashboard_drchat_equipes_administrativas()'::regprocedure
 AND NOT p.prosecdef AND p.provolatile='s' AND p.proconfig @> ARRAY['search_path=""'])
 THEN RAISE EXCEPTION 'Ownership ou modo de seguranca divergente'; END IF;
END
$deploy_after$;
NOTIFY pgrst,'reload schema';
COMMIT;
SELECT 'INSTALACAO_CONSOLIDADA_DRCHAT_OK' AS resultado;
