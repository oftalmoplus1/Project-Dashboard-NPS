-- Somente leitura: retorno tabular, sem JSON, telefones ou IDs.
-- 30 dias civis encerrados em America/Sao_Paulo.
SELECT
 call_direction,
 disposition,
 has_intelligence,
 CASE WHEN dr_returned_attemps IS NULL THEN 'ausente'
      WHEN dr_returned_attemps=0 THEN 'zero'
      WHEN dr_returned_attemps>0 THEN 'positivo'
      ELSE 'negativo' END AS faixa_tentativas,
 count(*) AS quantidade
FROM public.relatorio_chamadas
WHERE init_time >= (((statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date-30)::timestamp AT TIME ZONE 'America/Sao_Paulo')
  AND init_time < (((statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date)::timestamp AT TIME ZONE 'America/Sao_Paulo')
  AND ((call_direction='Recebida' AND disposition='ABANDON')
    OR (call_direction='Efetuada' AND disposition IN ('ANSWERED','NO ANSWER')))
GROUP BY 1,2,3,4
ORDER BY 1,2,3,4;
