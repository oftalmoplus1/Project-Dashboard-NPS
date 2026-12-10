-- Fase 8B.1: PROPOSTA, nao instalar antes de CI e revisao.
-- Resolve parametros do componente publicado usando a ACL 4E.3A existente.
-- Sem leitura DrChat, sem grants novos a clientes, sem publicacao.
BEGIN;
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
COMMIT;
