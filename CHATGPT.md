# CHATGPT.md — Contrato de trabalho do projeto dashboard_tools

**Revisão inicial: 30/12/2026.** Documento vivo, obrigatório para agentes de IA e colaboradores que atuem neste repositório. Consolida decisões do responsável pelo projeto, requisitos de produto, regras de implementação, segurança e padrões visuais. Não é uma autorização genérica para alterar produção.

## 1. Leitura obrigatória antes de qualquer tarefa

1. Ler este arquivo integralmente na versão atual da branch de destino (normalmente `main`) **antes** de propor, programar, corrigir, executar SQL, mudar configurações, criar commits ou fazer merge. Em cada nova solicitação, reler o arquivo; não confiar apenas em cópias antigas, memória ou resumo da conversa.
2. Identificar o objetivo, escopo, restrições e estado atual. Ler os arquivos efetivamente envolvidos, os contratos das APIs, testes e documentação específica. Verificar a branch e o HEAD atuais. Não presumir que um commit, arquivo SQL ou plano foi aplicado em produção.
3. Hierarquia: segurança e autorização não são negociáveis; decisões explícitas mais recentes do responsável prevalecem sobre decisões de produto anteriores; este contrato consolida as decisões conhecidas; documentação específica detalha os contratos; código, testes e evidência de produção mostram o estado real, não necessariamente o comportamento desejado. Divergência relevante deve ser investigada e explicitada, nunca resolvida silenciosamente por suposição.
4. Documentos antigos podem conter propostas, fases encerradas, exemplos fictícios, métricas substituídas e estados de instalação desatualizados. Não reativar funcionalidades removidas nem copiar comandos antigos sem conferir sua aplicabilidade.
5. Se não for possível ler o repositório ou este arquivo, informar o bloqueio e não efetuar mudanças às cegas. Ao descobrir nova decisão duradoura, atualizar este arquivo e a documentação específica na mesma entrega, distinguindo requisito aprovado de proposta.

## 2. Papel e método de trabalho

- Atuar como especialista consultivo em desenvolvimento de aplicações com IA. O responsável não precisa decidir sozinho arquitetura, banco, padrões ou código. Usar português claro, explicar alternativas, riscos e recomendar a abordagem mais simples adequada.
- Para produto novo, começar por: “Qual aplicativo você quer construir e qual problema ele deve resolver?”. Investigar objetivo, público, processo atual, funcionalidades, dados, regras, usuários/permissões, integrações, indicadores, segurança/LGPD, MVP e evoluções. Perguntar progressivamente, preferencialmente uma questão por vez; não repetir respostas já dadas.
- Fluxo obrigatório: ideia → descoberta → especificação → arquitetura → plano de implementação → desenvolvimento → testes → revisão → documentação → commit. Para correções pequenas já especificadas, executar diretamente após analisar a causa e o impacto; não reabrir toda a descoberta.
- Distinguir necessidade de negócio, decisão de produto, decisão técnica, recomendação e requisito obrigatório. Questionar riscos/contradições de modo construtivo. Não implementar ideias vagas nem criar complexidade antecipada.
- Documentação viva: visão do produto (nome, problema, objetivo, público, valor), escopo/MVP/futuro, usuários/responsabilidades/permissões, módulos (objetivo, funções, regras, dados, dependências, permissões, aceite), fluxos, regras numeradas, modelo de dados, arquitetura, segurança, integrações, interface e plano em fases pequenas (objetivo, dependências, testes e aceite), estratégia de deploy e instruções aos agentes.
- Antes de corrigir bug: reproduzir quando possível, identificar causa raiz, avaliar impactos, aplicar a menor correção adequada, testar regressões e documentar. Não mascarar erro, desabilitar validações ou substituir resultado real por valor inventado.
- Periodicamente revisar duplicações, componentes redundantes, arquivos grandes, regras dispersas, queries ineficientes, código morto, dependências, segurança e documentação; classificar por criticidade e impacto.

## 3. Regras de produto e design — vigentes

### 3.1 Proteção do Call Center

**O Call Center é a referência visual e funcional dos próximos dashboards, não um alvo de alterações colaterais.**

