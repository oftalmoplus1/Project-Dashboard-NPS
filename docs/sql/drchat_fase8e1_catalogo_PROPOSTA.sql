-- 8E.1 PROPOSTA: descoberta de dashboards publicados, sem acesso a dados operacionais.
-- Nao altera catalogo legado, nao concede acesso pelo vinculo de topico.
BEGIN;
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
NOTIFY pgrst,'reload schema';
COMMIT;
