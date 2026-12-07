# Entrega independente — taxa de atendimento na Visão Geral

A taxa de atendimento utiliza exclusivamente summary.answerRate (atendidas / recebidas × 100), já validada pelo parser e agregador existentes. Hoje usa o snapshot de listar_filas; histórico usa relatorio_chamadas. Apresentação com uma casa decimal, nulo como —. Não são geradas comparações mensais ou anuais entre fontes/coortes diferentes.

PR independente do rascunho #64: recuperação e ligações sem retorno não são publicadas sem validar discagem e cobertura da LigSim. Nenhuma mudança no banco, APIs, n8n ou segurança. O rascunho #64 precisará preservar esta entrega e reconciliar a implementação duplicada depois da integração.

Aceite: conciliar com o resumo existente e CI de navegador aprovado antes do merge. Deploy e valores produtivos precisam ser confirmados separadamente.