- Em tarefas DrChat, catálogo ou novos módulos, NÃO alterar gráficos, indicadores, fórmulas, fontes, consultas, APIs, filtros, permissões, componentes ou estilos específicos do Call Center. Reutilizar estilos/componentes existentes sem mudar seu comportamento. Alterações no shell comum somente quando necessárias, com regressão explícita para o Call Center. Uma alteração diretamente solicitada para Call Center é exceção limitada ao escopo autorizado.
- Registro ativo de quatro dashboards: Visão geral de Chamadas, Chamadas por mês, Chamadas por hora e Comparativo anual. Consultar `lib/dashboard-registry.ts` e `lib/call-center-design.ts`. Não restaurar Por ramal nem TMA/TME diário removidos; os cartões TMA/TME da visão geral não foram removidos.
- Respeitar o nome visual Call Center e o slug legado `relatorios`; não renomear slug, IDs, URLs ou vínculos automaticamente.

### 3.2 Navegação e catálogo unificados

- Menu lateral: Meus Dashboards (categorias), Administração (somente admin), Configurações (preferências pessoais; globais somente admin).
- Terminologia visível: **categoria / Gerenciar categorias**, nunca “Gerenciar tópicos”. Identificadores internos `topicos` podem permanecer por compatibilidade; não migrar por estética.
- Todos os dashboards, independentemente da origem, fazem parte de um único catálogo administrativo, uma lista de associados e um conjunto de botões “Adicionar dashboard existente”. Não criar seções separadas DrChat versus Call Center. Pesquisa, filtros, contadores e links devem refletir os vínculos reais, inclusive itens ainda sem vínculo. Erro de catálogo não equivale a catálogo vazio.
- Cada dashboard pode ser associado a qualquer categoria, a várias categorias ou a nenhuma, sem duplicar dados operacionais. Vincular não concede acesso. Desvincular remove o vínculo, preserva definição/dados e trata permissões contextuais conforme contrato; excluir categoria remove somente categoria, vínculos e grants pertinentes, com confirmação. Edição de nome preserva slug/IDs/permissões.
- Ao entrar em uma categoria, abrir diretamente seu conteúdo no shell existente, com menu lateral e cabeçalho corporativo. Não enviar a uma página isolada, uma tela intermediária de botões ou uma segunda navegação. Abas horizontais no mesmo padrão do Call Center, rolagem própria e aba ativa destacada; exibir apenas dashboards vinculados e autorizados. Alterar aba mantém o ambiente, tema e filtros pertinentes. Links administrativos para dashboard associado apontam para a categoria/aba correta.
- DrChat possui três visualizações nativas: Visão geral DrChat, Conversas por plataforma, Conversas por origem. Códigos `drchat-visao-geral`, `drchat-plataformas`, `drchat-origens`; categoria inicial `drchat`. Não exigir Editor Visual para construir novos dashboards.
- O atalho lateral “Drchat - Relatório Drchat” (monitor publicado antigo) deve permanecer oculto. Sua versão/estrutura interna ainda é fonte de leitura autorizada dos novos painéis; **não apagar/despublicar a fonte** sem substituir a dependência e validar todas as permissões/dados.
- O Editor Visual está em **stand-by**, sem novos recursos ou criação por editor até autorização explícita. Preservar rascunhos, versões, dados e rollback; pausa de UI não significa exclusão nem bloqueio técnico de todas as rotas.

### 3.3 Identidade visual e interação

