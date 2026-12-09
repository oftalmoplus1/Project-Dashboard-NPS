# DrChat — Fase 7E.1A: contrato de configuração V3

## Decisão e ponto seguro
A pedido do administrador, a homologação HTTP real 7D.3 foi adiada. Não se considera aprovada: continua obrigatória antes de qualquer publicação operacional. A revisão 7D.2 (6ebdee376158fb65b6859636e5dc7c4b8cfda7cb) passou nos dois jobs do CI 48334879628. Desenvolvimento isolado em feature/drchat-fase7d1. A flag DRCHAT_ADMIN_PREVIEW_ENABLED permanece false por padrão. Sem alteração no Supabase, Coolify ou main.

## Contrato proposto
Em lib/editor-drchat-settings.ts, configuração DrChat versão 1 (futuro bloco de layout V3). O bloco terá source=drchat_conversas, kind e metric existentes, mais drchatConfig; não persistir essa forma antes da evolução dos validadores SQL e TS. O parser puro recebe apenas kind, metric e drchatConfig, com validação de chaves exatas e normalização.
- kind=kpi: uma métrica explícita, dimension=total, período fixo e seleção de equipes. Não aceita ordenação ou limite.
- kind=table|bar: uma métrica explícita neste incremento, dimension=equipe|plataforma|origem, sortBy=name|metric, direction=asc|desc, limit=5|10|20|all. Orientação do gráfico permanece no campo chartOrientation do bloco V1/V2 existente. Não alterar essa estrutura. Tabela com múltiplas métricas pode ser avaliada em incremento posterior; não inventar IDs de métricas.
- Nove métricas do catálogo, com as mesmas chaves da RPC.
- range: datas civis start/end desde 26/05/2026, até 366 dias inclusivos, fim anterior à data civil atual de São Paulo; não criar presets Hoje/Ontem. A data atual é fornecida pelo chamador via localToday, nunca pelo usuário como autorização. 
- selection: {mode:'all'} ou {mode:'selected',ids:[...]}, 1–100 IDs distintos, não vazios, até 128 caracteres e dentro do limite de URL codificada do endpoint. O parser reutiliza parseDrchatQuery; a RPC valida existência/escopo. Todas é seleção dinâmica, não lista congelada. Não significa acesso a empresas não autorizadas.
- drchatComponentQuery gera somente start/end/dimension/team a partir da configuração validada. Ordenação, limite e escolha de métrica são apresentação, não parâmetros SQL. Sem execução de consulta, dados brutos, configuração de autorização, SQL ou IDs de pessoas.
- Para grupos, futuros renderizadores usarão apenas grupos observados, null como ausência, não zero; ordenação determinística, null no fim nas duas direções, desempate por chave estável; top N não muda o total da coorte. Duração mantém horas superiores a 24; taxas com denominador zero permanecem null. O contrato não implementa esses renderizadores.

## Proteção de persistência/publicação
O autosave existente (app/api/editor/dashboards/[id]/layout e dashboard_catalog.editor_layout_salvar) aceita V1/V2 com chaves fechadas. A RPC SQL de publicação tem allowlist independente vazia e restrita a fontes existentes. Não ampliar VisualSource, parser de layout, select do editor nem registros de renderer nesta entrega. A tentativa de persistir V3 ainda deve falhar. Sem gravações, migração, mudança de grants ou novas dependências.
Próximo incremento 7E.1B: propor extensão compatível do validador SQL (preflight do corpo realmente instalado, manter RBAC, CAS, locks, auditoria, limite e layout V1/V2) e validação espelhada TS; testes PostgreSQL isolados, rollback que não apague configurações existentes, e aprovação antes de aplicar. Depois conectar controles do editor com estados e sem auto-save incompatível. 7E.2: renderer de KPI/tabela/barras e testes de dados sintéticos. 7E.3: preview autenticado controlado, ainda provisório. 7D.3 permanece gate de validação real; histórico completo, transição incremental corrigida e conciliação semântica são gates adicionais da publicação.

## Validação
tests/editor-drchat-settings.test.mjs cobre nove métricas e três tipos, dimensões, períodos, IDs, seleção, serialização de URL, ordenação, limites, chaves fechadas, versão, normalização JSONB e rejeição de V3 no layout/publicação atuais. Integrado a .github/workflows/verify.yml; confirmar CI do último commit, não inferir aprovação a partir de execução anterior. Nenhum teste autenticado real realizado.
