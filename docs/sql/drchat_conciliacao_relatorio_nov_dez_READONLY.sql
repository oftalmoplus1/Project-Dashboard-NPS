-- DrChat: conciliacao de somente leitura, Supabase self-hosted.
-- Referencia: CSV Relatorio de atendimentos - Sheet1.csv, 09/11 a 08/12/2026
-- 24989 protocolos distintos apos remover 2 duplicatas identicas.
-- A exportacao e anterior ao snapshot atual; status e duracoes podem mudar.
-- Sem IDs, nomes, telefones, protocolos ou registros individuais.
WITH limites AS (
 SELECT timestamp '2026-11-09 00:00:00' AT TIME ZONE 'America/Sao_Paulo' AS de,
        timestamp '2026-12-09 00:00:00' AT TIME ZONE 'America/Sao_Paulo' AS ate
), referencia(dimensao,grupo,iniciadas,concluidas,pendentes,em_andamento,outras,tme_n,tme_soma_seg,tma_n,tma_soma_seg,resposta_n,resposta_soma_seg) AS (
 VALUES
 ('total','total',24989,24592,237,160,0,625,19011699::numeric,24592,776994658::numeric,1483,22227120::numeric),
 ('origem','contato',14203,13834,234,135,0,625,19011699,13834,592377254,635,21090900),
 ('origem','empresa',10786,10758,3,25,0,0,NULL,10758,184617404,848,1136220),
 ('plataforma','webchat',5431,5109,228,94,0,492,16068778,5109,447919248,500,17803380),
 ('plataforma','whatsapp',19558,19483,9,66,0,133,2942921,19483,329075410,983,4423740)
), base AS (
 SELECT CASE WHEN cardinality(c.status)=1 AND c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN c.status[1] ELSE 'OUTRAS' END AS situacao,
 CASE WHEN lower(btrim(c.origin)) IN ('contato','empresa') THEN lower(btrim(c.origin)) WHEN nullif(btrim(c.origin),'') IS NULL THEN 'sem_origem' ELSE 'outra_origem' END AS origem,
 CASE WHEN lower(btrim(c.channel_platform)) IN ('whatsapp','webchat') THEN lower(btrim(c.channel_platform)) WHEN nullif(btrim(c.channel_platform),'') IS NULL THEN 'sem_plataforma' ELSE 'outra_plataforma' END AS plataforma,
 CASE WHEN isfinite(c.time_wait) AND c.time_wait>=interval '0' AND extract(year FROM c.time_wait)=0 AND extract(month FROM c.time_wait)=0 THEN extract(epoch FROM c.time_wait)::numeric END AS espera,
 CASE WHEN isfinite(c.time_service) AND c.time_service>=interval '0' AND extract(year FROM c.time_service)=0 AND extract(month FROM c.time_service)=0 THEN extract(epoch FROM c.time_service)::numeric END AS atendimento,
 CASE WHEN isfinite(c.first_response_at) AND isfinite(c.created_at) AND c.first_response_at>=c.created_at THEN extract(epoch FROM c.first_response_at-c.created_at)::numeric END AS resposta,
 c.time_wait IS NOT NULL AS espera_preenchida,c.time_service IS NOT NULL AS atendimento_preenchido,
 c.first_response_at IS NOT NULL AS resposta_preenchida,
 c.start_at IS NOT NULL AS inicio_preenchido,c.start_at=c.created_at AS inicio_igual_criacao,
 c.synced_at IS NOT NULL AS sincronizada
 FROM drchat.conversas c CROSS JOIN limites l
 WHERE c.created_at>=l.de AND c.created_at<l.ate
), grupos AS (
 SELECT b.*,g.dimensao,g.grupo FROM base b
 CROSS JOIN LATERAL (VALUES ('total','total'),('origem',b.origem),('plataforma',b.plataforma)) g(dimensao,grupo)
 WHERE b.sincronizada
), atual AS (
 SELECT dimensao,grupo,count(*) iniciadas,
 count(*) FILTER(WHERE situacao='COMPLETED') concluidas,
 count(*) FILTER(WHERE situacao='PENDING') pendentes,
 count(*) FILTER(WHERE situacao='IN_PROGRESS') em_andamento,
 count(*) FILTER(WHERE situacao='OUTRAS') outras,
 count(espera) tme_n,sum(espera) tme_soma_seg,
 count(atendimento) FILTER(WHERE situacao='COMPLETED') tma_n,
 sum(atendimento) FILTER(WHERE situacao='COMPLETED') tma_soma_seg,
 count(resposta) resposta_n,sum(resposta) resposta_soma_seg
 FROM grupos GROUP BY dimensao,grupo
), comparacao AS (
 SELECT coalesce(r.dimensao,a.dimensao) dimensao,coalesce(r.grupo,a.grupo) grupo,
 to_jsonb(r)-'dimensao'-'grupo' AS relatorio,
 to_jsonb(a)-'dimensao'-'grupo' AS supabase,
 CASE WHEN r.grupo IS NOT NULL AND a.grupo IS NOT NULL THEN
 jsonb_build_object('iniciadas',a.iniciadas-r.iniciadas,'concluidas',a.concluidas-r.concluidas,
 'pendentes',a.pendentes-r.pendentes,'em_andamento',a.em_andamento-r.em_andamento,'outras',a.outras-r.outras,
 'tme_n',a.tme_n-r.tme_n,'tme_soma_seg',a.tme_soma_seg-r.tme_soma_seg,
 'tma_n',a.tma_n-r.tma_n,'tma_soma_seg',a.tma_soma_seg-r.tma_soma_seg,
 'resposta_n',a.resposta_n-r.resposta_n,'resposta_soma_seg',a.resposta_soma_seg-r.resposta_soma_seg) END AS diferenca
 FROM referencia r FULL JOIN atual a USING(dimensao,grupo)
), empresas AS (
 SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes
)
SELECT '01_AMBIENTE' AS secao,'snapshot' AS item,jsonb_build_object(
 'consultado_em',statement_timestamp(),'inicio','2026-11-09','fim','2026-12-08','fuso','America/Sao_Paulo',
 'empresas',(SELECT count(*) FROM empresas),'empresa_invalida',(SELECT count(*) FROM empresas WHERE nullif(btrim(company_id),'') IS NULL),
 'historico',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_historico'),
 'incremental',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'atraso_incremental_min',(SELECT round(extract(epoch FROM statement_timestamp()-checkpoint_at)/60,2) FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'reservas_ativas',(SELECT count(*) FROM drchat.sync_state WHERE lease_expires_at>statement_timestamp()),
 'nao_sincronizadas_no_recorte',(SELECT count(*) FROM base WHERE NOT sincronizada),
 'publicacao_permitida',false) AS detalhe
UNION ALL
SELECT '02_CONCILIACAO',dimensao||':'||grupo,jsonb_build_object('relatorio',relatorio,'supabase',supabase,'diferenca',diferenca) FROM comparacao
UNION ALL
SELECT '03_QUALIDADE',dimensao||':'||grupo,jsonb_build_object(
 'observadas',count(*),'espera_ausente',count(*) FILTER(WHERE NOT espera_preenchida),
 'espera_invalida',count(*) FILTER(WHERE espera_preenchida AND espera IS NULL),
 'espera_zero',count(*) FILTER(WHERE espera=0),'espera_acima_24h',count(*) FILTER(WHERE espera>86400),
 'atendimento_ausente_concluidas',count(*) FILTER(WHERE situacao='COMPLETED' AND NOT atendimento_preenchido),
 'atendimento_invalido_concluidas',count(*) FILTER(WHERE situacao='COMPLETED' AND atendimento_preenchido AND atendimento IS NULL),
 'atendimento_zero_concluidas',count(*) FILTER(WHERE situacao='COMPLETED' AND atendimento=0),
 'atendimento_acima_24h_concluidas',count(*) FILTER(WHERE situacao='COMPLETED' AND atendimento>86400),
 'resposta_ausente',count(*) FILTER(WHERE NOT resposta_preenchida),
 'resposta_invalida',count(*) FILTER(WHERE resposta_preenchida AND resposta IS NULL),
 'inicio_preenchido',count(*) FILTER(WHERE inicio_preenchido),
 'inicio_igual_criacao',count(*) FILTER(WHERE inicio_igual_criacao),
 'tme_media_seg',avg(espera),'tma_media_seg',avg(atendimento) FILTER(WHERE situacao='COMPLETED'),
 'resposta_media_seg',avg(resposta))
FROM grupos GROUP BY dimensao,grupo
ORDER BY secao,item;
