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
