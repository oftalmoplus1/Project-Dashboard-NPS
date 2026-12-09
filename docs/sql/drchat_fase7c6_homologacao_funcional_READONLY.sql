-- Fase 7C.6 - homologacao funcional SQL, SOMENTE LEITURA.
-- Executar apenas no Supabase self-hosted, depois de aplicar 7C.4 e conferir posflight.
-- Simula papeis/claims na sessao SQL administrativa; NAO autentica via JWT real.
-- Nenhum identificador individual, token ou dado de contato e retornado.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='5s';
DO $validacao$
DECLARE
 v_admin uuid;
 v_nao_admin uuid;
 v_ausente uuid := '00000000-0000-0000-0000-000000000000';
 v_ref jsonb;
 v_rpc jsonb;
 v_total jsonb;
 v_somas jsonb;
 v_dim text;
 v_inicio date := DATE '2026-05-26';
 v_fim date := DATE '2026-05-31';
 v_t0 timestamptz;
 v_resultado jsonb := '{}'::jsonb;
 v_reader oid;
 v_private oid := to_regprocedure('dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[])');
 v_public oid := to_regprocedure('public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[])');
 v_key text;
 v_sum numeric;
 v_checks text[] := ARRAY['iniciadas','concluidas','pendentes','em_andamento','outras','tme_n','tme_soma_seg','tma_n','tma_soma_seg','resposta_n','resposta_soma_seg'];
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN
   RAISE EXCEPTION 'Executor administrativo autorizado necessario';
 END IF;
 SELECT oid INTO v_reader FROM pg_roles WHERE rolname='drchat_dashboard_reader'
 AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolinherit
 AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication;
 IF v_reader IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=v_private AND proowner=v_reader
 AND prosecdef AND proconfig @> ARRAY['search_path=""'])
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=v_public AND NOT prosecdef AND proconfig @> ARRAY['search_path=""'])
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=v_reader OR member=v_reader)
 THEN RAISE EXCEPTION 'Menor privilegio nao confirmado; execute instalacao e posflight 7C.5 primeiro'; END IF;
 IF has_function_privilege('anon',v_private,'EXECUTE') OR has_function_privilege('anon',v_public,'EXECUTE')
 OR has_function_privilege('service_role',v_private,'EXECUTE') OR has_function_privilege('service_role',v_public,'EXECUTE')
 OR NOT has_function_privilege('authenticated',v_private,'EXECUTE') OR NOT has_function_privilege('authenticated',v_public,'EXECUTE')
 THEN RAISE EXCEPTION 'Grants das RPCs divergentes'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE oid IN ('auth.users'::regclass,'drchat.conversas'::regclass,'drchat.equipes'::regclass,'drchat.sync_state'::regclass) AND relrowsecurity)<>4
 THEN RAISE EXCEPTION 'RLS obrigatoria'; END IF;
 IF (SELECT count(*) FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) s)<>1
 OR EXISTS(SELECT 1 FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) s WHERE nullif(btrim(company_id),'') IS NULL)
 THEN RAISE EXCEPTION 'Escopo empresarial nao homologado'; END IF;
 SELECT id INTO v_admin FROM auth.users WHERE raw_app_meta_data->>'dashboard_role'='admin' ORDER BY id LIMIT 1;
 SELECT id INTO v_nao_admin FROM auth.users WHERE raw_app_meta_data->>'dashboard_role' IS DISTINCT FROM 'admin' ORDER BY id LIMIT 1;
 IF v_admin IS NULL THEN RAISE EXCEPTION 'Nenhum administrador cadastrado'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id=v_ausente) THEN RAISE EXCEPTION 'Identidade de teste ausente nao disponivel'; END IF;
 -- Referencia independente: mesmo snapshot, sem join de equipes nem chamada RPC.
 WITH b AS (
 SELECT CASE WHEN cardinality(status)=1 AND status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN status[1] ELSE 'OUTRAS' END AS situacao,
 CASE WHEN isfinite(time_wait) AND time_wait>=interval '0' AND extract(year FROM time_wait)=0 AND extract(month FROM time_wait)=0 THEN extract(epoch FROM time_wait) END AS espera,
 CASE WHEN isfinite(time_service) AND time_service>=interval '0' AND extract(year FROM time_service)=0 AND extract(month FROM time_service)=0 THEN extract(epoch FROM time_service) END AS atendimento,
 CASE WHEN isfinite(first_response_at) AND isfinite(created_at) AND first_response_at>=created_at THEN extract(epoch FROM first_response_at-created_at) END AS resposta
 FROM drchat.conversas WHERE synced_at IS NOT NULL
 AND created_at>=v_inicio::timestamp AT TIME ZONE 'America/Sao_Paulo'
 AND created_at<(v_fim+1)::timestamp AT TIME ZONE 'America/Sao_Paulo'
 ), a AS (
 SELECT count(*) iniciadas,count(*) FILTER(WHERE situacao='COMPLETED') concluidas,
 count(*) FILTER(WHERE situacao='PENDING') pendentes,count(*) FILTER(WHERE situacao='IN_PROGRESS') em_andamento,
 count(*) FILTER(WHERE situacao='OUTRAS') outras,count(espera) tme_n,sum(espera) tme_soma_seg,
 count(atendimento) FILTER(WHERE situacao='COMPLETED') tma_n,sum(atendimento) FILTER(WHERE situacao='COMPLETED') tma_soma_seg,
 count(resposta) resposta_n,sum(resposta) resposta_soma_seg FROM b
 )
 SELECT to_jsonb(a)||jsonb_build_object('taxa_conclusao_pct',100::numeric*concluidas/nullif(iniciadas,0),
 'tme_media_seg',tme_soma_seg/nullif(tme_n,0),'tma_media_seg',tma_soma_seg/nullif(tma_n,0),
 'resposta_media_seg',resposta_soma_seg/nullif(resposta_n,0)) INTO v_ref FROM a;
 PERFORM set_config('request.jwt.claim.sub',v_admin::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_admin,'role','authenticated')::text,true);
 SET LOCAL ROLE authenticated;
 v_t0:=clock_timestamp();
 v_rpc:=public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'total');
 v_resultado:=jsonb_build_object('admin_sql_simulado','PASS','latencia_total_ms',round(extract(epoch FROM clock_timestamp()-v_t0)*1000,2));
 v_total:=v_rpc->'total';
 IF v_total IS DISTINCT FROM v_ref OR v_rpc->'publicacao_permitida' IS DISTINCT FROM 'false'::jsonb
 OR v_rpc->'cobertura_homologada' IS DISTINCT FROM 'false'::jsonb
 OR v_rpc->'duracoes_homologadas' IS DISTINCT FROM 'false'::jsonb
 OR jsonb_array_length(v_rpc->'grupos') IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'Total ou metadados divergentes da referencia'; END IF;
 v_resultado:=v_resultado||jsonb_build_object('referencia_conciliada','PASS','total_observado',v_total);
 FOREACH v_dim IN ARRAY ARRAY['equipe','plataforma','origem'] LOOP
   v_t0:=clock_timestamp();
   v_rpc:=public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,v_dim);
   IF v_rpc->'total' IS DISTINCT FROM v_ref THEN RAISE EXCEPTION 'Total divergente na dimensao %',v_dim; END IF;
   FOREACH v_key IN ARRAY v_checks LOOP
     SELECT sum((g->'metricas'->>v_key)::numeric) INTO v_sum FROM jsonb_array_elements(v_rpc->'grupos') g;
     IF (CASE WHEN v_key LIKE '%_soma_seg' THEN v_sum ELSE coalesce(v_sum,0) END) IS DISTINCT FROM (v_ref->>v_key)::numeric
     THEN RAISE EXCEPTION 'Grupos divergentes em %/%',v_dim,v_key; END IF;
   END LOOP;
   v_resultado:=v_resultado||jsonb_build_object(v_dim,jsonb_build_object('resultado','PASS','grupos',jsonb_array_length(v_rpc->'grupos'),'latencia_ms',round(extract(epoch FROM clock_timestamp()-v_t0)*1000,2)));
 END LOOP;
 BEGIN
  PERFORM public.dashboard_drchat_indicadores_diagnostico(v_fim,v_inicio,'total');
  RAISE EXCEPTION 'Periodo invertido aceito';
 EXCEPTION WHEN SQLSTATE '22023' THEN v_resultado:=v_resultado||'{"periodo_invalido":"PASS"}'::jsonb; END;
 BEGIN
  PERFORM public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'invalida');
  RAISE EXCEPTION 'Dimensao invalida aceita';
 EXCEPTION WHEN SQLSTATE '22023' THEN v_resultado:=v_resultado||'{"dimensao_invalida":"PASS"}'::jsonb; END;
 PERFORM set_config('request.jwt.claim.sub',v_ausente::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_ausente,'role','authenticated')::text,true);
 BEGIN
  PERFORM public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'total');
  RAISE EXCEPTION 'Usuario inexistente autorizado';
 EXCEPTION WHEN insufficient_privilege THEN v_resultado:=v_resultado||'{"usuario_inexistente":"PASS"}'::jsonb; END;
 IF v_nao_admin IS NOT NULL THEN
  PERFORM set_config('request.jwt.claim.sub',v_nao_admin::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_nao_admin,'role','authenticated')::text,true);
  BEGIN
   PERFORM public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'total');
   RAISE EXCEPTION 'Nao administrador autorizado';
  EXCEPTION WHEN insufficient_privilege THEN v_resultado:=v_resultado||'{"nao_admin":"PASS"}'::jsonb; END;
 ELSE v_resultado:=v_resultado||'{"nao_admin":"NAO_TESTADO_SEM_USUARIO"}'::jsonb; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claims','{}',true);
 BEGIN
  PERFORM public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'total');
  RAISE EXCEPTION 'Sessao ausente autorizada';
 EXCEPTION WHEN insufficient_privilege THEN v_resultado:=v_resultado||'{"sem_sessao":"PASS"}'::jsonb; END;
 RESET ROLE;
 SET LOCAL ROLE anon;
 BEGIN
  PERFORM public.dashboard_drchat_indicadores_diagnostico(v_inicio,v_fim,'total');
  RAISE EXCEPTION 'Anon autorizado';
 EXCEPTION WHEN insufficient_privilege THEN v_resultado:=v_resultado||'{"anon":"PASS"}'::jsonb; END;
 RESET ROLE;
 v_resultado:=v_resultado||jsonb_build_object('inicio',v_inicio,'fim',v_fim,'fuso','America/Sao_Paulo',
 'modo','SQL_COM_CLAIMS_SIMULADAS','jwt_http_real','PENDENTE','publicacao_permitida',false,'cobertura_homologada',false);
 PERFORM set_config('drchat.homologacao.resultado',v_resultado::text,true);
END
$validacao$;
SELECT k AS item,v AS detalhe FROM jsonb_each(current_setting('drchat.homologacao.resultado')::jsonb) AS e(k,v) ORDER BY k;
COMMIT;
