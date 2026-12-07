-- PILOTO SOMENTE LEITURA: resultados observados, NAO indicadores definitivos.
-- DDD 27 confirmado pelo responsavel para destinos locais de chamadas efetuadas.
-- Nao inclui prefixos nao confirmados. Nao retorna telefones ou IDs.
-- Coorte: ultimos 30 dias civis encerrados, por final_time do abandono.
-- Todos os registros historicos disponiveis participam do FIFO, inclusive anteriores
-- a coorte. Fronteira inicial e completude da fonte nao comprovadas.
-- Retorno: inicio posterior ao abandono, ate 24h inclusive; final_time valido,
-- ANSWERED e encerrado ate a consulta. Instante exato do atendimento nao disponivel.
WITH RECURSIVE
limites AS (
 SELECT statement_timestamp() AS agora,
 (statement_timestamp() AT TIME ZONE 'America/Sao_Paulo')::date AS hoje
), eventos_raw AS (
 SELECT id,call_direction,init_time,final_time,
 CASE WHEN call_direction='Recebida' THEN src ELSE dst END AS telefone
 FROM public.relatorio_chamadas CROSS JOIN limites
 WHERE init_time <= agora AND
 ((call_direction='Recebida' AND disposition='ABANDON')
 OR (call_direction='Efetuada' AND disposition='ANSWERED'))
), digitos AS (
 SELECT *,
 CASE WHEN btrim(telefone) ~ '^[0-9(). -]+$'
 THEN regexp_replace(telefone,'[^0-9]','','g') END AS num
 FROM eventos_raw
), candidatos AS (
 SELECT *,
 CASE WHEN call_direction='Efetuada' AND length(num) IN (8,9)
 THEN '27'||num ELSE num END AS nacional
 FROM digitos
), eventos AS (
 SELECT id,call_direction,init_time,final_time,
 CASE WHEN nacional ~ '^[1-9][1-9]([2-5][0-9]{7}|9[0-9]{8})$'
 THEN nacional END AS chave,
 (id IS NOT NULL AND final_time IS NOT NULL
 AND final_time>=init_time AND final_time<=agora) AS tempo_valido
 FROM candidatos CROSS JOIN limites
), abandonos AS (
 SELECT id,final_time AS instante,chave FROM eventos
 WHERE call_direction='Recebida' AND tempo_valido AND chave IS NOT NULL
), retornos AS (
 SELECT id,init_time AS instante,chave FROM eventos
 WHERE call_direction='Efetuada' AND tempo_valido AND chave IS NOT NULL
), grupos_a AS (
 SELECT chave,array_agg(id ORDER BY instante,id) AS ids,
 array_agg(instante ORDER BY instante,id) AS horas
 FROM abandonos GROUP BY chave
), grupos_r AS (
 SELECT chave,array_agg(instante ORDER BY instante,id) AS horas
 FROM retornos GROUP BY chave
), grupos AS (
 SELECT a.chave,a.ids,a.horas AS ah,r.horas AS rh
 FROM grupos_a a JOIN grupos_r r USING(chave)
), passos(chave,ai,ri,pareado) AS (
 SELECT chave,1,1,NULL::integer FROM grupos
 UNION ALL
 SELECT p.chave,
 p.ai+CASE WHEN g.rh[p.ri]>g.ah[p.ai] THEN 1 ELSE 0 END,
 p.ri+CASE WHEN g.rh[p.ri]<=g.ah[p.ai]+interval '24 hours' THEN 1 ELSE 0 END,
 CASE WHEN g.rh[p.ri]>g.ah[p.ai]
 AND g.rh[p.ri]<=g.ah[p.ai]+interval '24 hours' THEN g.ids[p.ai] END
 FROM passos p JOIN grupos g USING(chave)
 WHERE p.ai<=cardinality(g.ah) AND p.ri<=cardinality(g.rh)
), pares AS (
 SELECT DISTINCT pareado AS id FROM passos WHERE pareado IS NOT NULL
), coorte AS (
 SELECT e.*, (p.id IS NOT NULL) AS associado,
 (e.final_time+interval '24 hours'<=l.agora) AS janela_transcorrida
 FROM eventos e CROSS JOIN limites l LEFT JOIN pares p ON p.id=e.id
 WHERE e.call_direction='Recebida'
 AND coalesce(e.final_time,e.init_time)>=((l.hoje-30)::timestamp AT TIME ZONE 'America/Sao_Paulo')
 AND coalesce(e.final_time,e.init_time)<(l.hoje::timestamp AT TIME ZONE 'America/Sao_Paulo')
)
SELECT count(*) AS abandonos_coorte,
 count(*) FILTER(WHERE NOT tempo_valido OR chave IS NULL) AS abandonos_indeterminados,
 count(*) FILTER(WHERE tempo_valido AND chave IS NOT NULL AND associado) AS associados_observados,
 count(*) FILTER(WHERE tempo_valido AND chave IS NOT NULL AND associado AND janela_transcorrida) AS associados_janela_transcorrida,
 count(*) FILTER(WHERE tempo_valido AND chave IS NOT NULL AND NOT associado AND janela_transcorrida) AS nao_associados_janela_transcorrida,
 count(*) FILTER(WHERE tempo_valido AND chave IS NOT NULL AND NOT janela_transcorrida) AS janela_em_aberto,
 (SELECT count(*) FROM eventos WHERE call_direction='Efetuada' AND NOT tempo_valido) AS retornos_tempo_invalido_historico,
 (SELECT count(*) FROM eventos WHERE call_direction='Efetuada' AND chave IS NULL) AS retornos_sem_chave_historico,
 (SELECT count(*) FROM (SELECT id FROM eventos WHERE id IS NOT NULL GROUP BY id HAVING count(*)>1) d) AS ids_repetidos_historico
FROM coorte;