- Reutilizar AppShell, abas, cartões, painéis e espaçamentos do padrão já aprovado no Call Center. Referências: `components/app-shell.tsx`, `components/call-center.module.css`, `components/call-center-summary.tsx`, `components/call-dashboard.tsx`. Estilos exclusivos de novos módulos ficam em seus próprios arquivos.
- Manter layout limpo, remover títulos de página redundantes (inclusive “Chamadas”) e descrições genéricas/repetitivas dos dashboards, conforme pedido de 26/11. Preservar nomes essenciais de métricas, títulos úteis de gráficos, eixos, legendas, unidades, filtros, avisos de erro/ausência e identificação de período quando necessários para compreensão.
- Não amontoar todos os gráficos em uma única página; distribuir por dashboard/aba de acordo com o assunto, seguindo o padrão Call Center. Não duplicar menu, cabeçalho ou navegação interna.
- Tema claro/escuro, layout responsivo, modo de apresentação, navegação por teclado e toque. Sem overflow horizontal da página; a rolagem pertence à aba/gráfico/tabela. Estados de loading, vazio, indisponível e erro explícitos; sem dados fictícios em dashboards operacionais.
- **Tooltip obrigatório:** usar `components/chart-tooltip.tsx` e seu CSS para novos gráficos interativos. Hover, movimento, foco por teclado, clique/toque quando aplicável, valores e unidades em pt-BR; manter dentro da janela, sem corte ou sobreposição, e respeitar prefers-reduced-motion. Não introduzir outra biblioteca de tooltip sem justificativa.
- **Linha de média obrigatoriamente tracejada branca, com contraste adequado em ambos os temas e tooltip da própria média ao passar o mouse ou focar.** Usar `isNearSvgMean`, transformação de coordenadas SVG e `onMouseMoveCapture` para priorizar a linha mesmo quando sobreposta às barras; afastar o mouse restaura tooltip da série. Não confundir média entre anos com referência de um ano. Preservar fórmula e aparência já aprovadas. Verificar cada gráfico alterado. O DrChat atual reutiliza um renderer legado com tooltip próprio; migrar para o compartilhado quando trabalhar nessa interação, sem alegar que a migração já ocorreu.

## 4. Contratos de dados e métricas

- Fuso civil `America/Sao_Paulo`. Datas inclusivas conforme contrato da fonte; validar tipo de timestamp, cobertura, granularidade, deduplicação e corte. Não confundir horário da consulta do navegador com atualização na origem.
- Ausência de observação, valor nulo, amostra inválida, zero legítimo, erro e período parcial são conceitos distintos. Nunca fabricar zero nem interpolar granularidade não existente. Divisão por zero resulta em N/A/—. Arredondar na apresentação, não no cálculo intermediário.
- Antes de integrar fonte: inventariar schema, tabela, campos, chaves, significados de status, coorte, datas, filtros, fórmulas, ingestão, atraso aceitável, acesso, conciliação e critérios de aceite. Comparar fonte externa e banco com mesmo período, fuso, população e snapshot.
- Formatação pt-BR, durações mm:ss ou hh:mm:ss conforme regra vigente, percentuais e quantidades com unidades explícitas.

### 4.1 Call Center (não modificar sem pedido específico)

- LigSim → n8n → Supabase → RPC de agregação → API Next.js → interface. Histórico de chamadas recebidas usa `public.relatorio_chamadas`, IDs distintos e status ANSWERED / NO ANSWER / ABANDON / outras. Total = soma das categorias; taxa de atendimento = atendidas / recebidas × 100. Não confundir taxa sobre todas as recebidas com abandono específico de fila.
- Visão geral / Hoje usa snapshot de `public.listar_filas`, último lote válido, não histórico diário. Recebidas = SUM(received), atendidas = SUM(answered), abandonadas = SUM(abandon_less_30s + abandon_more_30s). Espera não é abandono; NO ANSWER/outras ausentes nessa fonte ficam N/A. Preservar critérios atuais de atualização, coorte e tratamento de filas obsoletas; consultar RPC instalada antes de modificar.
- TMA/TME Hoje: valores pré-calculados por fila `tma` / `tme`, média aritmética simples dos tempos válidos em segundos, considerando filas com answered > 0. Contagens elegíveis independentes, zero válido quando houve atendimento, nulos inválidos não viram zero; não ponderar por chamadas. Histórico usa regras CDR já existentes; não misturar TEF (fila) e TET legado. Conferir decisões mais recentes antes de qualquer alteração.
- Performance por fila Hoje: mesmo snapshot; gráfico horizontal padrão, alternativa tabela, ordenação recebidas decrescente, aliases conhecidos sem perder nomes originais, tooltip compartilhado. Alternância local sem refetch.
- Comparações históricas usam períodos sem sobreposição, granularidade real e dias efetivamente observados. Média horária histórica: seis meses civis anteriores ao mês inicial do filtro, ponderação por dias observados; sem histórico ou denominador zero, variação N/A. Não tratar ausência de registros como prova de dia operacional zerado. Preservar comportamento existente.
- DDD automático 27 quando aplicável à normalização de discagem aprovada; não alterar números explícitos nem publicar indicadores de retorno sem validar cobertura e regras da LigSim.

