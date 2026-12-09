-- DrChat Fase 7B - diagnostico de somente leitura no Supabase self-hosted.
-- Execute a consulta inteira e exporte o resultado CSV (secao, item, detalhe).
-- Nenhum ID, nome, telefone, mensagem, protocolo ou segredo e retornado.
-- Coorte provisoria de criacao 09/11 a 08/12/2026, horario America/Sao_Paulo.
WITH
lim AS (
 SELECT date '2026-11-09' AS inicio, date '2026-12-08' AS fim,
 timestamptz '2026-05-26 03:00:00+00' AS inicio_hist,
 timestamptz '2026-12-09 03:00:00+00' AS fim_hist,
 statement_timestamp() AS agora
),
base AS (
 SELECT c.id,c.company_id,c.number,c.synced_at,c.created_at,c.updated_at,
 c.start_at,c.end_at,c.first_response_at,c.time_wait,c.time_service,
 c.channel_id,c.channel_name,c.channel_type,c.user_id,c.agent_name,c.bot_id,
 CASE WHEN cardinality(c.status)=1 AND c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS')
      THEN c.status[1] ELSE 'OUTRAS' END AS situacao,
 CASE WHEN c.status IS NULL THEN 'NULO' WHEN cardinality(c.status)=0 THEN 'VAZIO'
      WHEN cardinality(c.status)>1 THEN 'MULTIPLO' WHEN c.status[1] IS NULL THEN 'ELEMENTO_NULO'
      WHEN c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN 'CONHECIDO'
      ELSE 'DESCONHECIDO' END AS qualidade_status,
 CASE WHEN nullif(btrim(c.origin),'') IS NULL THEN 'SEM_ORIGEM'
      WHEN lower(btrim(c.origin))='contato' THEN 'CONTATO'
      WHEN lower(btrim(c.origin))='empresa' THEN 'EMPRESA' ELSE 'OUTRA_ORIGEM' END AS origem,
 CASE WHEN nullif(btrim(c.channel_platform),'') IS NULL THEN 'SEM_PLATAFORMA'
      WHEN lower(btrim(c.channel_platform))='whatsapp' THEN 'WHATSAPP'
      WHEN lower(btrim(c.channel_platform))='webchat' THEN 'WEBCHAT' ELSE 'OUTRA_PLATAFORMA' END AS plataforma,
 CASE WHEN nullif(btrim(c.department_id),'') IS NULL THEN 'SEM_EQUIPE'
      WHEN EXISTS (SELECT 1 FROM drchat.equipes e WHERE e.id=c.department_id AND e.company_id=c.company_id)
        THEN 'EQUIPE_VALIDADA'
      WHEN EXISTS (SELECT 1 FROM drchat.equipes e WHERE e.id=c.department_id)
        THEN 'EMPRESA_DIVERGENTE' ELSE 'EQUIPE_NAO_IDENTIFICADA' END AS equipe
 FROM drchat.conversas c
),
sinc AS (
 SELECT *,
 CASE WHEN isfinite(time_wait) AND time_wait>=interval '0'
       AND extract(year FROM time_wait)=0 AND extract(month FROM time_wait)=0
      THEN extract(epoch FROM time_wait) END AS espera,
 CASE WHEN isfinite(time_service) AND time_service>=interval '0'
       AND extract(year FROM time_service)=0 AND extract(month FROM time_service)=0
      THEN extract(epoch FROM time_service) END AS atendimento,
 CASE WHEN isfinite(created_at) AND isfinite(first_response_at) AND first_response_at>=created_at
      THEN extract(epoch FROM first_response_at-created_at) END AS resposta
 FROM base WHERE synced_at IS NOT NULL
),
amostras AS (
 SELECT 'TODAS_SINCRONIZADAS'::text AS escopo,s.* FROM sinc s
 UNION ALL
 SELECT 'COORTE_PROVISORIA',s.* FROM sinc s CROSS JOIN lim l
 WHERE s.created_at>=l.inicio::timestamp AT TIME ZONE 'America/Sao_Paulo'
 AND s.created_at<(l.fim+1)::timestamp AT TIME ZONE 'America/Sao_Paulo'
),
metricas AS (
 SELECT escopo,count(*) AS registros,count(DISTINCT id) AS iniciadas,
 count(*) FILTER (WHERE situacao='COMPLETED') AS concluidas,
 count(*) FILTER (WHERE situacao='PENDING') AS pendentes,
 count(*) FILTER (WHERE situacao='IN_PROGRESS') AS andamento,
 count(*) FILTER (WHERE situacao='OUTRAS') AS outras,
 count(espera) AS tme_n,sum(espera) AS tme_soma_seg,avg(espera) AS tme_media_seg,
 count(atendimento) FILTER (WHERE situacao='COMPLETED') AS tma_n,
 sum(atendimento) FILTER (WHERE situacao='COMPLETED') AS tma_soma_seg,
 avg(atendimento) FILTER (WHERE situacao='COMPLETED') AS tma_media_seg,
 count(resposta) AS resposta_n,sum(resposta) AS resposta_soma_seg,avg(resposta) AS resposta_media_seg
 FROM amostras GROUP BY escopo
),
escopos AS (SELECT unnest(ARRAY['TODAS_SINCRONIZADAS','COORTE_PROVISORIA']) AS escopo),
runs_ok AS (
 SELECT stream,window_start,window_end,
 max(window_end) OVER (PARTITION BY stream ORDER BY window_start,window_end,run_id
 ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS fim_anterior
 FROM drchat.sync_runs WHERE status='succeeded'
),
cobertura AS (
 SELECT stream,min(window_start) AS primeira,max(window_end) AS ultima,
 count(*) FILTER (WHERE fim_anterior IS NOT NULL AND window_start>fim_anterior) AS lacunas
 FROM runs_ok GROUP BY stream
),
auditoria AS (
 SELECT stream,count(*) AS execucoes,
 count(*) FILTER (WHERE status='succeeded') AS sucesso,
 count(*) FILTER (WHERE status='failed') AS falha,
 count(*) FILTER (WHERE status='running') AS em_execucao,
 coalesce(sum(records_read) FILTER (WHERE status='succeeded'),0) AS lidos,
 coalesce(sum(records_written) FILTER (WHERE status='succeeded'),0) AS gravados,
 coalesce(sum(records_skipped_equal) FILTER (WHERE status='succeeded'),0) AS iguais,
 coalesce(sum(records_skipped_newer) FILTER (WHERE status='succeeded'),0) AS mais_recentes,
 count(*) FILTER (WHERE status='succeeded' AND
 (records_expected IS DISTINCT FROM records_read OR
 records_read IS DISTINCT FROM records_written+records_skipped_equal+records_skipped_newer)) AS divergencias
 FROM drchat.sync_runs GROUP BY stream
)
SELECT '01_CONTEXTO' AS secao,'periodo' AS item,jsonb_build_object(
 'inicio_local',inicio,'fim_local_inclusivo',fim,'consulta_utc',agora AT TIME ZONE 'UTC',
 'fuso','America/Sao_Paulo','natureza','DIAGNOSTICO_PROVISORIO') AS detalhe FROM lim
UNION ALL
SELECT '02_VOLUME','conversas',jsonb_build_object(
 'total',count(*),'ids_distintos',count(DISTINCT id),'duplicados',count(*)-count(DISTINCT id),
 'sincronizadas',count(synced_at),'legadas',count(*) FILTER (WHERE synced_at IS NULL),
 'empresas_distintas',count(DISTINCT company_id),
 'protocolos_preenchidos',count(nullif(btrim(number),'')),
 'protocolos_distintos_por_empresa',count(DISTINCT (company_id,number)) FILTER (WHERE nullif(btrim(number),'') IS NOT NULL),
 'primeira_criacao_sinc',min(created_at) FILTER (WHERE synced_at IS NOT NULL),
 'ultima_criacao_sinc',max(created_at) FILTER (WHERE synced_at IS NOT NULL),
 'ultima_atualizacao_sinc',max(updated_at) FILTER (WHERE synced_at IS NOT NULL)) FROM base
UNION ALL
SELECT '02_VOLUME','equipes',jsonb_build_object('total',count(*),'ids_distintos',count(DISTINCT id),
 'empresas_distintas',count(DISTINCT company_id)) FROM drchat.equipes
UNION ALL
SELECT '03_STATUS',situacao,jsonb_build_object('quantidade',count(*)) FROM sinc GROUP BY situacao
UNION ALL
SELECT '04_QUALIDADE_STATUS',qualidade_status,jsonb_build_object('quantidade',count(*)) FROM sinc GROUP BY qualidade_status
UNION ALL
SELECT '05_DATAS','integridade',jsonb_build_object(
 'criacao_nula',count(*) FILTER (WHERE created_at IS NULL),
 'atualizacao_nula',count(*) FILTER (WHERE updated_at IS NULL),
 'criacao_apos_atualizacao',count(*) FILTER (WHERE created_at>updated_at),
 'criacao_futura',count(*) FILTER (WHERE created_at>statement_timestamp()),
 'inicio_antes_criacao',count(*) FILTER (WHERE start_at<created_at),
 'fim_antes_inicio',count(*) FILTER (WHERE end_at<start_at),
 'fim_antes_criacao',count(*) FILTER (WHERE end_at<created_at),
 'resposta_antes_criacao',count(*) FILTER (WHERE first_response_at<created_at),
 'resposta_apos_fim',count(*) FILTER (WHERE first_response_at>end_at),
 'concluidas_sem_fim',count(*) FILTER (WHERE situacao='COMPLETED' AND end_at IS NULL),
 'nao_concluidas_com_fim',count(*) FILTER (WHERE situacao IN ('PENDING','IN_PROGRESS') AND end_at IS NOT NULL),
 'timestamps_nao_finitos',count(*) FILTER (WHERE NOT isfinite(created_at) OR NOT isfinite(updated_at)
 OR NOT isfinite(start_at) OR NOT isfinite(end_at) OR NOT isfinite(first_response_at))) FROM sinc
UNION ALL
SELECT '06_DURACOES','time_wait',jsonb_build_object('total',count(*),'nulos',count(*)-count(time_wait),
 'validos',count(espera),'negativos',count(*) FILTER (WHERE time_wait<interval '0'),
 'invalidos_nao_nulos',count(time_wait)-count(espera),'zeros',count(*) FILTER (WHERE espera=0),
 'acima_24h',count(*) FILTER (WHERE espera>86400),'max_segundos',max(espera)) FROM sinc
UNION ALL
SELECT '06_DURACOES','time_service',jsonb_build_object('total',count(*),'nulos',count(*)-count(time_service),
 'validos',count(atendimento),'negativos',count(*) FILTER (WHERE time_service<interval '0'),
 'invalidos_nao_nulos',count(time_service)-count(atendimento),'zeros',count(*) FILTER (WHERE atendimento=0),
 'acima_24h',count(*) FILTER (WHERE atendimento>86400),'max_segundos',max(atendimento),
 'concluidas_sem_duracao_valida',count(*) FILTER (WHERE situacao='COMPLETED' AND atendimento IS NULL)) FROM sinc
UNION ALL
SELECT '06_DURACOES','primeira_resposta',jsonb_build_object('total',count(*),'ausentes',count(*)-count(first_response_at),
 'validos',count(resposta),'invalidos_nao_nulos',count(first_response_at)-count(resposta),
 'zeros',count(*) FILTER (WHERE resposta=0),'acima_24h',count(*) FILTER (WHERE resposta>86400),'max_segundos',max(resposta)) FROM sinc
UNION ALL
SELECT '07_EQUIPE',equipe,jsonb_build_object('quantidade',count(*)) FROM sinc GROUP BY equipe
UNION ALL
SELECT '08_ORIGEM',origem,jsonb_build_object('quantidade',count(*),'espera_observada',count(espera),
 'resposta_observada',count(resposta),'concluidas',count(*) FILTER (WHERE situacao='COMPLETED')) FROM sinc GROUP BY origem
UNION ALL
SELECT '09_PLATAFORMA',plataforma,jsonb_build_object('quantidade',count(*)) FROM sinc GROUP BY plataforma
UNION ALL
SELECT '10_CAMPOS','cobertura',jsonb_build_object('total',count(*),
 'canal_id_presente',count(nullif(btrim(channel_id),'')),
 'canais_distintos',count(DISTINCT (company_id,channel_id)) FILTER (WHERE nullif(btrim(channel_id),'') IS NOT NULL),
 'canal_nome_presente',count(nullif(btrim(channel_name),'')),
 'tipo_canal_presente',count(nullif(btrim(channel_type),'')),
 'atendente_id_presente',count(nullif(btrim(user_id),'')),
 'atendente_nome_presente',count(nullif(btrim(agent_name),'')),
 'bot_id_presente',count(nullif(btrim(bot_id),'')),
 'bot_e_atendente_presentes',count(*) FILTER (WHERE nullif(btrim(bot_id),'') IS NOT NULL AND nullif(btrim(user_id),'') IS NOT NULL)) FROM sinc
UNION ALL
SELECT '11_COORTE_METRICAS',e.escopo,jsonb_build_object(
 'registros',coalesce(m.registros,0),'iniciadas',coalesce(m.iniciadas,0),
 'concluidas',coalesce(m.concluidas,0),'pendentes',coalesce(m.pendentes,0),'em_andamento',coalesce(m.andamento,0),'outras',coalesce(m.outras,0),
 'taxa_conclusao_pct',100.0*m.concluidas/nullif(m.iniciadas,0),
 'tme_n',coalesce(m.tme_n,0),'tme_soma_seg',m.tme_soma_seg,'tme_media_seg',m.tme_media_seg,
 'tma_n',coalesce(m.tma_n,0),'tma_soma_seg',m.tma_soma_seg,'tma_media_seg',m.tma_media_seg,
 'resposta_n',coalesce(m.resposta_n,0),'resposta_soma_seg',m.resposta_soma_seg,'resposta_media_seg',m.resposta_media_seg,
 'aviso','NAO HOMOLOGADO - COBERTURA PARCIAL POSSIVEL')
 FROM escopos e LEFT JOIN metricas m USING(escopo)
UNION ALL
SELECT '12_COBERTURA_MENSAL',to_char(created_at AT TIME ZONE 'America/Sao_Paulo','YYYY-MM'),
 jsonb_build_object('quantidade_importada',count(*),'dias_com_registros',count(DISTINCT (created_at AT TIME ZONE 'America/Sao_Paulo')::date))
 FROM sinc WHERE isfinite(created_at) GROUP BY 2
UNION ALL
SELECT '13_CHECKPOINT',s.stream,jsonb_build_object('checkpoint',s.checkpoint_at,'last_success_at',s.last_success_at,
 'lease_livre',s.lease_token IS NULL,'lease_expirada',coalesce(s.lease_expires_at<=l.agora,false),
 'historico_no_limite',s.stream='conversas_historico' AND s.checkpoint_at=l.fim_hist,
 'atraso_incremental_seg',CASE WHEN s.stream='conversas_incremental' AND s.checkpoint_at IS NOT NULL THEN extract(epoch FROM l.agora-s.checkpoint_at) END)
 FROM drchat.sync_state s CROSS JOIN lim l
UNION ALL
SELECT '14_AUDITORIA',s.stream,jsonb_build_object(
 'execucoes',coalesce(a.execucoes,0),'sucesso',coalesce(a.sucesso,0),'falha',coalesce(a.falha,0),
 'em_execucao',coalesce(a.em_execucao,0),'lidos',coalesce(a.lidos,0),'gravados',coalesce(a.gravados,0),
 'iguais',coalesce(a.iguais,0),'mais_recentes',coalesce(a.mais_recentes,0),'divergencias',coalesce(a.divergencias,0),
 'primeira_janela',c.primeira,'ultima_janela',c.ultima,'lacunas',coalesce(c.lacunas,0),
 'inicio_historico_confirmado',CASE WHEN s.stream='conversas_historico' AND c.primeira IS NOT NULL THEN c.primeira=l.inicio_hist END,
 'checkpoint_igual_ultima_janela',CASE WHEN s.stream<>'conversas_piloto' AND c.ultima IS NOT NULL THEN s.checkpoint_at IS NOT DISTINCT FROM c.ultima END)
 FROM drchat.sync_state s LEFT JOIN auditoria a USING(stream) LEFT JOIN cobertura c USING(stream) CROSS JOIN lim l
UNION ALL
SELECT '15_TIPOS',table_name||'.'||column_name,jsonb_build_object('tipo',data_type,'udt',udt_name,'nullable',is_nullable)
 FROM information_schema.columns WHERE table_schema='drchat' AND table_name IN ('conversas','equipes','sync_state','sync_runs')
UNION ALL
SELECT '16_SEGURANCA',c.relname,jsonb_build_object('rls',c.relrowsecurity,
 'anon_select',has_table_privilege('anon',c.oid,'SELECT'),
 'authenticated_select',has_table_privilege('authenticated',c.oid,'SELECT'),
 'service_role_select',has_table_privilege('service_role',c.oid,'SELECT'))
 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='drchat' AND c.relname IN ('conversas','equipes','sync_state','sync_runs')
ORDER BY secao,item;
