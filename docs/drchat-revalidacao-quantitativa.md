# DrChat — Resultado da revalidação quantitativa

Data: 10/12/2026. Evidências lidas diretamente: Supabase Snippet Untitled query 919 (1).csv (11 linhas, snapshot 12:02:03 UTC) e (2).csv (32 linhas, snapshot 12:02:22 UTC). Recorte de criação 09/11–08/12/2026, America/Sao_Paulo; referência agregada do relatório original deduplicado embutida nos scripts.

## Resultado
- 24.989 conversas no relatório e no Supabase, déficit anterior de 1.122 eliminado após catch-up incremental. Todos os 30 dias coincidem em total, contato, empresa, WhatsApp e WebChat (comparações marginais, não prova de igualdade por ID ou cruzamento entre dimensões). Contato 14.203, empresa 10.786, WhatsApp 19.558, WebChat 5.431.
- Status relatório -> banco: concluídas 24.592 -> 24.834 (+242), pendentes 237 -> 18 (-219), em andamento 160 -> 137 (-23), outras 0 -> 0. Taxas 98,4113% -> 99,3797%. Diferenças diárias de concluídas: 18/11 +1, 02/12 +7, 03/12 +1, 05/12 +1, 07/12 +80, 08/12 +152. Compatíveis com evolução do estado após exportação; não comprovam transições individuais.
- Empresa única válida, zero reservas ativas, zero registros existentes não sincronizados no recorte. Histórico 09/12 03:00 UTC, incremental 10/12 11:55 UTC; atraso de 7,06 e 7,37 minutos nos snapshots. Auditoria n8n ainda com 17 janelas incrementais confirmadas, 2473 leituras, 2462 gravações e 11 iguais; última execução 56395 manual. Agendamento automático ainda sem nova evidência independente.

## Durações e regra de negócio
| Métrica | Relatório | Supabase | Amostras relatório/banco |
|---|---|---|---|
| TME geral | 08:26:59 | 04:51:30 | 625/1420 |
| TME contato | 08:26:59 | 09:37:57 | 625/685 |
| TME empresa | N/A | 00:24:33 | 0/735 |
| TMA concluídas | 08:46:35 | 09:03:41 | 24592/24834 |
| Primeira resposta | 04:09:48 | 04:55:01 | 1483/1543 |

Banco: 610 tempos de espera zero (todos empresa e WhatsApp), 23569 ausentes, 138 >24h, nenhum inválido; TMA 2508 >24h, 1 zero, nenhum inválido ou ausente em concluídas. TME contato soma 23754052 s, empresa 1082403 s; total 24836455 s. Não excluir zeros globalmente. A amostra de contato aumentou em 60 e a soma em 4742353 s; diferenças de snapshots não comprovam que sejam 60 registros novos individualmente. TME candidato: média ponderada de tempos válidos exclusivamente das conversas iniciadas pelo contato, sem excluir zeros válidos nem limitar duração, N/A sem amostra. Requer confirmação da regra de negócio e novo relatório do mesmo intervalo, filtros e fuso, comparado com consulta próxima à exportação. Não alterar fórmula vigente nesta etapa. Validar igualmente semântica de TMA e primeira resposta. Cobertura quantitativa aprovada apenas neste recorte, não garantia universal de identidade/completude. Coolify e JWT real ainda sem confirmação, publicação operacional bloqueada. Nenhum SQL de escrita ou mudança de workflow realizado.