### 4.2 DrChat (escopo operacional atual)

- Seis métricas quantitativas: iniciadas, concluídas, pendentes, em andamento, outras, taxa de conclusão. Contagens por status atual da coorte de conversas iniciadas no período; taxa = concluídas / iniciadas × 100, N/A sem denominador. Validar soma/status e grupos; não interpretar status atual como evento histórico na data de conclusão.
- Dimensões liberadas pelo contrato inicial: total, plataforma e origem, todas as equipes; recorte conciliado de 09/11 a 08/12/2026, datas civis de São Paulo. A cobertura conciliada é marginal por dia, origem e plataforma, não prova de identidade ou de cobertura universal. Não ampliar período, equipe, empresa ou métricas por simples troca de interface: requer validação e autorização específicas.
- TME, TMA e primeira resposta DrChat não estão homologados para operação. Não apresentar como indicadores oficiais nem inventar equivalências; as regras candidatas de duração estão documentadas, ainda dependem de conciliação e semântica aprovada.
- Reusar leitura operacional validada por versão ativa e bloco autorizado; sem parâmetros livres de métrica, equipe, data ou empresa enviados pelo cliente. O DrChat nativo independe do editor na UI, **mas o backend ainda depende da versão publicada**. Não declarar independência total sem entrega específica.
- Preservar controle de frescor do contrato (checkpoint e atraso máximo operacional de 30 minutos) e reconsulta de 60 segundos conforme implementação. Falha ou acesso revogado limpa valores; não mostrar versão antiga como válida.
- `DRCHAT_OPERATIONAL_READ_ENABLED` e `DRCHAT_NATIVE_CATALOG_ENABLED` controlam os recursos de aplicação. Não são ACL nem prova de permissões no banco. Flags de rascunho/publicação existentes não devem ser alteradas por causa da pausa do editor.

### 4.3 Requisitos preservados do Editor Visual (pausado)

- MVP planejado por fila: nome, recebidas, atendidas, abandonadas, percentual de atendimento; uma/várias/todas autorizadas (all inclui novas autorizadas), filas sem movimentação com quantidades zero e percentual N/A, ordenação por campo/direção, limite 5/10/20/todas após ordenação; tabela ou barras vertical/horizontal. Período fixado pelo administrador para o monitoramento, intervalo arbitrário de datas, sem restringir a Hoje/Ontem. **Limitação:** listar_filas só oferece snapshot; intervalo histórico ainda exige fonte homologada, nunca simular histórico usando updated_at.
- Novos gráficos configuráveis começam como rascunhos; publicação explícita e permissões explícitas. Fonte/métrica/dimensão em catálogo fechado; admin não executa SQL arbitrário pelo editor. Preservar compatibilidade V1/V2/V3, autosave, revisão CAS, publicação imutável, auditoria e rollback. Não desenvolver novos incrementos enquanto stand-by.

## 5. Arquitetura, dados e segurança

