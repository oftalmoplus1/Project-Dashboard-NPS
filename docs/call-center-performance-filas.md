# Performance por fila

A Visão geral / Hoje exibe o mesmo snapshot validado de listar_filas, com barras horizontais por chamadas recebidas em ordem decrescente como padrão. O seletor Gráfico/Tabela alterna localmente, sem nova consulta ou alteração de métricas, filtros ou permissões. A tabela mantém nomes originais e quatro contagens; o gráfico usa aliases conhecidos e preserva nomes desconhecidos. Valores zero não geram barras artificiais. Tooltip compartilhado mostra recebidas, atendidas, abandonadas e em espera; teclado e toque suportados. Azul marinho conforme referência, azul institucional mais claro no tema escuro. A preferência vale enquanto o painel está montado; nova entrada inicia em Gráfico. A informação de última coleta e a ressalva de snapshot são preservadas. Não altera dados, API, SQL nem outras abas.

Aceite: gráfico padrão, alternância bidirecional, mesma contagem, tooltip, layout móvel e temas; verificar CI e ambiente real antes de publicar.
