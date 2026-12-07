# Visão geral — indicadores de retorno (rascunho)
  
## Incremento visual
- Adicionar os três cards solicitados, mantendo os demais indicadores. Taxa de atendimento = atendidas / recebidas × 100, reaproveitando a taxa validada do resumo. Hoje usa snapshot listar_filas; demais filtros usam o CDR. Denominador zero ou resumo indisponível resulta em —. A apresentação arredonda a uma casa decimal.
- Ligações sem retorno e taxa de recuperação: sem valor até confirmar as regras e a cobertura de dados. Nenhum valor da imagem é dado de produção. Comparações mensais/anuais indisponíveis até definir recortes comparáveis e validar cobertura; não misturar snapshot atual com CDR histórico.
  
## Decisões pendentes
- Regra aprovada pelo responsável em 07/12/2026: chamada recebida ABANDON é recuperada somente por ligação externa efetuada para o mesmo número, ANSWERED, após o abandono e em até 24 horas. NO ANSWER, tentativas sem atendimento e nova ligação recebida espontaneamente não contam como retorno.
- Definir unidade de recuperação: chamada abandonada ou episódio por número; evitar que um retorno conte indevidamente várias vezes; decidir como lidar com abandonos repetidos, telefones ausentes, normalização, chamadas simultâneas e retornos após o fim do filtro.
- Definir comparação mensal/anual: recortes equivalentes e mesma fonte, sem misturar universos. Contagem: variação percentual se base positiva. Taxas: diferença em pontos percentuais. Ausência de dados não é zero.
- Verificar esquema de relatorio_chamadas (src/dst, id, init_time, call_direction, disposition, cobertura e semântica). Não enviar telefones ao navegador. Apenas agregados via RPC com autorização admin, revisar SQL e testar com dados sintéticos antes de qualquer mudança no banco.
  
## Aceite
- Taxa de atendimento concilia com o resumo em ambos os modos.
- Sem dados de retorno comprovados, não mostrar zero ou percentual inventado.
- Testes de janela, duplicidade, cobertura, comparação e RBAC necessários antes de considerar os indicadores de retorno funcionais. Rascunho não deve ser integrado até a conclusão dessas regras.

## Próximo passo: diagnóstico somente leitura
- Verificar colunas e tipos de `relatorio_chamadas`, distribuição agregada de direções/status e cobertura de src/dst, sem extrair telefones. Confirmar se horário de início permite medir a janela após o abandono ou se existe horário de encerramento adequado.
- Recomendação a validar: um retorno confirmado recupera apenas o abandono elegível mais antigo ainda não recuperado do mesmo telefone (FIFO); chamadas recentes cuja janela de 24h ainda não terminou são pendentes, não vencidas. Comparações de recuperação consideram apenas coortes com janela encerrada, com a mesma origem e recortes equivalentes.
- Não instalar SQL nem preencher os cards com estimativas antes de confirmar a granularidade e a identificação de chamadas externas.

Diagnóstico versionado: `docs/sql/diagnostico_recuperacao_chamadas.sql`. Executar no SQL Editor da instância self-hosted e exportar o resultado agregado (seis linhas). Não usar o projeto cloud de outro aplicativo. O relatório não demonstra por si só que src/dst identificam telefones externos, que o timestamp representa o abandono ou que todos os dias foram coletados integralmente. A normalização e o pareamento definitivo dependem desses resultados. Não há DDL, alteração de grants ou exposição de telefones.

## Resultado do primeiro diagnóstico (07/11–06/12/2026)
- 9.322 recebidas, 6.267 atendidas, 1.770 ABANDON, 1.285 NO ANSWER; 39 efetuadas ANSWERED e 97 NO ANSWER; 30 dias com registros, sem IDs duplicados ou telefones ausentes na amostra. Isso não comprova completude da coleta.
- Origem dos abandonos: 93 com 10 dígitos, 1.671 com 11, 6 com 14. Destino das efetuadas atendidas: 3 com 8, 26 com 9, 4 com 11, 6 com 12. Não inferir DDD por sufixo, nem presumir que 39 retornos sejam recuperações. É necessário confirmar convenções de discagem e cobertura da fonte.
- Colunas final_time (timestamptz), dr_returned_attemps (smallint) e has_intelligence (boolean) identificadas. A janela deve partir do fim do abandono, não início, quando final_time válido. Campo de tentativas não comprova atendimento. Verificar semântica com provedor e origem n8n.
- Diagnóstico complementar `docs/sql/diagnostico_recuperacao_formatos_tempos.sql` agrega formatos, consistência temporal e tentativas nativas sem expor telefones. Não executado no banco real. Não implementar normalização por suposição.
