-- Teste exclusivo em cluster PostgreSQL descartavel e banco drchat_7c_test.
-- NAO executar em producao. Requer psql e usuario de administracao no cluster de teste.
\set ON_ERROR_STOP on
DO $guard$
BEGIN
 IF current_database()<>'drchat_7c_test' THEN RAISE EXCEPTION 'Banco de teste exclusivo exigido'; END IF;
 IF to_regnamespace('drchat') IS NOT NULL OR to_regnamespace('auth') IS NOT NULL
 OR to_regnamespace('dashboard_private') IS NOT NULL THEN RAISE EXCEPTION 'Banco de teste deve estar vazio'; END IF;
END
$guard$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA auth;
CREATE SCHEMA drchat;
CREATE SCHEMA dashboard_private;
CREATE TABLE auth.users(id uuid PRIMARY KEY,raw_app_meta_data jsonb);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE
 AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
INSERT INTO auth.users VALUES
 ('00000000-0000-0000-0000-000000000001','{"dashboard_role":"admin"}'),
 ('00000000-0000-0000-0000-000000000002','{"dashboard_role":"manager"}');
GRANT USAGE ON SCHEMA dashboard_private TO authenticated;
CREATE TABLE drchat.equipes(id text PRIMARY KEY,company_id text NOT NULL,name text NOT NULL);
CREATE TABLE drchat.conversas(id text PRIMARY KEY,company_id text NOT NULL,status text[] NOT NULL,
 created_at timestamptz NOT NULL,synced_at timestamptz,department_id text,
 channel_platform text,origin text,time_wait interval,time_service interval,first_response_at timestamptz);
CREATE TABLE drchat.sync_state(stream text PRIMARY KEY,checkpoint_at timestamptz);
INSERT INTO drchat.sync_state VALUES ('conversas_historico','2026-05-26 05:00Z'),('conversas_incremental',NULL);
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
\if :{?drchat_harden}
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
BEGIN;
DO $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner
 WHERE p.oid='dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])'::regprocedure
 AND r.rolname='drchat_dashboard_reader' AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcanlogin)
 OR pg_has_role('authenticated','drchat_dashboard_reader','MEMBER')
 OR pg_has_role('anon','drchat_dashboard_reader','MEMBER')
 OR pg_has_role('service_role','drchat_dashboard_reader','MEMBER')
 OR has_column_privilege('drchat_dashboard_reader','auth.users','email','SELECT')
 OR has_column_privilege('drchat_dashboard_reader','drchat.conversas','contact_data','SELECT')
 THEN RAISE EXCEPTION 'Proprietario ou grants incorretos'; END IF;
END $$;
SET LOCAL ROLE drchat_dashboard_reader;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $$ BEGIN
 IF (SELECT count(id) FROM auth.users)<>1 THEN RAISE EXCEPTION 'RLS auth.users incorreta'; END IF;
 BEGIN
  PERFORM email FROM auth.users;
  RAISE EXCEPTION 'Email acessivel';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM contact_data FROM drchat.conversas;
  RAISE EXCEPTION 'Dados de contato acessiveis';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  UPDATE drchat.conversas SET status=ARRAY['PENDING'];
  RAISE EXCEPTION 'Papel leitor pode alterar dados';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $$ BEGIN
 IF (SELECT count(*) FROM drchat.conversas)<>8 THEN RAISE EXCEPTION 'Leitura integracao mudou'; END IF;
 UPDATE drchat.conversas SET status=status WHERE id='r1';
 IF NOT FOUND THEN RAISE EXCEPTION 'Escrita integracao mudou'; END IF;
