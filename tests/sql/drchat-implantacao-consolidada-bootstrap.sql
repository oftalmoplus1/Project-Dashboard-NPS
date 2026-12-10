-- Apenas dashboard_drafts_ci: complementar o bootstrap real do editor com fixtures DrChat.
DO $guard$
BEGIN
 IF current_database()<>'dashboard_drafts_ci' OR to_regnamespace('drchat') IS NOT NULL THEN
  RAISE EXCEPTION 'Banco descartavel do editor exigido';
 END IF;
END
$guard$;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA drchat;
CREATE SCHEMA IF NOT EXISTS dashboard_private;
GRANT USAGE ON SCHEMA dashboard_private TO authenticated;
CREATE TABLE drchat.equipes(id text PRIMARY KEY,company_id text NOT NULL,name text NOT NULL);
CREATE TABLE drchat.conversas(id text PRIMARY KEY,company_id text NOT NULL,status text[] NOT NULL,
 created_at timestamptz NOT NULL,synced_at timestamptz,department_id text,
 channel_platform text,origin text,time_wait interval,time_service interval,first_response_at timestamptz);
CREATE TABLE drchat.sync_state(stream text PRIMARY KEY,checkpoint_at timestamptz,lease_expires_at timestamptz);
INSERT INTO drchat.sync_state(stream,checkpoint_at) VALUES ('conversas_historico','2026-05-26 05:00Z'),('conversas_incremental',NULL);
INSERT INTO drchat.equipes VALUES ('a','tenant-test','Equipe A'),('b','tenant-test','Equipe B'),('c','tenant-test','Equipe C');
INSERT INTO drchat.conversas VALUES
 ('r1','tenant-test',ARRAY['COMPLETED'],'2026-05-26 03:00Z',now(),'a','WhatsApp','Contato','0 seconds','25 hours','2026-05-26 03:00Z'),
 ('r2','tenant-test',ARRAY['PENDING'],'2026-05-26 04:00Z',now(),'a','WhatsApp','Empresa',NULL,'2 hours',NULL),
 ('r3','tenant-test',ARRAY['PENDING','COMPLETED'],'2026-05-26 05:00Z',now(),'a','WhatsApp','Contato','-1 second',NULL,NULL),
 ('r4','tenant-test',ARRAY['COMPLETED'],'2026-05-26 06:00Z',now(),'b','WebChat','Contato','60 seconds','1 hour','2026-05-26 06:02Z'),
 ('r5','tenant-test',ARRAY['IN_PROGRESS'],'2026-05-26 07:00Z',now(),NULL,NULL,NULL,NULL,NULL,'2026-05-26 06:59Z'),
 ('antes','tenant-test',ARRAY['COMPLETED'],'2026-05-26 02:59:59Z',now(),'a','WhatsApp','Contato',NULL,NULL,NULL),
 ('depois','tenant-test',ARRAY['COMPLETED'],'2026-05-27 03:00Z',now(),'a','WhatsApp','Contato',NULL,NULL,NULL),
 ('legado','tenant-test',ARRAY['COMPLETED'],'2026-05-26 08:00Z',NULL,'a','WhatsApp','Contato',NULL,NULL,NULL);

\ir ../../docs/sql/drchat_fase7c1_indicadores_diagnostico_PROPOSTA.sql
ALTER TABLE auth.users ADD COLUMN email text;
ALTER TABLE drchat.conversas ADD COLUMN contact_data text;
ALTER TABLE auth.users ENABLE ROW LEVEL SECURITY;
CREATE POLICY fixture_auth_public ON auth.users FOR SELECT TO PUBLIC USING(true);
ALTER TABLE drchat.conversas ENABLE ROW LEVEL SECURITY;
ALTER TABLE drchat.equipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE drchat.sync_state ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA drchat TO service_role;
GRANT SELECT,INSERT,UPDATE ON drchat.conversas TO service_role;
CREATE POLICY fixture_service ON drchat.conversas FOR ALL TO service_role USING(true) WITH CHECK(true);

\ir ../../docs/sql/drchat_fase7c4_menor_privilegio_PROPOSTA.sql

-- Diagnostico explicito da identidade da fixture compartilhada, sem alterar RBAC.
BEGIN;
DO $fixture_identity$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM auth.users WHERE id='00000000-0000-4000-8000-000000000001'
  AND raw_app_meta_data->>'dashboard_role'='admin')
 THEN RAISE EXCEPTION 'Fixture do editor nao preservou o admin sintetico'; END IF;
END
$fixture_identity$;
SET LOCAL ROLE drchat_dashboard_reader;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $fixture_identity$
BEGIN
 IF auth.uid() IS DISTINCT FROM '00000000-0000-4000-8000-000000000001'::uuid
 THEN RAISE EXCEPTION 'Fixture auth.uid nao reconhece JWT simulado'; END IF;
 IF (SELECT count(id) FROM auth.users)<>1
 OR NOT EXISTS(SELECT 1 FROM auth.users WHERE id=auth.uid() AND raw_app_meta_data->>'dashboard_role'='admin')
 THEN RAISE EXCEPTION 'Fixture compartilhada diverge na RLS de auth.users'; END IF;
END
$fixture_identity$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $fixture_identity$
BEGIN
 IF (public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total')->'total'->>'iniciadas')::int IS DISTINCT FROM 5
 THEN RAISE EXCEPTION 'Fixture nao confirma a RPC de indicadores'; END IF;
END
$fixture_identity$;
ROLLBACK;
SELECT 'DRCHAT_FIXTURE_IDENTITY_PASSED' AS resultado;
