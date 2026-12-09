-- 7C.2: posflight somente leitura, executar APOS instalacao autorizada das duas RPCs.
-- Exportar CSV. Nao retorna usuarios, IDs individuais, mensagens ou credenciais.
-- Este script confere metadados e uma referencia independente; nao simula JWT real.
WITH alvo AS (
 SELECT 'public'::text AS esquema,'dashboard_drchat_indicadores_diagnostico'::text AS nome,false AS definer
 UNION ALL SELECT 'dashboard_private','drchat_indicadores_diagnostico',true
), funcoes AS (
 SELECT a.*, to_regprocedure(format('%I.%I(date,date,text,text[])',a.esquema,a.nome))::oid AS oid
 FROM alvo a
), referencia AS (
 SELECT c.status,c.time_wait,c.time_service,c.created_at,c.first_response_at
 FROM drchat.conversas c
 WHERE c.synced_at IS NOT NULL
 AND c.created_at>=timestamp '2026-05-26 00:00:00' AT TIME ZONE 'America/Sao_Paulo'
 AND c.created_at<timestamp '2026-06-01 00:00:00' AT TIME ZONE 'America/Sao_Paulo'
), normalizada AS (
 SELECT CASE WHEN cardinality(status)=1 AND status[1] IN ('COMPLETED','PENDING','IN_PROGRESS')
        THEN status[1] ELSE 'OUTRAS' END AS situacao,
 CASE WHEN isfinite(time_wait) AND time_wait>=interval '0'
 AND extract(year FROM time_wait)=0 AND extract(month FROM time_wait)=0 THEN extract(epoch FROM time_wait) END AS espera,
 CASE WHEN isfinite(time_service) AND time_service>=interval '0'
 AND extract(year FROM time_service)=0 AND extract(month FROM time_service)=0 THEN extract(epoch FROM time_service) END AS atendimento,
 CASE WHEN isfinite(first_response_at) AND isfinite(created_at) AND first_response_at>=created_at
 THEN extract(epoch FROM first_response_at-created_at) END AS resposta
 FROM referencia
)
SELECT '01_RPC' AS secao,f.esquema||'.'||f.nome AS item,jsonb_build_object(
 'existe',f.oid IS NOT NULL,
 'definer_esperado',f.definer,'definer_real',p.prosecdef,'owner',r.rolname,
 'owner_superuser',r.rolsuper,'owner_bypassrls',r.rolbypassrls,
 'retorno',pg_get_function_result(p.oid),'volatilidade',p.provolatile,'config',p.proconfig,
 'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),
 'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',p.oid,'EXECUTE'),
 'public_execute',EXISTS(SELECT 1 FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE'),
 'documentada',obj_description(p.oid,'pg_proc') IS NOT NULL) AS detalhe
FROM funcoes f LEFT JOIN pg_catalog.pg_proc p ON p.oid=f.oid LEFT JOIN pg_catalog.pg_roles r ON r.oid=p.proowner
UNION ALL
SELECT '02_TABELAS',n.nspname||'.'||c.relname,jsonb_build_object(
 'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'),
 'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'service_role_select',has_table_privilege('service_role',c.oid,'SELECT'),
 'pk_colunas',coalesce((SELECT jsonb_agg(a.attname ORDER BY x.ord)
 FROM pg_catalog.pg_constraint k CROSS JOIN LATERAL unnest(k.conkey) WITH ORDINALITY x(num,ord)
 JOIN pg_catalog.pg_attribute a ON a.attrelid=k.conrelid AND a.attnum=x.num
 WHERE k.conrelid=c.oid AND k.contype='p'),'[]'::jsonb))
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state')
UNION ALL
SELECT '03_ESCOPO','empresas',jsonb_build_object('quantidade',count(*),'vazias',count(*) FILTER(WHERE company_id IS NULL OR btrim(company_id)=''))
FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) e
UNION ALL
SELECT '04_AUTH','perfis',jsonb_build_object(
 'admins',count(*) FILTER(WHERE raw_app_meta_data->>'dashboard_role'='admin'),
 'gestores',count(*) FILTER(WHERE raw_app_meta_data->>'dashboard_role'='manager'))
FROM auth.users
UNION ALL
SELECT '05_REFERENCIA','26 a 31/05/2026 - provisoria',jsonb_build_object(
 'iniciadas',count(*),'concluidas',count(*) FILTER(WHERE situacao='COMPLETED'),
 'pendentes',count(*) FILTER(WHERE situacao='PENDING'),
 'em_andamento',count(*) FILTER(WHERE situacao='IN_PROGRESS'),'outras',count(*) FILTER(WHERE situacao='OUTRAS'),
 'tme_n',count(espera),'tme_soma_seg',sum(espera),
 'tma_n',count(atendimento) FILTER(WHERE situacao='COMPLETED'),
 'tma_soma_seg',sum(atendimento) FILTER(WHERE situacao='COMPLETED'),
 'resposta_n',count(resposta),'resposta_soma_seg',sum(resposta),
 'aviso','COBERTURA NAO HOMOLOGADA')
FROM normalizada
UNION ALL
SELECT '06_CHECKPOINT',stream,jsonb_build_object('checkpoint',checkpoint_at,'lease_livre',lease_token IS NULL)
FROM drchat.sync_state
ORDER BY secao,item;
