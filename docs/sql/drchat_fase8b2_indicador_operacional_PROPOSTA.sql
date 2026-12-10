-- 8B.2 PROPOSTA: somente banco descartavel ate revisao/CI e homologacao.
-- Sem GRANT para clientes. Nao altera diagnostico administrativo nem publica.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='drchat_operational_reader')
 OR to_regprocedure('dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)') IS NULL
 OR (SELECT count(*) FROM pg_class WHERE oid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass) AND relrowsecurity)<>3
 THEN RAISE EXCEPTION 'Fundacao operacional divergente'; END IF;
 IF EXISTS(SELECT 1 FROM pg_policy WHERE polrelid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass)
 AND NOT polpermissive AND 0=ANY(polroles) AND polcmd IN ('r','*'))
 THEN RAISE EXCEPTION 'Policy restritiva PUBLIC exige revisao'; END IF;
END
$guard$;
CREATE ROLE drchat_operational_reader NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT;
GRANT USAGE ON SCHEMA drchat,dashboard_catalog,dashboard_private TO drchat_operational_reader;
GRANT EXECUTE ON FUNCTION dashboard_catalog.ler_versao_ativa(uuid),dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text) TO drchat_operational_reader;
GRANT SELECT(company_id,status,created_at,synced_at,channel_platform,origin) ON drchat.conversas TO drchat_operational_reader;
GRANT SELECT(company_id) ON drchat.equipes TO drchat_operational_reader;
GRANT SELECT(stream,checkpoint_at) ON drchat.sync_state TO drchat_operational_reader;
CREATE POLICY drchat_operational_reader_select ON drchat.conversas FOR SELECT TO drchat_operational_reader USING(true);
CREATE POLICY drchat_operational_reader_select ON drchat.equipes FOR SELECT TO drchat_operational_reader USING(true);
CREATE POLICY drchat_operational_reader_select ON drchat.sync_state FOR SELECT TO drchat_operational_reader USING(true);

CREATE FUNCTION dashboard_private.drchat_indicador_operacional(p_dashboard_id uuid,p_versao_id uuid,p_bloco_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
DECLARE
 v_cfg jsonb; v_empresa text; v_empresas bigint; v_hist timestamptz; v_inc timestamptz;
 v_de timestamptz; v_ate timestamptz; v_metric text; v_dim text;
 v_total jsonb; v_groups jsonb; v_now timestamptz:=statement_timestamp();
BEGIN
 -- Invoca leitor 4E.3A: auth.uid e papel atual, ACL, dashboard publicado e versao ativa.
 v_cfg:=dashboard_catalog.drchat_resolver_componente_operacional(p_dashboard_id,p_versao_id,p_bloco_id);
 v_metric:=v_cfg->>'metric';v_dim:=v_cfg->>'dimension';
 v_de:=(v_cfg->>'start')::date::timestamp AT TIME ZONE 'America/Sao_Paulo';
 v_ate:=((v_cfg->>'end')::date+1)::timestamp AT TIME ZONE 'America/Sao_Paulo';
 SELECT count(*),min(company_id) INTO v_empresas,v_empresa
 FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) x;
 IF v_empresas<>1 OR nullif(btrim(v_empresa),'') IS NULL THEN
  RAISE EXCEPTION 'Escopo empresarial nao homologado' USING ERRCODE='55000'; END IF;
 SELECT checkpoint_at INTO v_hist FROM drchat.sync_state WHERE stream='conversas_historico';
 SELECT checkpoint_at INTO v_inc FROM drchat.sync_state WHERE stream='conversas_incremental';
 IF v_hist IS NULL OR v_inc IS NULL OR NOT isfinite(v_hist) OR NOT isfinite(v_inc)
 OR v_hist<v_ate OR v_inc<v_hist OR v_inc>v_now OR v_inc<v_now-interval '30 minutes'
 OR EXISTS(SELECT 1 FROM drchat.conversas WHERE company_id=v_empresa AND created_at>=v_de AND created_at<v_ate AND synced_at IS NULL)
 THEN RAISE EXCEPTION 'Cobertura ou atualizacao indisponivel' USING ERRCODE='55000'; END IF;
 -- Sem nomes de equipe, IDs individuais, duracoes ou metricas nao selecionadas.
 WITH base AS (
  SELECT CASE WHEN cardinality(status)=1 AND status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN status[1] ELSE 'OUTRAS' END situacao,
  CASE WHEN v_dim='origem' THEN
    CASE WHEN lower(btrim(origin)) IN ('contato','empresa') THEN lower(btrim(origin)) WHEN nullif(btrim(origin),'') IS NULL THEN 'sem_origem' ELSE 'outra_origem' END
   WHEN v_dim='plataforma' THEN
    CASE WHEN lower(btrim(channel_platform)) IN ('whatsapp','webchat') THEN lower(btrim(channel_platform)) WHEN nullif(btrim(channel_platform),'') IS NULL THEN 'sem_plataforma' ELSE 'outra_plataforma' END
   ELSE 'total' END grupo
  FROM drchat.conversas WHERE company_id=v_empresa AND created_at>=v_de AND created_at<v_ate AND synced_at IS NOT NULL
 ), agregados AS (
  SELECT CASE WHEN grouping(grupo)=1 THEN 'total' ELSE grupo END chave,grouping(grupo) total_row,count(*) n,
  count(*) FILTER(WHERE situacao='COMPLETED') completed,
  count(*) FILTER(WHERE situacao='PENDING') pending,
  count(*) FILTER(WHERE situacao='IN_PROGRESS') ongoing,
  count(*) FILTER(WHERE situacao='OUTRAS') other
  FROM base GROUP BY GROUPING SETS ((),(grupo))
 ), valores AS (
  SELECT chave,total_row,n,CASE v_metric WHEN 'iniciadas' THEN n::numeric WHEN 'concluidas' THEN completed::numeric
  WHEN 'pendentes' THEN pending::numeric WHEN 'em_andamento' THEN ongoing::numeric WHEN 'outras' THEN other::numeric
  WHEN 'taxa_conclusao_pct' THEN 100.0*completed/nullif(n,0) END valor
  FROM agregados
 )
 SELECT (SELECT jsonb_build_object('observed',n,'value',valor) FROM valores WHERE total_row=1),
 coalesce((SELECT jsonb_agg(jsonb_build_object('key',chave,'observed',n,'value',valor) ORDER BY chave)
 FROM valores WHERE total_row=0 AND v_dim<>'total'),'[]'::jsonb)
 INTO v_total,v_groups;
 RETURN jsonb_build_object('version',1,'dashboardId',p_dashboard_id,'versionId',p_versao_id,'blockId',p_bloco_id,
 'metric',v_metric,'dimension',v_dim,'start',v_cfg->>'start','end',v_cfg->>'end',
 'consultedAt',v_now,'checkpoint',v_inc,'total',v_total,'groups',v_groups);
