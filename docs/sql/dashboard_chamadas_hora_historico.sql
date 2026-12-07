-- PROPOSTA VERSIONADA, NAO INSTALADA. Supabase self-hosted do Dashboard.
-- Antes: verificar backup, schema dashboard_private nao exposto, tipo timestamptz
-- de relatorio_chamadas.init_time, id e call_direction, e cobertura da coleta.
-- Nao altera RPCs existentes, dados, tabelas, RLS ou grants de schema.
BEGIN;

CREATE FUNCTION dashboard_private.chamadas_hora_historico(p_inicio date,p_fim date)
RETURNS TABLE(hora integer, total_atual bigint, total_historico bigint,
              dias_atuais integer, dias_historicos integer, meses_historicos integer)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO ''
SET statement_timeout TO '15s'
AS $fn$
DECLARE
  v_usuario uuid := auth.uid();
  v_papel text;
  v_agora timestamptz := statement_timestamp();
  v_hoje date := (v_agora AT TIME ZONE 'America/Sao_Paulo')::date;
  v_mes date;
  v_historico date;
BEGIN
  IF v_usuario IS NULL THEN
    RAISE EXCEPTION 'Sessao necessaria' USING ERRCODE='42501';
  END IF;
  SELECT u.raw_app_meta_data ->> 'dashboard_role' INTO v_papel
  FROM auth.users u WHERE u.id=v_usuario;
  IF v_papel IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Acesso negado' USING ERRCODE='42501';
  END IF;
  IF p_inicio IS NULL OR p_fim IS NULL OR p_fim<p_inicio
     OR p_fim-p_inicio>365 OR p_fim>v_hoje OR p_inicio<DATE '1900-07-01' THEN
    RAISE EXCEPTION 'Periodo invalido' USING ERRCODE='22023';
  END IF;
  v_mes := date_trunc('month',p_inicio::timestamp)::date;
  v_historico := (v_mes - interval '6 months')::date;

  RETURN QUERY
  WITH registros AS (
    SELECT DISTINCT r.id,
      (r.init_time AT TIME ZONE 'America/Sao_Paulo')::date AS dia,
      extract(hour FROM r.init_time AT TIME ZONE 'America/Sao_Paulo')::integer AS faixa
    FROM public.relatorio_chamadas r
    WHERE r.call_direction='Recebida' AND r.id IS NOT NULL
      AND r.init_time >= (v_historico::timestamp AT TIME ZONE 'America/Sao_Paulo')
      AND r.init_time < least((p_fim+1)::timestamp AT TIME ZONE 'America/Sao_Paulo',v_agora)
      AND (r.init_time < (v_mes::timestamp AT TIME ZONE 'America/Sao_Paulo')
        OR r.init_time >= (p_inicio::timestamp AT TIME ZONE 'America/Sao_Paulo'))
  ), cobertura AS (
    SELECT count(DISTINCT dia) FILTER (WHERE dia>=p_inicio)::integer AS atual,
      count(DISTINCT dia) FILTER (WHERE dia<v_mes)::integer AS historico,
      count(DISTINCT date_trunc('month',dia::timestamp)) FILTER (WHERE dia<v_mes)::integer AS meses
    FROM registros
  ), volumes AS (
    SELECT faixa,
      count(DISTINCT id) FILTER (WHERE dia>=p_inicio) AS atual,
      count(DISTINCT id) FILTER (WHERE dia<v_mes) AS historico
    FROM registros GROUP BY faixa
  )
  SELECT h.faixa,coalesce(v.atual,0::bigint),coalesce(v.historico,0::bigint),
    c.atual,c.historico,c.meses
  FROM generate_series(0,23) AS h(faixa)
  CROSS JOIN cobertura c LEFT JOIN volumes v ON v.faixa=h.faixa
  ORDER BY h.faixa;
END;
$fn$;

CREATE FUNCTION public.dashboard_chamadas_hora_historico(p_inicio date,p_fim date)
RETURNS TABLE(hora integer, total_atual bigint, total_historico bigint,
              dias_atuais integer, dias_historicos integer, meses_historicos integer)
LANGUAGE sql SECURITY INVOKER SET search_path TO ''
AS $fn$
  SELECT * FROM dashboard_private.chamadas_hora_historico(p_inicio,p_fim);
$fn$;

REVOKE ALL ON FUNCTION dashboard_private.chamadas_hora_historico(date,date) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.dashboard_chamadas_hora_historico(date,date) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION dashboard_private.chamadas_hora_historico(date,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_chamadas_hora_historico(date,date) TO authenticated;
COMMIT;
NOTIFY pgrst, 'reload schema';

-- Validacao: verificar ambas as assinaturas e grants (anon false).
-- Admin autenticado: 24 horas unicas; dias/meses iguais nas 24 linhas.
-- Gestor, anon e usuario sem papel admin: negar; comparar com consulta independente.
-- Nenhum dia observado => totais zero e medias NULL na camada TS.
-- Se necessario rollback, apos retirar consumidores e confirmar dependencias:
-- DROP FUNCTION public.dashboard_chamadas_hora_historico(date,date);
-- DROP FUNCTION dashboard_private.chamadas_hora_historico(date,date);
