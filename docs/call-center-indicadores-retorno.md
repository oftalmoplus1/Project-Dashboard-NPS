# Visão geral — indicadores de retorno (rascunho)
  
## Incremento visual
- Adicionar os três cards solicitados, mantendo os demais indicadores. Taxa de atendimento = atendidas / recebidas × 100, reaproveitando a taxa validada do resumo. Hoje usa snapshot listar_filas; demais filtros usam o CDR. Denominador zero ou resumo indisponível resulta em —. A apresentação arredonda a uma casa decimal.
- Ligações sem retorno e taxa de recuperação: sem valor até confirmar as regras e a cobertura de dados. Nenhum valor da imagem é dado de produção. Comparações mensais/anuais indisponíveis até definir recortes comparáveis e validar cobertura; não misturar snapshot atual com CDR histórico.
  
## Decisões pendentes
- Definir população: chamadas recebidas ABANDON (proposta inicial, confirmar se NO ANSWER também entra).
- Definir retorno: ligação externa efetuada para o mesmo número após o abandono, atendida ou apenas tentada; confirmar janela (ex.: 24 horas) e se retorno recebido espontaneamente conta.
- Definir unidade de recuperação: chamada abandonada ou episódio por número; evitar que um retorno conte indevidamente várias vezes; decidir como lidar com abandonos repetidos, telefones ausentes, normalização, chamadas simultâneas e retornos após o fim do filtro.
- Definir comparação mensal/anual: recortes equivalentes e mesma fonte, sem misturar universos. Contagem: variação percentual se base positiva. Taxas: diferença em pontos percentuais. Ausência de dados não é zero.
- Verificar esquema de relatorio_chamadas (src/dst, id, init_time, call_direction, disposition, cobertura e semântica). Não enviar telefones ao navegador. Apenas agregados via RPC com autorização admin, revisar SQL e testar com dados sintéticos antes de qualquer mudança no banco.
  
## Aceite
- Taxa de atendimento concilia com o resumo em ambos os modos.
- Sem dados de retorno comprovados, não mostrar zero ou percentual inventado.
- Testes de janela, duplicidade, cobertura, comparação e RBAC necessários antes de considerar os indicadores de retorno funcionais. Rascunho não deve ser integrado até a conclusão dessas regras.
