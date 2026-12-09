-- CI descartavel, depois de 7C.4 e homologacao funcional.
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $test$
DECLARE j jsonb;
BEGIN
 j:=public.dashboard_drchat_equipes_administrativas();
 IF jsonb_array_length(j)<>3 OR NOT j @> '[{"id":"c","nome":"Equipe C"}]'::jsonb
 THEN RAISE EXCEPTION 'Equipe sem movimento deve aparecer no catalogo'; END IF;
 PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
 BEGIN
  PERFORM public.dashboard_drchat_equipes_administrativas();
  RAISE EXCEPTION 'Gestor autorizado indevidamente';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
INSERT INTO drchat.equipes VALUES ('other','other-company','Outra empresa');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $test$
BEGIN
 BEGIN
  PERFORM public.dashboard_drchat_equipes_administrativas();
  RAISE EXCEPTION 'Multitenant nao homologado autorizado';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$test$;
RESET ROLE;
DO $test$
BEGIN
 IF has_function_privilege('anon','public.dashboard_drchat_equipes_administrativas()','EXECUTE')
 OR has_function_privilege('service_role','public.dashboard_drchat_equipes_administrativas()','EXECUTE')
 OR has_function_privilege('anon','dashboard_private.drchat_equipes_administrativas()','EXECUTE')
 OR has_table_privilege('authenticated','drchat.equipes','SELECT')
 OR NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_roles r ON r.oid=p.proowner
  WHERE p.oid='dashboard_private.drchat_equipes_administrativas()'::regprocedure AND r.rolname='drchat_dashboard_reader')
 THEN RAISE EXCEPTION 'Grants de equipes incorretos'; END IF;
END
$test$;
ROLLBACK;
SELECT 'PASS - equipes incluindo sem movimento, RBAC e empresa unica' AS resultado;
