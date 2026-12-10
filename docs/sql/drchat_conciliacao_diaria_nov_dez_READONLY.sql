-- SOMENTE LEITURA. Conciliacao diaria por data de criacao, 09/11 a 08/12/2026.
-- Referencia conferida diretamente no CSV original: 24989 protocolos distintos.
-- Dois duplicados identicos removidos. Nenhum dado individual neste script.
-- Horarios locais presumidos America/Sao_Paulo; confirmar filtros originais.
WITH ref(dia,total,concluidas,pendentes,andamento,contato,empresa,whatsapp,webchat) AS (
 VALUES
 ('2026-11-09'::date,1039,1030,1,8,550,489,1039,0),
 ('2026-11-10',917,907,1,9,444,473,917,0),
 ('2026-11-11',840,826,3,11,430,410,840,0),
 ('2026-11-12',832,822,1,9,473,359,832,0),
 ('2026-11-13',480,473,1,6,350,130,428,52),
 ('2026-11-14',484,481,2,1,157,327,433,51),
 ('2026-11-15',461,461,0,0,72,389,441,20),
 ('2026-11-16',1436,1430,0,6,957,479,1027,409),
 ('2026-11-17',1331,1323,3,5,861,470,951,380),
 ('2026-11-18',853,848,0,5,638,215,566,287),
 ('2026-11-19',805,803,0,2,524,281,559,246),
 ('2026-11-20',158,157,0,1,113,45,95,63),
 ('2026-11-21',405,404,0,1,121,284,356,49),
 ('2026-11-22',448,448,0,0,78,370,419,29),
 ('2026-11-23',1502,1489,2,11,919,583,1082,420),
 ('2026-11-24',1331,1322,0,9,774,557,986,345),
 ('2026-11-25',1141,1135,0,6,654,487,856,285),
 ('2026-11-26',917,910,2,5,629,288,612,305),
 ('2026-11-27',556,554,0,2,419,137,359,197),
 ('2026-11-28',433,432,0,1,120,313,376,57),
 ('2026-11-29',468,468,0,0,79,389,439,29),
 ('2026-11-30',1270,1264,0,6,811,459,943,327),
 ('2026-12-01',1241,1237,0,4,750,491,906,335),
 ('2026-12-02',1151,1139,0,12,659,492,870,281),
 ('2026-12-03',748,743,0,5,570,178,457,291),
 ('2026-12-04',566,558,0,8,467,99,313,253),
 ('2026-12-05',444,441,0,3,116,328,376,68),
 ('2026-12-06',412,412,0,0,97,315,371,41),
 ('2026-12-07',1223,1134,75,14,748,475,885,338),
 ('2026-12-08',1097,941,146,10,623,474,824,273)
), empresas AS (
 SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes
), escopo AS (
 SELECT count(*)=1 AND count(*) FILTER(WHERE nullif(btrim(company_id),'') IS NULL)=0 AS ok FROM empresas
), base AS (
 SELECT (c.created_at AT TIME ZONE 'America/Sao_Paulo')::date dia,
 CASE WHEN cardinality(c.status)=1 AND c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS') THEN c.status[1] ELSE 'OUTRAS' END situacao,
 lower(btrim(c.origin)) origem, lower(btrim(c.channel_platform)) plataforma,
 c.synced_at IS NOT NULL sincronizada
 FROM drchat.conversas c CROSS JOIN escopo e
 WHERE e.ok AND c.created_at>=timestamp '2026-11-09 00:00' AT TIME ZONE 'America/Sao_Paulo'
 AND c.created_at<timestamp '2026-12-09 00:00' AT TIME ZONE 'America/Sao_Paulo'
), atual AS (
 SELECT dia,count(*) FILTER(WHERE sincronizada) total,
 count(*) FILTER(WHERE sincronizada AND situacao='COMPLETED') concluidas,
 count(*) FILTER(WHERE sincronizada AND situacao='PENDING') pendentes,
 count(*) FILTER(WHERE sincronizada AND situacao='IN_PROGRESS') andamento,
 count(*) FILTER(WHERE sincronizada AND situacao='OUTRAS') outras,
 count(*) FILTER(WHERE sincronizada AND origem='contato') contato,
 count(*) FILTER(WHERE sincronizada AND origem='empresa') empresa,
 count(*) FILTER(WHERE sincronizada AND plataforma='whatsapp') whatsapp,
 count(*) FILTER(WHERE sincronizada AND plataforma='webchat') webchat,
 count(*) FILTER(WHERE NOT sincronizada) nao_sincronizadas
 FROM base GROUP BY dia
), comparacao AS (
 SELECT r.dia,r.total relatorio,coalesce(a.total,0) supabase,
 coalesce(a.total,0)-r.total delta,
 jsonb_build_object('relatorio',to_jsonb(r)-'dia','supabase',jsonb_build_object(
 'total',coalesce(a.total,0),'concluidas',coalesce(a.concluidas,0),'pendentes',coalesce(a.pendentes,0),
 'andamento',coalesce(a.andamento,0),'outras',coalesce(a.outras,0),'contato',coalesce(a.contato,0),
 'empresa',coalesce(a.empresa,0),'whatsapp',coalesce(a.whatsapp,0),'webchat',coalesce(a.webchat,0),
 'nao_sincronizadas',coalesce(a.nao_sincronizadas,0))) detalhe
 FROM ref r LEFT JOIN atual a USING(dia) CROSS JOIN escopo e WHERE e.ok
)
SELECT '01_AMBIENTE' secao,'snapshot' item,jsonb_build_object(
 'consultado_em',statement_timestamp(),'escopo_empresa_unica',(SELECT ok FROM escopo),
 'historico',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_historico'),
 'incremental',(SELECT checkpoint_at FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'atraso_incremental_min',(SELECT round(extract(epoch FROM statement_timestamp()-checkpoint_at)/60,2) FROM drchat.sync_state WHERE stream='conversas_incremental'),
 'reservas_ativas',(SELECT count(*) FROM drchat.sync_state WHERE lease_expires_at>statement_timestamp()),
 'referencia_total',(SELECT sum(total) FROM ref),'publicacao_permitida',false) detalhe
UNION ALL
SELECT '02_DIA',dia::text,detalhe||jsonb_build_object('delta_total',delta) FROM comparacao
UNION ALL
SELECT '03_RESUMO','total',jsonb_build_object('dias',count(*),'relatorio',sum(relatorio),'supabase',sum(supabase),'delta_liquido',sum(delta),
 'dias_deficit',count(*) FILTER(WHERE delta<0),'dias_excedente',count(*) FILTER(WHERE delta>0),
 'dias_iguais',count(*) FILTER(WHERE delta=0),'deficit_bruto',sum(-delta) FILTER(WHERE delta<0),
 'excedente_bruto',sum(delta) FILTER(WHERE delta>0)) FROM comparacao
ORDER BY secao,item;
