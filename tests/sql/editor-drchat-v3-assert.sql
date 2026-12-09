-- CI efemero somente; todas as gravacoes de teste revertidas.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
DO $test$
DECLARE
 v_id uuid := '00000000-0000-4000-8000-000000000030';
 v_base jsonb := '[{"id":"drchat1","kind":"bar","title":"DrChat","x":0,"y":0,"w":6,"h":4,"source":"drchat_conversas","metric":"iniciadas","chartOrientation":"horizontal","text":"","drchatConfig":{"version":1,"range":{"start":"2026-05-26","end":"2026-05-31"},"selection":{"mode":"selected","ids":["team-a","equipe B"]},"dimension":"equipe","sortBy":"metric","direction":"desc","limit":10}}]'::jsonb;
 v_bad jsonb; v_rev bigint; v_saved jsonb; v_kpi jsonb;
BEGIN
 SELECT revisao INTO v_rev FROM public.dashboard_editor_layout_ler(v_id);
 IF v_rev IS DISTINCT FROM 4 THEN RAISE EXCEPTION 'Base V2 divergente'; END IF;
 SELECT revisao,blocos INTO v_rev,v_saved FROM public.dashboard_editor_layout_salvar(v_id,4,v_base);
 IF v_rev IS DISTINCT FROM 5 OR v_saved IS DISTINCT FROM v_base THEN RAISE EXCEPTION 'V3 nao persistido'; END IF;
 SELECT revisao,blocos INTO v_rev,v_saved FROM public.dashboard_editor_layout_ler(v_id);
 IF v_rev IS DISTINCT FROM 5 OR v_saved IS DISTINCT FROM v_base THEN RAISE EXCEPTION 'Leitura V3 divergente'; END IF;
 FOR v_bad IN SELECT value FROM jsonb_array_elements(jsonb_build_array(
   v_base #- '{0,drchatConfig}',
   jsonb_set(v_base,'{0,source}','"listar_filas"'),
   jsonb_set(v_base,'{0,kind}','"line"'),
   jsonb_set(v_base,'{0,metric}','"agent_name"'),
   jsonb_set(v_base,'{0,drchatConfig,version}','2'),
   jsonb_set(v_base,'{0,drchatConfig,range,end}','"2026-06-31"'),
   jsonb_set(v_base,'{0,drchatConfig,range,start}','"2026-05-25"'),
   jsonb_set(v_base,'{0,drchatConfig,range,end}','"2099-01-01"'),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}','["a","a"]'),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}','[1]'),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}','[" a"]'),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}','[]'),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}',jsonb_build_array(repeat('x',129))),
   jsonb_set(v_base,'{0,drchatConfig,selection,ids}',(SELECT jsonb_agg(i::text||repeat('á',125)) FROM generate_series(1,100) i)),
   jsonb_set(v_base,'{0,drchatConfig,sortBy}','null'),
   jsonb_set(v_base,'{0,drchatConfig,limit}','"10"'),
   jsonb_set(v_base,'{0,drchatConfig,sql}','"SELECT 1"'),
   jsonb_set(v_base,'{0,drchatConfig,dimension}','"total"'),
   jsonb_set(v_base,'{0,kind}','"kpi"'),
   jsonb_set(v_base,'{0,queueConfig}','{}'),
   v_base||jsonb_set(v_base,'{0,id}','"drchat2"')
 )) LOOP
  BEGIN
   PERFORM 1 FROM public.dashboard_editor_layout_salvar(v_id,5,v_bad);
   RAISE EXCEPTION 'V3 invalido aceito';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
 END LOOP;
 BEGIN
  PERFORM 1 FROM public.dashboard_editor_layout_salvar(v_id,4,v_base);
  RAISE EXCEPTION 'CAS nao bloqueou revisao antiga';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 BEGIN
  PERFORM 1 FROM public.dashboard_editor_layout_salvar(v_id,5,v_base);
  RAISE EXCEPTION 'Gestor conseguiu gravar V3';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 v_kpi:=jsonb_set(jsonb_set(v_base,'{0,kind}','"kpi"'),'{0,drchatConfig}',
 '{"version":1,"range":{"start":"2026-05-26","end":"2026-05-31"},"selection":{"mode":"all"},"dimension":"total"}');
 SELECT revisao,blocos INTO v_rev,v_saved FROM public.dashboard_editor_layout_salvar(v_id,5,v_kpi);
 IF v_rev IS DISTINCT FROM 6 OR v_saved IS DISTINCT FROM v_kpi THEN RAISE EXCEPTION 'KPI V3 invalido'; END IF;
END
$test$;
RESET ROLE;
DO $check$
BEGIN
 IF (SELECT count(*) FROM dashboard_catalog.auditoria WHERE acao='salvar_layout_rascunho' AND objeto_id='00000000-0000-4000-8000-000000000030')<>6
 OR has_table_privilege('authenticated','dashboard_catalog.editor_layout_rascunhos','SELECT,INSERT,UPDATE,DELETE')
 OR has_function_privilege('anon','public.dashboard_editor_layout_salvar(uuid,bigint,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'Auditoria ou grants V3 divergentes'; END IF;
END
$check$;
ROLLBACK;
\echo 'SQL_EDITOR_DRCHAT_V3_PASSED'