END $$;
ROLLBACK;
SELECT 'PASS - menor privilegio, RLS auth, colunas privadas e integracao preservada' AS resultado;
\endif
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $assert$
DECLARE j jsonb; t jsonb; g jsonb; d text;
BEGIN
 j:=public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','equipe');
 t:=j->'total';
 IF (t->>'iniciadas')::int IS DISTINCT FROM 5 OR (t->>'concluidas')::int IS DISTINCT FROM 2
 OR (t->>'pendentes')::int IS DISTINCT FROM 1 OR (t->>'em_andamento')::int IS DISTINCT FROM 1
 OR (t->>'outras')::int IS DISTINCT FROM 1 OR (t->>'taxa_conclusao_pct')::numeric IS DISTINCT FROM 40
 OR (t->>'tme_n')::int IS DISTINCT FROM 2 OR (t->>'tme_soma_seg')::numeric IS DISTINCT FROM 60
 OR (t->>'tme_media_seg')::numeric IS DISTINCT FROM 30
 OR (t->>'tma_n')::int IS DISTINCT FROM 2 OR (t->>'tma_soma_seg')::numeric IS DISTINCT FROM 93600
 OR (t->>'tma_media_seg')::numeric IS DISTINCT FROM 46800
 OR (t->>'resposta_n')::int IS DISTINCT FROM 2 OR (t->>'resposta_media_seg')::numeric IS DISTINCT FROM 60
 OR (j->>'publicacao_permitida')::boolean IS DISTINCT FROM false
 OR (j->>'cobertura_homologada')::boolean IS DISTINCT FROM false
 OR jsonb_array_length(j->'grupos')<>3 THEN RAISE EXCEPTION 'Agregacao invalida: %',j; END IF;
 FOREACH d IN ARRAY ARRAY['equipe','plataforma','origem'] LOOP
   j:=public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26',d);
   IF (SELECT sum((x->'metricas'->>'iniciadas')::int) FROM jsonb_array_elements(j->'grupos') x) IS DISTINCT FROM 5
   THEN RAISE EXCEPTION 'Grupos nao conciliados'; END IF;
 END LOOP;
 j:=public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total',ARRAY['a']);
 IF (j->'total'->>'iniciadas')::int IS DISTINCT FROM 3 OR jsonb_array_length(j->'grupos')<>0 THEN RAISE EXCEPTION 'Filtro invalido'; END IF;
 j:=public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','equipe',ARRAY['c']);
 IF (j->'total'->>'iniciadas')::int IS DISTINCT FROM 0
 OR j->'total'->'taxa_conclusao_pct' IS DISTINCT FROM 'null'::jsonb
 OR j->'total'->'tme_media_seg' IS DISTINCT FROM 'null'::jsonb
 OR jsonb_array_length(j->'grupos')<>0 THEN RAISE EXCEPTION 'Coorte vazia invalida'; END IF;
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-27','2026-05-26','total');
   RAISE EXCEPTION 'Periodo invertido aceito';
 EXCEPTION WHEN SQLSTATE '22023' THEN NULL; END;
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','sql livre');
   RAISE EXCEPTION 'Dimensao invalida aceita';
 EXCEPTION WHEN SQLSTATE '22023' THEN NULL; END;
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total',ARRAY['inexistente']);
   RAISE EXCEPTION 'Equipe invalida aceita';
 EXCEPTION WHEN SQLSTATE '22023' THEN NULL; END;
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total',ARRAY['a','a']);
   RAISE EXCEPTION 'Equipe duplicada aceita';
 EXCEPTION WHEN SQLSTATE '22023' THEN NULL; END;
END
$assert$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
DO $$ BEGIN
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total');
   RAISE EXCEPTION 'Gestor autorizado indevidamente';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SELECT set_config('request.jwt.claim.sub','',true);
DO $$ BEGIN
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total');
   RAISE EXCEPTION 'Sessao ausente aceita';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
DO $$ BEGIN
 IF has_function_privilege('anon','public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])','EXECUTE')
 OR has_function_privilege('anon','dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])','EXECUTE')
 OR has_table_privilege('authenticated','drchat.conversas','SELECT')
 OR has_table_privilege('authenticated','drchat.equipes','SELECT')
 THEN RAISE EXCEPTION 'Grants indevidos'; END IF;
END $$;
INSERT INTO drchat.equipes VALUES ('foreign','tenant-other','Outro tenant');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $$ BEGIN
 BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico('2026-05-26','2026-05-26','total');
   RAISE EXCEPTION 'Multitenant nao homologado aceito';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
ROLLBACK;
SELECT 'PASS - agregado, grupos, datas, amostras, filtros, autorizacao e escopo' AS resultado;
