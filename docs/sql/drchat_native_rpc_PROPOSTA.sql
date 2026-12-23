-- PROPOSTA: instalar apos drchat_native_associations_PROPOSTA.sql em homologacao.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';

CREATE FUNCTION dashboard_catalog.drchat_native_listar()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE u uuid:=auth.uid(); r text; result jsonb;
BEGIN
 SELECT raw_app_meta_data->>'dashboard_role' INTO r FROM auth.users WHERE id=u;
 IF u IS NULL OR r IS NULL OR r NOT IN ('admin','manager') THEN
  RAISE EXCEPTION 'Acesso negado' USING ERRCODE='42501';
 END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',d.id,'codigo',a.codigo,'topicSlug',t.slug,'topicName',t.nome) ORDER BY t.slug,a.codigo,d.id),'[]'::jsonb)
 INTO result
 FROM dashboard_catalog.drchat_native_associations a
 JOIN dashboard_catalog.topicos t ON t.id=a.topico_id
 JOIN dashboard_catalog.dashboards d ON d.id=a.dashboard_id
 JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
 WHERE d.codigo IS NULL AND d.estado='publicado' AND d.primeira_publicacao_em IS NOT NULL
 AND jsonb_array_length(v.blocos)>0
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas')
 AND (r='admin' OR EXISTS(SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado p WHERE p.dashboard_id=d.id AND p.usuario_id=u));
 IF jsonb_array_length(result)>1500 THEN RAISE EXCEPTION 'Catalogo exige paginacao'; END IF;
 RETURN result;
END $fn$;

CREATE FUNCTION dashboard_catalog.drchat_native_alterar(p_slug text,p_dashboard uuid,p_codigo text,p_vincular boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE u uuid:=auth.uid(); r text; t uuid; affected integer;
BEGIN
 SELECT raw_app_meta_data->>'dashboard_role' INTO r FROM auth.users WHERE id=u;
 IF u IS NULL OR r IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'Acesso negado' USING ERRCODE='42501'; END IF;
 IF p_slug IS NULL OR length(p_slug)>120 OR p_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
 OR p_dashboard IS NULL OR p_codigo IS NULL OR p_codigo NOT IN ('drchat-visao-geral','drchat-plataformas','drchat-origens') OR p_vincular IS NULL THEN
 RAISE EXCEPTION 'Parametros invalidos' USING ERRCODE='22023'; END IF;
 SELECT id INTO t FROM dashboard_catalog.topicos WHERE slug=p_slug FOR KEY SHARE;
 IF t IS NULL THEN RAISE EXCEPTION 'Categoria inexistente' USING ERRCODE='22023'; END IF;
 IF p_vincular THEN
  IF NOT EXISTS(SELECT 1 FROM dashboard_catalog.dashboards d
   JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
   WHERE d.id=p_dashboard AND d.codigo IS NULL AND d.estado='publicado' AND d.primeira_publicacao_em IS NOT NULL
   AND jsonb_array_length(v.blocos)>0 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas'))
  THEN RAISE EXCEPTION 'Fonte indisponivel' USING ERRCODE='22023'; END IF;
  INSERT INTO dashboard_catalog.drchat_native_associations(topico_id,dashboard_id,codigo)
  VALUES(t,p_dashboard,p_codigo) ON CONFLICT DO NOTHING;
 ELSE
  DELETE FROM dashboard_catalog.drchat_native_associations WHERE topico_id=t AND dashboard_id=p_dashboard AND codigo=p_codigo;
 END IF;
 GET DIAGNOSTICS affected=ROW_COUNT;
 RETURN affected=1;
END $fn$;

CREATE FUNCTION public.dashboard_drchat_native_listar()
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_native_listar(); $fn$;
CREATE FUNCTION public.dashboard_drchat_native_vincular(p_slug text,p_dashboard uuid,p_codigo text)
RETURNS boolean LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_native_alterar(p_slug,p_dashboard,p_codigo,true); $fn$;
CREATE FUNCTION public.dashboard_drchat_native_desvincular(p_slug text,p_dashboard uuid,p_codigo text)
RETURNS boolean LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $fn$ SELECT dashboard_catalog.drchat_native_alterar(p_slug,p_dashboard,p_codigo,false); $fn$;

REVOKE ALL ON FUNCTION dashboard_catalog.drchat_native_listar(),dashboard_catalog.drchat_native_alterar(text,uuid,text,boolean),
 public.dashboard_drchat_native_listar(),public.dashboard_drchat_native_vincular(text,uuid,text),public.dashboard_drchat_native_desvincular(text,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- Activation grants intentionally deferred until security and regression tests.
NOTIFY pgrst,'reload schema';
COMMIT;
