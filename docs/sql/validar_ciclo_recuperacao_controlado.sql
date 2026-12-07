-- SOMENTE LEITURA. Nao informe telefone ou ID. Use horarios de teste autorizados.
-- Edite APENAS os dois timestamps NULL abaixo, com data e fuso -03:00.
-- Exemplo de formato: TIMESTAMPTZ '2026-12-07 14:30:00-03'
-- Primeiro horario = inicio da chamada recebida abandonada.
-- Segundo horario = inicio do retorno atendido.
-- A busca considera tolerancia de 60 segundos em cada lado de cada horario.
-- Resultado ambiguo exige janelas mais precisas; nunca escolher candidato por acaso.
WITH parametros AS (
 SELECT NULL::timestamptz AS inicio_abandono,
        NULL::timestamptz AS inicio_retorno
), limites AS (
 SELECT *, COALESCE(inicio_abandono IS NOT NULL AND inicio_retorno IS NOT NULL
    AND inicio_retorno>inicio_abandono
    AND inicio_retorno-inicio_abandono<=interval '25 hours'
    AND inicio_retorno<=statement_timestamp(),false) AS configurado
 FROM parametros
), eventos AS (
 SELECT r.id,r.call_direction,r.disposition,r.init_time,r.final_time,r.updated_at,
        r.dr_returned_attemps,
        CASE WHEN r.call_direction='Recebida' THEN r.src ELSE r.dst END AS telefone
 FROM public.relatorio_chamadas r CROSS JOIN limites l
 WHERE l.configurado AND (
 (r.call_direction='Recebida' AND r.init_time BETWEEN
  l.inicio_abandono-interval '60 seconds' AND l.inicio_abandono+interval '60 seconds')
 OR
 (r.call_direction='Efetuada' AND r.init_time BETWEEN
  l.inicio_retorno-interval '60 seconds' AND l.inicio_retorno+interval '60 seconds')
 )
), digitos AS (
 SELECT *, CASE WHEN btrim(telefone) ~ '^[0-9(). -]+$'
 THEN regexp_replace(telefone,'[^0-9]','','g') END AS num FROM eventos
), candidatos AS (
 SELECT *, CASE WHEN call_direction='Efetuada' AND length(num) IN (8,9)
 THEN '27'||num ELSE num END AS nacional FROM digitos
), normalizados AS (
 SELECT *, CASE WHEN nacional ~ '^[1-9][1-9]([2-5][0-9]{7}|9[0-9]{8})$'
 THEN nacional END AS chave
 FROM candidatos
), a AS (
 SELECT * FROM normalizados WHERE call_direction='Recebida' AND disposition='ABANDON'
), r AS (
 SELECT * FROM normalizados WHERE call_direction='Efetuada' AND disposition='ANSWERED'
), resumo AS (
 SELECT
 (SELECT count(*) FROM a) AS abandonos,
 (SELECT count(*) FROM r) AS retornos_atendidos,
 (SELECT count(*) FROM normalizados WHERE call_direction='Recebida') AS recebidas_na_janela,
 (SELECT count(*) FROM normalizados WHERE call_direction='Efetuada') AS efetuadas_na_janela,
 (SELECT count(*) FROM a CROSS JOIN r WHERE a.chave IS NOT NULL AND a.chave=r.chave
  AND a.id IS NOT NULL AND r.id IS NOT NULL AND a.id<>r.id
  AND a.final_time>=a.init_time AND r.final_time>=r.init_time
  AND r.final_time<=statement_timestamp()
  AND r.init_time>a.final_time AND r.init_time<=a.final_time+interval '24 hours') AS pares_validos,
 (SELECT count(*) FROM a WHERE chave IS NULL) AS abandonos_sem_chave,
 (SELECT count(*) FROM r WHERE chave IS NULL) AS retornos_sem_chave,
 (SELECT max(updated_at) FROM eventos) AS ultima_importacao_dos_candidatos,
 (SELECT CASE WHEN count(*)=1 THEN max(dr_returned_attemps) END FROM a) AS tentativas_registradas
)
SELECT CASE
 WHEN NOT l.configurado THEN 'CONFIGURAR_HORARIOS'
 WHEN s.abandonos=0 OR s.retornos_atendidos=0 THEN 'REGISTRO_AUSENTE_OU_STATUS_DIFERENTE'
 WHEN s.abandonos<>1 OR s.retornos_atendidos<>1 THEN 'JANELA_AMBIGUA'
 WHEN s.pares_validos=1 THEN 'CICLO_OBSERVADO'
 ELSE 'SEM_PAREAMENTO_VALIDO' END AS resultado,
 s.*
FROM resumo s CROSS JOIN limites l;
