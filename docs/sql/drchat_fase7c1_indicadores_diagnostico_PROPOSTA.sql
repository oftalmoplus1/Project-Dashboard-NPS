-- PROPOSTA 7C.1: nao instalar antes da revisao, testes e preflight no self-hosted.
-- RPC administrativa de diagnostico. Nao habilita publicacao operacional.
-- Reutiliza dashboard_private (confirmar que NAO esta exposto no PostgREST).
-- Nao cria tabelas, nao modifica dados, nao concede acesso direto a tabelas.
BEGIN;

CREATE FUNCTION dashboard_private.drchat_indicadores_diagnostico(
 p_inicio date, p_fim date, p_dimensao text, p_equipes text[] DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO ''
AS $fn$
DECLARE
 v_uid uuid := auth.uid();
 v_agora timestamptz := statement_timestamp();
 v_hoje date := (v_agora AT TIME ZONE 'America/Sao_Paulo')::date;
 v_de timestamptz;
 v_ate timestamptz;
 v_empresa text;
 v_empresas bigint;
 v_hist timestamptz;
 v_inc timestamptz;
 v_resultado jsonb;
BEGIN
 -- Permissao administrativa atual, nao confiar em claims editaveis.
 IF v_uid IS NULL OR NOT EXISTS (
   SELECT 1 FROM auth.users u WHERE u.id=v_uid
   AND u.raw_app_meta_data->>'dashboard_role'='admin'
 ) THEN RAISE EXCEPTION 'Acesso negado' USING ERRCODE='42501'; END IF;
 IF p_inicio IS NULL OR p_fim IS NULL OR NOT isfinite(p_inicio) OR NOT isfinite(p_fim)
    OR p_inicio<date '2026-05-26' OR p_fim<p_inicio OR p_fim>=v_hoje
 THEN RAISE EXCEPTION 'Periodo invalido' USING ERRCODE='22023'; END IF;
 IF p_fim-p_inicio>365 THEN RAISE EXCEPTION 'Periodo excede 366 dias' USING ERRCODE='22023'; END IF;
 IF p_dimensao IS NULL OR p_dimensao NOT IN ('total','equipe','plataforma','origem')
 THEN RAISE EXCEPTION 'Dimensao invalida' USING ERRCODE='22023'; END IF;
 -- Recorte administrativo inicial de empresa unica. Falha fechada se novo tenant.
 -- Nenhum parametro de empresa vindo do cliente. ACL multitenant fica para 7D/7E.
 SELECT count(*), min(q.company_id) INTO v_empresas,v_empresa
 FROM (SELECT company_id FROM drchat.conversas UNION SELECT company_id FROM drchat.equipes) q;
 IF v_empresas<>1 OR v_empresa IS NULL OR btrim(v_empresa)=''
 THEN RAISE EXCEPTION 'Escopo empresarial nao homologado' USING ERRCODE='42501'; END IF;
 IF p_equipes IS NOT NULL THEN
   IF cardinality(p_equipes) NOT BETWEEN 1 AND 100 OR array_ndims(p_equipes) IS DISTINCT FROM 1
      OR EXISTS (SELECT 1 FROM unnest(p_equipes) AS a(id) WHERE a.id IS NULL OR btrim(a.id)='' OR length(a.id)>128)
      OR (SELECT count(DISTINCT a.id) FROM unnest(p_equipes) a(id))<>cardinality(p_equipes)
      OR EXISTS (SELECT 1 FROM unnest(p_equipes) a(id) WHERE NOT EXISTS (
        SELECT 1 FROM drchat.equipes e WHERE e.company_id=v_empresa AND e.id=a.id))
   THEN RAISE EXCEPTION 'Selecao de equipes invalida' USING ERRCODE='22023'; END IF;
 END IF;
 v_de := p_inicio::timestamp AT TIME ZONE 'America/Sao_Paulo';
 v_ate := (p_fim+1)::timestamp AT TIME ZONE 'America/Sao_Paulo';
 SELECT checkpoint_at INTO v_hist FROM drchat.sync_state WHERE stream='conversas_historico';
 SELECT checkpoint_at INTO v_inc FROM drchat.sync_state WHERE stream='conversas_incremental';

 WITH base AS (
   SELECT c.id,
     CASE WHEN cardinality(c.status)=1 AND c.status[1] IN ('COMPLETED','PENDING','IN_PROGRESS')
          THEN c.status[1] ELSE 'OUTRAS' END AS situacao,
     CASE WHEN isfinite(c.time_wait) AND c.time_wait>=interval '0'
          AND extract(year FROM c.time_wait)=0 AND extract(month FROM c.time_wait)=0
          THEN extract(epoch FROM c.time_wait)::numeric END AS espera,
     CASE WHEN isfinite(c.time_service) AND c.time_service>=interval '0'
          AND extract(year FROM c.time_service)=0 AND extract(month FROM c.time_service)=0
          THEN extract(epoch FROM c.time_service)::numeric END AS atendimento,
     CASE WHEN isfinite(c.first_response_at) AND isfinite(c.created_at)
          AND c.first_response_at>=c.created_at
          THEN extract(epoch FROM c.first_response_at-c.created_at)::numeric END AS resposta,
     CASE WHEN p_dimensao='equipe' THEN
            CASE WHEN e.id IS NOT NULL THEN 'equipe:'||e.id
                 WHEN nullif(btrim(c.department_id),'') IS NULL THEN 'sem_equipe'
                 ELSE 'equipe_nao_identificada' END
          WHEN p_dimensao='plataforma' THEN
            CASE WHEN nullif(btrim(c.channel_platform),'') IS NULL THEN 'sem_plataforma'
                 WHEN lower(btrim(c.channel_platform))='whatsapp' THEN 'whatsapp'
                 WHEN lower(btrim(c.channel_platform))='webchat' THEN 'webchat'
                 ELSE 'outra_plataforma' END
          WHEN p_dimensao='origem' THEN
            CASE WHEN nullif(btrim(c.origin),'') IS NULL THEN 'sem_origem'
                 WHEN lower(btrim(c.origin))='contato' THEN 'contato'
                 WHEN lower(btrim(c.origin))='empresa' THEN 'empresa'
                 ELSE 'outra_origem' END
          ELSE 'total' END AS grupo,
     CASE WHEN p_dimensao='equipe' AND e.id IS NOT NULL THEN e.name ELSE NULL END AS nome_equipe
   FROM drchat.conversas c
   LEFT JOIN drchat.equipes e ON e.id=c.department_id AND e.company_id=c.company_id
   WHERE c.company_id=v_empresa AND c.synced_at IS NOT NULL
     AND c.created_at>=v_de AND c.created_at<v_ate
     AND (p_equipes IS NULL OR c.department_id=ANY(p_equipes))
 ), agregados AS (
   SELECT GROUPING(grupo,nome_equipe) AS nivel,grupo,nome_equipe,
     count(*) AS iniciadas,
     count(*) FILTER (WHERE situacao='COMPLETED') AS concluidas,
     count(*) FILTER (WHERE situacao='PENDING') AS pendentes,
     count(*) FILTER (WHERE situacao='IN_PROGRESS') AS em_andamento,
     count(*) FILTER (WHERE situacao='OUTRAS') AS outras,
     count(espera) AS tme_n,sum(espera) AS tme_soma_seg,
     count(atendimento) FILTER (WHERE situacao='COMPLETED') AS tma_n,
     sum(atendimento) FILTER (WHERE situacao='COMPLETED') AS tma_soma_seg,
     count(resposta) AS resposta_n,sum(resposta) AS resposta_soma_seg
   FROM base GROUP BY GROUPING SETS ((),(grupo,nome_equipe))
 ), valores AS (
   SELECT nivel,grupo,nome_equipe,jsonb_build_object(
     'iniciadas',iniciadas,'concluidas',concluidas,'pendentes',pendentes,
     'em_andamento',em_andamento,'outras',outras,
     'taxa_conclusao_pct',100::numeric*concluidas/nullif(iniciadas,0),
     'tme_n',tme_n,'tme_soma_seg',tme_soma_seg,'tme_media_seg',tme_soma_seg/nullif(tme_n,0),
     'tma_n',tma_n,'tma_soma_seg',tma_soma_seg,'tma_media_seg',tma_soma_seg/nullif(tma_n,0),
     'resposta_n',resposta_n,'resposta_soma_seg',resposta_soma_seg,'resposta_media_seg',resposta_soma_seg/nullif(resposta_n,0)
   ) AS metricas
   FROM agregados
 )
 SELECT jsonb_build_object(
   'versao',1,'finalidade','diagnostico_administrativo','publicacao_permitida',false,
   'cobertura_homologada',false,'duracoes_homologadas',false,
   'aviso','Contagens observadas; ausencia de registros nao comprova zero operacional.',
   'inicio',p_inicio,'fim',p_fim,'fuso','America/Sao_Paulo',
   'referencia_temporal','created_at','situacao','estado_atual',
   'consultado_em',v_agora,'checkpoint_historico',v_hist,'checkpoint_incremental',v_inc,
   'dimensao',p_dimensao,
   'total',(SELECT metricas FROM valores WHERE nivel=3),
   'grupos',coalesce((SELECT jsonb_agg(jsonb_build_object('chave',grupo,'nome',coalesce(nome_equipe,
     CASE grupo WHEN 'sem_equipe' THEN 'Sem equipe' WHEN 'equipe_nao_identificada' THEN 'Equipe nao identificada'
       WHEN 'whatsapp' THEN 'WhatsApp' WHEN 'webchat' THEN 'WebChat' WHEN 'sem_plataforma' THEN 'Sem plataforma'
       WHEN 'outra_plataforma' THEN 'Outra plataforma' WHEN 'contato' THEN 'Contato' WHEN 'empresa' THEN 'Empresa'
       WHEN 'sem_origem' THEN 'Sem origem' WHEN 'outra_origem' THEN 'Outra origem' ELSE 'Total' END),
     'metricas',metricas) ORDER BY grupo) FROM valores WHERE nivel=0 AND p_dimensao<>'total'),'[]'::jsonb)
 ) INTO v_resultado;
 RETURN v_resultado;
END;
$fn$;

CREATE FUNCTION public.dashboard_drchat_indicadores_diagnostico(
 p_inicio date,p_fim date,p_dimensao text,p_equipes text[] DEFAULT NULL
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO ''
AS $fn$
 SELECT dashboard_private.drchat_indicadores_diagnostico(p_inicio,p_fim,p_dimensao,p_equipes);
$fn$;

REVOKE ALL ON FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[]) TO authenticated;
COMMENT ON FUNCTION dashboard_private.drchat_indicadores_diagnostico(date,date,text,text[]) IS 'Agrega conversas sincronizadas por criacao para diagnostico administrativo de empresa unica; sem dados individuais; cobertura e duracoes provisorias.';
COMMENT ON FUNCTION public.dashboard_drchat_indicadores_diagnostico(date,date,text,text[]) IS 'Interface invoker da agregacao administrativa DrChat; nao habilita publicacao operacional.';
COMMIT;
NOTIFY pgrst, 'reload schema';
