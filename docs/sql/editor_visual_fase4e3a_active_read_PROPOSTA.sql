-- 4E.3 / PROPOSTA (NAO EXECUTAR ANTES DA MIGRACAO 4E.2 VALIDADA).
-- Somente leitura da versao ATIVA, nunca do documento em edicao.
-- Nenhum endpoint para publicar, salvar ACL, restaurar ou despublicar aqui.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $$
BEGIN
 IF to_regclass('dashboard_catalog.versoes_publicadas') IS NULL
 OR to_regclass('dashboard_catalog.permissoes_dashboard_personalizado') IS NULL
 OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='dashboard_catalog' AND table_name='dashboards'
      AND column_name='versao_ativa_id'
 ) THEN
  RAISE EXCEPTION 'Fase 4E.2 nao instalada; leitura ativa nao deve ser habilitada';
 END IF;
END $$;

-- Owner da funcao deve ter acesso efetivo as tabelas privadas e auth.users.
-- Auditar antes de instalar (SECURITY DEFINER contorna RLS do owner).
CREATE FUNCTION dashboard_catalog.ler_versao_ativa(p_dashboard_id uuid)
RETURNS TABLE (versao_id uuid, numero bigint, blocos jsonb, revisao_publicacao bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_usuario uuid := auth.uid();
 v_perfil text;
BEGIN
 IF v_usuario IS NULL THEN
  RAISE EXCEPTION 'Sessao obrigatoria' USING ERRCODE='42501';
 END IF;
 SELECT u.raw_app_meta_data->>'dashboard_role'
 INTO v_perfil FROM auth.users u WHERE u.id=v_usuario;
 IF v_perfil NOT IN ('admin','manager') OR v_perfil IS NULL THEN
  RAISE EXCEPTION 'Perfil sem autorizacao' USING ERRCODE='42501';
 END IF;

 RETURN QUERY
 SELECT v.id,v.numero,v.blocos,d.revisao_publicacao
 FROM dashboard_catalog.dashboards d
 JOIN dashboard_catalog.versoes_publicadas v
  ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
 WHERE d.id=p_dashboard_id
   AND d.codigo IS NULL
   AND d.estado='publicado'
   AND d.primeira_publicacao_em IS NOT NULL
   AND (
    v_perfil='admin' OR
    (v_perfil='manager' AND EXISTS (
      SELECT 1 FROM dashboard_catalog.permissoes_dashboard_personalizado a
      WHERE a.dashboard_id=d.id AND a.usuario_id=v_usuario
    ))
   );
 -- Nao distinguir dashboard inexistente, despublicado ou sem grant.
END;
$$;

CREATE FUNCTION public.dashboard_editor_versao_ativa(p_dashboard_id uuid)
RETURNS TABLE (versao_id uuid, numero bigint, blocos jsonb, revisao_publicacao bigint)
LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $$
 SELECT versao_id,numero,blocos,revisao_publicacao
 FROM dashboard_catalog.ler_versao_ativa(p_dashboard_id);
$$;

REVOKE ALL ON FUNCTION dashboard_catalog.ler_versao_ativa(uuid)
 FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dashboard_editor_versao_ativa(uuid)
 FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION dashboard_catalog.ler_versao_ativa(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_editor_versao_ativa(uuid)
 TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