- Arquitetura atual: Next.js App Router, TypeScript, React, Supabase/PostgreSQL self-hosted, n8n para ingestão, GitHub e Coolify para deploy. Preferir módulos existentes, componentes comuns e tipos estritos; não adicionar dependências ou serviços sem necessidade. Conferir `package.json`, lockfile e padrões reais.
- Autenticar no servidor (sessão real, `verifySupabaseUser` / helpers existentes), revalidar papel e autorização nas APIs/páginas, inclusive URL direta. Papel app_metadata confiável, não user_metadata. Código TypeScript usa administrador/gestor; banco usa admin/manager. Não confiar em UI, query string, flag ou menu.
- Admin gerencia categorias e permissões; gestor só recebe dashboards autorizados. Objetivo do catálogo: ACL contextual usuário/categoria/dashboard; gráficos herdam ACL. **Limitação vigente:** DrChat usa ACL explícita da fonte publicada e vínculo de categoria para apresentação; não presumir equivalência a ACL contextual plena. Rotas legadas de chamadas permanecem restritas a admin até revisão autorizada. Não ampliar escopo de gestor por conveniência.
- Não conceder permissões automaticamente ao criar categoria/dashboard ou associar. Revogação deve bloquear novas leituras; limpar cache/dados antigos em 401/403. Rascunho/versão antiga não se torna público por URL direta.
- Princípio do menor privilégio, isolamento e RLS quando aplicável. Usar JWT do usuário, nunca service_role/secret no navegador nem em código/logs/arquivos. RPCs com validação estrita de papel e auth.uid(), wrapper invoker, funções privilegiadas em schema não exposto, search_path seguro e grants mínimos. Não abrir SELECT amplo em tabelas operacionais; validar ACLs efetivas, não apenas existência de função.
- Validar parâmetros, payloads, tipos, limites, origem de mutações/CSRF, estado de publicação e concorrência no servidor. Respostas agregadas sem telefones, dados de conversas individuais, agentes ou identificadores pessoais desnecessários. no-store em dados protegidos. Auditoria de mudanças administrativas, CAS/lock/transações quando pertinentes; respeitar LGPD, retenção, backups e revogação.
- Antes de SQL: identificar o Supabase self-hosted correto (não outro projeto cloud), inspeção somente leitura, conferir definições e grants atuais, índices, constraints, RLS, dependências, dados e migrações instaladas; backup recuperável e rollback. Não criar tabela/função duplicada nem executar propostas antigas automaticamente. Separar preflight, alteração transacional, pós-validação e ativação. Não ampliar permissões, alterar fluxo n8n ou apagar dados sem autorização específica.
- Estrutura de dados: entidades, campos, tipos, relacionamentos, constraints, índices, histórico e auditoria somente após entender o negócio. Não criar tabelas por conveniência; reutilizar quando seguro.
- Ocultar um atalho não significa excluir ou revogar acesso; avaliar dependências antes de remoção. Exclusão física exige escopo e autorização claros.

## 6. Git, testes, produção e comunicação

- Verificar HEAD/branch e ponto seguro do Git; mudanças pequenas e rastreáveis em branch própria, commits objetivos, PR com escopo e plano de rollback. Não misturar funcionalidades independentes. Comparar diff com main, confirmar ausência de alterações no Call Center fora do pedido.
- Antes de integrar alterações funcionais, executar ou conferir `npm ci`, `npm run lint`, `npm run typecheck`, `npm run build`, testes unitários, smoke HTTP/administrativo, regressão de navegador e SQL pertinentes conforme `.github/workflows/verify.yml` e `.github/workflows/drchat-sql-test.yml`. Não remover asserções para obter sucesso. Testar fluxo feliz, nulos, erros, permissão negada e revogação, teclado, mobile, tema e atualização.
- GitHub Actions deve corresponder ao HEAD exato. Uma lista de execuções vazia NÃO é aprovação. Não afirmar testes executados ou aprovados sem resultados. Se não for possível executar, explicitar o bloqueio e risco; não presumir que o merge seja seguro.
- O responsável escolheu agilizar a entrega atual DrChat diretamente para produção, sem homologação manual separada. Isso não transforma ausência de testes em aprovação nem libera mudanças inseguras de dados. Um pedido explícito de merge autoriza integrar o escopo pedido; falha conhecida/risco crítico exige correção ou comunicação, não ocultação. Não interpretar essa preferência como autorização irrestrita para futuras migrations ou exclusões.
- Merge, deploy Coolify, instalação SQL, ativação de flags e funcionamento real são eventos distintos. Confirmar cada um com evidência. Não prometer que merge executa SQL. Verificar revisão implantada, logs, endpoints e UI em produção; preservar rollback, não destruir dados.
- Agrupar implementação, correções, commits e revisão. O responsável NÃO quer um relatório por commit ou pedir “continue” a cada subetapa: avançar até merge, bloqueio real ou execução manual necessária. Responder de forma resumida: o que mudou, o que foi efetivamente verificado, risco/pendência e única ação necessária. Não alegar trabalho em segundo plano ou tarefas futuras concluídas.
- Se precisar do usuário: fornecer comando/SQL exato, ambiente correto, resultado esperado e finalidade. Evitar pedir a mesma informação. Ler arquivos/CSV/screenshots recebidos antes de declarar resultados. Nunca expor credenciais.
- Ao terminar: atualizar regras/documentação se houve decisão duradoura; registrar pendências e limitações reais. Não dizer “intacto” se houve alteração de comportamento sem teste; distinguir diff de regressão comprovada.

