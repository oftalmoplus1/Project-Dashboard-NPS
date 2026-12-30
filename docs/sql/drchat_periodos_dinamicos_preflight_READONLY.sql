-- Somente leitura, Supabase self-hosted do Dashboard. Exportar CSV completo.
-- Diagnostico de cobertura, nao certifica completude da origem nem autoriza publicacao.
-- Sem identificadores, nomes, protocolos, mensagens ou segredos.
WITH limites AS (
 SELECT statement_timestamp() agora,
 (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date hoje
), janela AS (
 SELECT agora,hoje,greatest(date '2026-11-09',hoje-89) inicio FROM limites
), empresas AS (
 SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes
), escopo AS (
 SELECT count(*) AS empresas,
 count(*)=1 AND count(*) FILTER(WHERE nullif(btrim(company_id),'') IS NULL)=0 AS ok
 FROM empresas
), base AS (
 SELECT (c.created_at AT TIME ZONE 'America/Sao_Paulo')::date dia,
 c.id,c.synced_at,
 CASE WHEN cardinality(c.status)=1 AND c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS')
 THEN c.status[1] ELSE 'OUTRAS' END situacao,
 CASE WHEN lower(btrim(c.origin)) IN ('contato','empresa') THEN lower(btrim(c.origin))
 WHEN nullif(btrim(c.origin),'') IS NULL THEN 'sem_origem' ELSE 'outra_origem' END origem,
 CASE WHEN lower(btrim(c.channel_platform)) IN ('whatsapp','webchat') THEN lower(btrim(c.channel_platform))
 WHEN nullif(btrim(c.channel_platform),'') IS NULL THEN 'sem_plataforma' ELSE 'outra_plataforma' END plataforma
 FROM drchat.conversas c CROSS JOIN janela j CROSS JOIN escopo e
 WHERE e.ok AND c.created_at >= j.inicio::timestamp AT TIME ZONE 'America/Sao_Paulo'
 AND c.created_at < j.agora
), dias AS (
 SELECT j.inicio+g.n AS dia FROM janela j
 CROSS JOIN LATERAL generate_series(0,j.hoje-j.inicio) g(n)
), diarios AS (
 SELECT dia,count(*) registros,count(DISTINCT id) ids_distintos,count(synced_at) sincronizadas,
 count(*) FILTER(WHERE synced_at IS NULL) nao_sincronizadas,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND situacao='COMPLETED') concluidas,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND situacao='PENDING') pendentes,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND situacao='IN_PROGRESS') andamento,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND situacao='OUTRAS') outras,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND origem='contato') contato,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND origem='empresa') empresa,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND origem='sem_origem') sem_origem,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND origem='outra_origem') outra_origem,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND plataforma='whatsapp') whatsapp,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND plataforma='webchat') webchat,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND plataforma='sem_plataforma') sem_plataforma,
 count(*) FILTER(WHERE synced_at IS NOT NULL AND plataforma='outra_plataforma') outra_plataforma
 FROM base GROUP BY dia
), runs_ok AS (
 SELECT stream,window_start,window_end,
 max(window_end) OVER(PARTITION BY stream ORDER BY window_start,window_end,run_id
 ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) fim_anterior
 FROM drchat.sync_runs WHERE status='succeeded'
 AND stream IN ('conversas_historico','conversas_incremental')
), cobertura AS (
 SELECT stream,min(window_start) primeira,max(window_end) ultima,
 count(*) FILTER(WHERE fim_anterior IS NOT NULL AND window_start>fim_anterior) lacunas,
 count(*) FILTER(WHERE window_start IS NULL OR window_end IS NULL OR window_start>=window_end) janelas_invalidas
 FROM runs_ok GROUP BY stream
), auditoria AS (
 SELECT stream,count(*) execucoes,
 count(*) FILTER(WHERE status='succeeded') sucesso,
 count(*) FILTER(WHERE status='failed') falha,
 count(*) FILTER(WHERE status='running') em_execucao,
 count(*) FILTER(WHERE status='succeeded' AND
 (records_expected IS DISTINCT FROM records_read OR
 records_read IS DISTINCT FROM records_written+records_skipped_equal+records_skipped_newer)) divergencias
 FROM drchat.sync_runs WHERE stream IN ('conversas_historico','conversas_incremental') GROUP BY stream
), funcoes(assinatura) AS (VALUES
 ('public.dashboard_drchat_native_listar()'),
 ('public.dashboard_drchat_indicador_operacional(uuid,uuid,text)'),
 ('dashboard_catalog.drchat_resolver_componente_operacional(uuid,uuid,text)')
)
SELECT '01_CONTEXTO' secao,'escopo' item,jsonb_build_object(
 'inicio_local',j.inicio,'hoje_local',j.hoje,'consultado_em',j.agora,
 'empresa_unica',e.ok,'empresas',e.empresas,'hoje_parcial',true) detalhe
 FROM janela j CROSS JOIN escopo e
UNION ALL
SELECT '02_SYNC',s.stream,jsonb_build_object('checkpoint',s.checkpoint_at,
 'atraso_min',round(extract(epoch FROM j.agora-s.checkpoint_at)/60,2),
 'reserva_ativa',coalesce(s.lease_expires_at>j.agora,false))
 FROM drchat.sync_state s CROSS JOIN janela j
 WHERE s.stream IN ('conversas_historico','conversas_incremental')
UNION ALL
SELECT '03_JANELAS',a.stream,to_jsonb(a)-'stream'||jsonb_build_object(
 'primeira',c.primeira,'ultima',c.ultima,'lacunas',c.lacunas,'janelas_invalidas',c.janelas_invalidas)
 FROM auditoria a LEFT JOIN cobertura c USING(stream)
UNION ALL
SELECT '04_DIA',d.dia::text,jsonb_build_object(
 'dia_parcial',d.dia=j.hoje,'dia_com_registros',a.dia IS NOT NULL,
 'registros_observados',coalesce(a.registros,0),
 'cobertura_origem_comprovada',false)
 ||coalesce(to_jsonb(a)-'dia','{}'::jsonb)
 FROM dias d CROSS JOIN janela j LEFT JOIN diarios a USING(dia)
UNION ALL
SELECT '05_QUALIDADE','datas',jsonb_build_object(
 'criacao_nula',count(*) FILTER(WHERE created_at IS NULL),
 'criacao_nao_finita',count(*) FILTER(WHERE NOT isfinite(created_at)),
 'criacao_futura',count(*) FILTER(WHERE created_at>statement_timestamp()),
 'primeira_criacao_sinc',min(created_at) FILTER(WHERE synced_at IS NOT NULL AND isfinite(created_at)),
 'ultima_criacao_sinc',max(created_at) FILTER(WHERE synced_at IS NOT NULL AND isfinite(created_at)))
 FROM drchat.conversas
UNION ALL
SELECT '06_RPC',f.assinatura,jsonb_build_object('existe',p.oid IS NOT NULL,
 'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE'),
 'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),
 'service_role_execute',has_function_privilege('service_role',p.oid,'EXECUTE'),
 'definer',p.prosecdef,'hash_lf',md5(replace(p.prosrc,E'\r\n',E'\n')))
 FROM funcoes f LEFT JOIN pg_proc p ON p.oid=to_regprocedure(f.assinatura)
ORDER BY secao,item;
