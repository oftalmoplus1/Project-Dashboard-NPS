-- PROPOSTA 7C.4: NAO EXECUTAR EM PRODUCAO ANTES DE PREFLIGHT E CI APROVADOS.
-- Transacao unica. Nao altera corpo da RPC, nem policies de clientes, nem dados.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname=current_user AND rolsuper) THEN
   RAISE EXCEPTION 'Executor superusuario autorizado necessario para transferir ownership';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='drchat_dashboard_reader') THEN
   RAISE EXCEPTION 'Papel ja existe: revisar, nao reutilizar automaticamente';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner
 WHERE p.oid=to_regprocedure('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])')
 AND p.prosecdef AND r.rolsuper AND p.provolatile='s' AND p.proconfig @> ARRAY['search_path=""']) THEN
   RAISE EXCEPTION 'RPC privada diverge do contrato';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc p WHERE p.oid=to_regprocedure('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])')
 AND NOT p.prosecdef AND p.provolatile='s' AND p.proconfig @> ARRAY['search_path=""']) THEN
   RAISE EXCEPTION 'Wrapper publico diverge do contrato';
 END IF;
 IF (SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state') AND c.relrowsecurity)<>3 THEN
   RAISE EXCEPTION 'RLS obrigatoria nas tres tabelas DrChat';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_policy p WHERE p.polrelid IN
 ('auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND NOT p.polpermissive AND 0=ANY(p.polroles) AND p.polcmd IN ('r','*')) THEN
   RAISE EXCEPTION 'Policy restritiva PUBLIC requer revisao separada';
 END IF;
END
$guard$;
CREATE ROLE drchat_dashboard_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT;
GRANT USAGE ON SCHEMA auth,drchat,dashboard_private TO drchat_dashboard_reader;
GRANT EXECUTE ON FUNCTION auth.uid() TO drchat_dashboard_reader;
GRANT SELECT(id,raw_app_meta_data) ON auth.users TO drchat_dashboard_reader;
GRANT SELECT(id,company_id,status,created_at,synced_at,department_id,channel_platform,origin,time_wait,time_service,first_response_at)
 ON drchat.conversas TO drchat_dashboard_reader;
GRANT SELECT(id,company_id,name) ON drchat.equipes TO drchat_dashboard_reader;
GRANT SELECT(stream,checkpoint_at) ON drchat.sync_state TO drchat_dashboard_reader;
-- Somente papel sem login. Nao mudar o estado RLS de auth.users.
-- Se RLS estiver desabilitada, esta policy fica inativa; a funcao filtra auth.uid().
CREATE POLICY drchat_dashboard_reader_self ON auth.users FOR SELECT TO drchat_dashboard_reader
 USING (id=(SELECT auth.uid()));
-- Restritiva impede que outra policy permissiva PUBLIC amplie a leitura deste papel.
CREATE POLICY drchat_dashboard_reader_self_limit ON auth.users AS RESTRICTIVE FOR SELECT TO drchat_dashboard_reader
 USING (id=(SELECT auth.uid()));
CREATE POLICY drchat_dashboard_reader_select ON drchat.conversas FOR SELECT TO drchat_dashboard_reader USING (true);
CREATE POLICY drchat_dashboard_reader_select ON drchat.equipes FOR SELECT TO drchat_dashboard_reader USING (true);
CREATE POLICY drchat_dashboard_reader_select ON drchat.sync_state FOR SELECT TO drchat_dashboard_reader USING (true);
ALTER FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) OWNER TO drchat_dashboard_reader;
-- Reafirma apenas grants previstos, sem alterar wrapper ou acesso as tabelas por clientes.
REVOKE ALL ON FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) TO authenticated;
DO $check$
DECLARE r oid; t regclass;
BEGIN
 SELECT oid INTO r FROM pg_catalog.pg_roles WHERE rolname='drchat_dashboard_reader';
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid=r OR member=r)
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE oid=r AND (rolcanlogin OR rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication OR rolinherit))
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_namespace WHERE nspname IN ('auth','drchat','dashboard_private','public') AND has_schema_privilege(r,oid,'CREATE'))
 THEN RAISE EXCEPTION 'Papel dedicado possui privilegios inesperados'; END IF;
 FOREACH t IN ARRAY ARRAY['auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass] LOOP
  IF has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
  OR has_any_column_privilege(r,t,'INSERT,UPDATE,REFERENCES') THEN
   RAISE EXCEPTION 'Grant amplo inesperado ao papel dedicado em %',t;
  END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_attribute a WHERE a.attnum>0 AND NOT a.attisdropped
 AND a.attrelid IN ('auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND has_column_privilege(r,a.attrelid,a.attnum,'SELECT')
 AND NOT CASE a.attrelid
 WHEN 'auth.users'::regclass THEN a.attname IN ('id','raw_app_meta_data')
 WHEN 'drchat.conversas'::regclass THEN a.attname IN ('id','company_id','status','created_at','synced_at','department_id','channel_platform','origin','time_wait','time_service','first_response_at')
 WHEN 'drchat.equipes'::regclass THEN a.attname IN ('id','company_id','name')
 WHEN 'drchat.sync_state'::regclass THEN a.attname IN ('stream','checkpoint_at')
 ELSE false END) THEN RAISE EXCEPTION 'Coluna nao autorizada acessivel'; END IF;
 IF has_function_privilege('anon','dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])','EXECUTE')
 OR has_function_privilege('service_role','dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])','EXECUTE')
 OR NOT has_function_privilege('authenticated','dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])','EXECUTE')
 THEN RAISE EXCEPTION 'Grants da RPC divergentes'; END IF;
END
$check$;
COMMIT;
NOTIFY pgrst,'reload schema';
