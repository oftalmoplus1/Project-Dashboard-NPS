-- 8D.2 PROPOSTA: administracao explicita de ACL de dashboards DrChat.
-- Nao concede acesso a nenhum gestor automaticamente. Sem grants de clientes.
BEGIN;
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
NOTIFY pgrst,'reload schema';
COMMIT;