END
$fn$;
ALTER FUNCTION dashboard_private.drchat_indicador_operacional(uuid,uuid,text) OWNER TO drchat_operational_reader;
CREATE FUNCTION public.dashboard_drchat_indicador_operacional(p_dashboard_id uuid,p_versao_id uuid,p_bloco_id text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $fn$
 SELECT dashboard_private.drchat_indicador_operacional(p_dashboard_id,p_versao_id,p_bloco_id);
$fn$;
REVOKE ALL ON FUNCTION dashboard_private.drchat_indicador_operacional(uuid,uuid,text),public.dashboard_drchat_indicador_operacional(uuid,uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
DO $check$
DECLARE r oid; t regclass;
BEGIN
 SELECT oid INTO r FROM pg_roles WHERE rolname='drchat_operational_reader';
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=r OR member=r)
 OR EXISTS(SELECT 1 FROM pg_roles WHERE oid=r AND (rolcanlogin OR rolsuper OR rolbypassrls OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication))
 OR EXISTS(SELECT 1 FROM pg_namespace WHERE nspname IN ('drchat','dashboard_catalog','dashboard_private','public','auth') AND has_schema_privilege(r,oid,'CREATE'))
 THEN RAISE EXCEPTION 'Papel operacional privilegiado'; END IF;
 FOREACH t IN ARRAY ARRAY['drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass,'auth.users'::regclass,'dashboard_catalog.versoes_publicadas'::regclass,'dashboard_catalog.permissoes_dashboard_personalizado'::regclass] LOOP
  IF has_table_privilege(r,t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
  OR has_any_column_privilege(r,t,'INSERT,UPDATE,REFERENCES')
  THEN RAISE EXCEPTION 'Grant amplo inesperado: %',t; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_attribute a WHERE a.attnum>0 AND NOT a.attisdropped
 AND a.attrelid IN ('drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass,'auth.users'::regclass,'dashboard_catalog.versoes_publicadas'::regclass,'dashboard_catalog.permissoes_dashboard_personalizado'::regclass)
 AND has_column_privilege(r,a.attrelid,a.attnum,'SELECT')
 AND NOT CASE a.attrelid WHEN 'drchat.conversas'::regclass THEN a.attname IN ('company_id','status','created_at','synced_at','channel_platform','origin')
 WHEN 'drchat.equipes'::regclass THEN a.attname='company_id'
 WHEN 'drchat.sync_state'::regclass THEN a.attname IN ('stream','checkpoint_at') ELSE false END)
 THEN RAISE EXCEPTION 'Coluna indevida'; END IF;
END
$check$;
-- Sem grant de cliente ate a etapa de ativacao. Nao aplicar em producao.
COMMIT;