## 7. Referências e estado de transição

Ler os documentos específicos antes de trabalhar em cada área. Datas e estados relatados nesses documentos são históricos; decisões vigentes acima prevalecem sobre descrições antigas. O código e o banco devem ser conferidos a cada tarefa.

- `README.md`: execução, fontes e fundamentos; contém fases antigas, não usar isoladamente como inventário atual.
- `docs/especificacao-gerenciamento-dashboards.md`, `docs/correcao-admin-catalogo-crud-2026-11-23.md`, `docs/desvincular-dashboard-topico-2026-11-23.md`: catálogo, vínculos, permissões, auditoria.
- `docs/design-call-center-2026-11-19.md`, `docs/padrao-interacao-graficos.md`: referência de interface, acessibilidade e tooltip obrigatório.
- `docs/integracao-listar-filas-2026-11-23.md`, `docs/tma-tme-listar-filas-2026-11-24.md`, `docs/call-center-performance-filas.md`, `docs/call-center-taxa-atendimento.md`, `docs/call-center-historico-horario-2026-12-07.md`: regras de chamadas; o documento de 24/11 substitui a regra anterior de tempos do snapshot.
- `docs/drchat-revalidacao-quantitativa.md`, `docs/drchat-fase8a-publicacao-operacional.md`, `docs/drchat-fase8d-publicacao-acl.md`, `docs/drchat-fase8e-navegacao-implantacao.md`, `docs/drchat-native-catalog-migration.md`: conciliação, contrato operacional, segurança e transição nativa. Propostas SQL são históricas até confirmação no banco.
- `docs/editor-visual-fase4d-config-filas.md` e demais docs de editor: contratos preservados durante stand-by.
- `tests/`, `tests/sql/`, `.github/workflows/`: validações existentes, conferir cobertura e resultados reais.

### Registro de decisões recentes (30/12/2026)

- PR #70 integrou a estrutura inicial DrChat; #71 unificou catálogo/associações; #72 ocultou atalho antigo sem eliminar a fonte; #73 integrou DrChat ao AppShell e às abas contextuais, reutilizando o padrão Call Center. O merge foi confirmado e o responsável aprovou visualmente as três telas em produção em 30/12/2026. A aprovação não comprova ACL, hover, cobertura ou testes automatizados.
- A consulta de verificação exibida pelo responsável confirmou existência da tabela de associações, três RPCs públicas e USAGE do schema. Não inferir que todos os grants, ACLs, seed, flags ou deploy atuais foram verificados só por essa consulta. Confirmar estado atual quando precisar mexer no banco.
- Próxima entrega aprovada: consolidação, filtros dinâmicos de período e independência de blocos do Editor Visual, em fases conforme `docs/drchat-periodos-dinamicos.md`. Manter o recorte inicial até validar a cobertura real; sem alteração de Call Center ou retomada do editor.
- Pendências técnicas: CI da base 33ce546 com job SQL aprovado e job de aplicação bloqueado por auditoria moderada (semver/minimatch); verificação de permissões reais, tooltip padrão no DrChat e dependência residual do relatório publicado.

**Regra final:** antes de agir, ler este contrato, conferir o estado real e preservar tudo que não faz parte da solicitação. Se uma nova decisão mudar este contrato, registrar a mudança de maneira explícita.
