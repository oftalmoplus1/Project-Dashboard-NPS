-- Somente leitura. Nenhum telefone ou identificador individual no resultado.
-- Diagnostico de formatos, timestamps e campo nativo de tentativas.
WITH limites AS (
 SELECT (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date AS hoje
), base AS (
 SELECT call_direction, disposition, init_time, final_time,
        dr_returned_attemps, has_intelligence,
        regexp_replace(CASE WHEN call_direction='Recebida' THEN src ELSE dst END,'[^0-9]','','g') AS digitos
 FROM public.relatorio_chamadas CROSS JOIN limites
 WHERE init_time >= ((hoje-30)::timestamp AT TIME ZONE 'America/Sao_Paulo')
   AND init_time < (hoje::timestamp AT TIME ZONE 'America/Sao_Paulo')
   AND ((call_direction='Recebida' AND disposition='ABANDON')
     OR (call_direction='Efetuada' AND disposition IN ('ANSWERED','NO ANSWER')))
), formato AS (
 SELECT call_direction, disposition, length(digitos) AS tamanho,
 CASE WHEN digitos LIKE '0055%' AND length(digitos) IN (14,15) THEN '0055'
      WHEN digitos LIKE '55%' AND length(digitos) IN (12,13) THEN '55'
      WHEN digitos LIKE '0%' AND length(digitos) IN (11,12,13,14) THEN 'zero_inicial'
      ELSE 'outro' END AS padrao,
 count(*) AS quantidade
 FROM base GROUP BY 1,2,3,4
), tempos AS (
 SELECT call_direction, disposition, count(*) AS quantidade,
 count(*) FILTER (WHERE final_time IS NULL) AS sem_final_time,
 count(*) FILTER (WHERE final_time < init_time) AS final_anterior_inicio,
 count(*) FILTER (WHERE final_time > statement_timestamp()) AS final_futuro
 FROM base GROUP BY 1,2
), tentativas AS (
 SELECT call_direction, disposition, has_intelligence,
 CASE WHEN dr_returned_attemps IS NULL THEN 'ausente'
      WHEN dr_returned_attemps=0 THEN 'zero'
      WHEN dr_returned_attemps>0 THEN 'positivo'
      ELSE 'negativo' END AS faixa_tentativas,
 count(*) AS quantidade
 FROM base GROUP BY 1,2,3,4
)
SELECT '01_formatos' AS secao,coalesce(jsonb_agg(to_jsonb(formato)),'[]'::jsonb) AS resultado FROM formato
UNION ALL SELECT '02_tempos',coalesce(jsonb_agg(to_jsonb(tempos)),'[]'::jsonb) FROM tempos
UNION ALL SELECT '03_tentativas',coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.call_direction,t.disposition,t.has_intelligence,t.faixa_tentativas),'[]'::jsonb) FROM tentativas AS t
ORDER BY 1;
