-- PROPOSTA: executar somente com backup, preflight, CI e implantacao coordenada.
-- Sem novos grants de tabela. Reutiliza o papel leitor restrito da RPC de indicadores.
BEGIN;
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
NOTIFY pgrst,'reload schema';
COMMIT;
