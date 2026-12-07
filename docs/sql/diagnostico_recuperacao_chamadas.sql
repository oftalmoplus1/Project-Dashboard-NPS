-- Diagnostico de somente leitura. Executar no Supabase self-hosted do Call Center.
-- Nao retorna telefones, IDs individuais ou dados de agentes.
-- Recorte: 30 dias civis encerrados, fuso America/Sao_Paulo.
-- init_time deve ser timestamptz conforme contrato da RPC horaria; conferir secao colunas.
WITH limites AS (
 SELECT (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date AS hoje
), amostra AS (
 SELECT r.id,r.init_time,r.call_direction,r.disposition,
        NULLIF(btrim(to_jsonb(r)->>'src'),'') AS origem,
        NULLIF(btrim(to_jsonb(r)->>'dst'),'') AS destino
 FROM public.relatorio_chamadas r CROSS JOIN limites l
 WHERE r.init_time >= ((l.hoje-30)::timestamp AT TIME ZONE 'America/Sao_Paulo')
   AND r.init_time < (l.hoje::timestamp AT TIME ZONE 'America/Sao_Paulo')
), grupos AS (
 SELECT call_direction,disposition,count(*) AS linhas,
        count(DISTINCT id) AS ids_distintos,
        count(*) FILTER (WHERE id IS NULL) AS ids_ausentes,
        count(*) FILTER (WHERE origem IS NULL) AS origem_ausente,
        count(*) FILTER (WHERE destino IS NULL) AS destino_ausente
 FROM amostra GROUP BY call_direction,disposition
), perfis AS (
 SELECT CASE WHEN call_direction='Recebida' THEN 'origem_abandono'
             ELSE 'destino_retorno_atendido' END AS campo,
        CASE WHEN call_direction='Recebida' THEN origem ELSE destino END AS telefone
 FROM amostra
 WHERE (call_direction='Recebida' AND disposition='ABANDON')
    OR (call_direction='Efetuada' AND disposition='ANSWERED')
), formatos AS (
 SELECT campo,CASE WHEN telefone IS NULL THEN 'ausente'
    WHEN telefone !~ '^[+0-9(). -]+$' THEN 'outro_formato'
    ELSE 'digitos_'||length(regexp_replace(telefone,'[^0-9]','','g'))::text
    END AS formato,count(*) AS linhas
 FROM perfis GROUP BY 1,2
), dias AS (
 SELECT (init_time AT TIME ZONE 'America/Sao_Paulo')::date AS dia,
        count(*) FILTER (WHERE call_direction='Recebida' AND disposition='ABANDON') AS abandonos,
        count(*) FILTER (WHERE call_direction='Efetuada' AND disposition='ANSWERED') AS efetuadas_atendidas,
        count(*) AS linhas
 FROM amostra GROUP BY 1
), duplicados AS (
 SELECT count(*) AS ids_repetidos,
        coalesce(sum(n-1),0) AS linhas_excedentes
 FROM (SELECT id,count(*) n FROM amostra WHERE id IS NOT NULL GROUP BY id HAVING count(*)>1) d
)
SELECT '01_colunas' AS secao,coalesce(jsonb_agg(jsonb_build_object('nome',column_name,'tipo',data_type,'nulo',is_nullable) ORDER BY ordinal_position),'[]'::jsonb) AS resultado
FROM information_schema.columns WHERE table_schema='public' AND table_name='relatorio_chamadas'
UNION ALL SELECT '02_periodo',jsonb_build_object('inicio',hoje-30,'fim',hoje-1) FROM limites
UNION ALL SELECT '03_direcao_status',coalesce(jsonb_agg(to_jsonb(grupos) ORDER BY call_direction,disposition),'[]'::jsonb) FROM grupos
UNION ALL SELECT '04_formatos_telefone',coalesce(jsonb_agg(to_jsonb(formatos) ORDER BY campo,formato),'[]'::jsonb) FROM formatos
UNION ALL SELECT '05_cobertura_diaria',coalesce(jsonb_agg(to_jsonb(dias) ORDER BY dia),'[]'::jsonb) FROM dias
UNION ALL SELECT '06_duplicidade',to_jsonb(duplicados) FROM duplicados
ORDER BY 1;
