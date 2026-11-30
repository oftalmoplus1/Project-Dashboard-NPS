# Editor Visual — Fase 4E.1: pré-validação de publicação (sem habilitar publicação)

Data: 30/11/2026. Esta entrega implementa um **contrato puro e testável**, reutilizando o parser V1/V2 existente, e mostra aos administradores uma pré-validação por componente no Editor Visual.

## O que é funcional

- `assessEditorPublication(input)` aceita um documento de edição desconhecido, rejeita layouts inválidos, vazios, com campos extras, sobreposição ou configuração de fila fora do contrato existente.
- Verifica título obrigatório, conteúdo de texto não vazio, escolha de fonte, tipo de gráfico e métricas disponíveis.
- Identifica **por componente** problemas de homologação, sem aproveitar a validade de outros blocos para permitir publicação parcial.
- Preserva `listar_filas` como **última coleta**; nunca classifica sua prévia como histórico por período.
- `relatorio_chamadas` e a seleção histórica arbitrária permanecem bloqueadas até validação e integração específicas.
- Não há renderizadores publicados homologados na `main` até o desenvolvimento e os testes completos do monitoramento; o registro `HOMOLOGATED_PUBLICATION_RENDERERS` começa **vazio**, independentemente da prévia existente.
- O Editor Visual exibe as pendências ao administrador sem fazer POST, PUT ou RPC de publicação, e o botão **Publicar continua desabilitado**.
- Os testes exercitam tanto as rejeições reais quanto cenários hipotéticos com capacidade aprovada injetada exclusivamente pela chamada de teste. A definição de uma capacidade por si só **não** autentica nem publica.

## Segurança e limitações

O pré-validador na interface é apenas um diagnóstico amigável; não pode servir como decisão de segurança. O futuro endpoint de publicação deverá, no servidor e no banco, ler o documento salvo, conferir revisão e permissões, revalidar todas as regras, obter os renderizadores homologados de configuração **interna**, manter versão ativa isolada do rascunho e aplicar a operação em transação com auditoria.

**Nenhum SQL, GRANT, RLS, migração ou deploy é introduzido.** O Supabase self-hosted de produção não é alcançado pelas ferramentas conectadas. O requisito de **qualquer intervalo de datas** permanece; não converter a última coleta em resultado histórico, nem habilitar componentes de evolução por data antes da homologação de uma fonte histórica.

## Critérios de aceite deste incremento

1. Layout vazio/alterado/ilegítimo não é elegível.
2. Um bloco incompleto bloqueia o documento inteiro e recebe mensagem localizada.
3. Fontes históricas não homologadas, tipos de gráficos sem renderer e métricas legadas não podem ser publicados.
4. Texto sem conteúdo e título vazio impedem elegibilidade.
5. O Editor Visual mantém o botão Publicar inativo e apresenta diagnóstico sem acessar novas APIs.
6. Os testes unitários, lint, typecheck, build e smoke do Editor Visual e Call Center passam na CI.

## Próximo incremento

4E.2: inspecionar de forma read-only o contrato ACL e a estrutura real do Supabase self-hosted, projetar versões e validação no servidor. Migrar **somente** após revisão do preflight, backup/rollback e autorização específica do responsável. O protótipo da PR #38 exige revisão antes de qualquer merge.
