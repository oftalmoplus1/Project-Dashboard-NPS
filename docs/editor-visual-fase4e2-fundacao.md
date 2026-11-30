# Editor Visual — Fase 4E.2: fundação segura para publicação, ACL e versões

**Estado:** proposta técnica para revisão, sem ativação de publicação ou migração no banco produtivo. **Base:** 4E.1 integrada (PR #58), especificação 4E (PR #57).

## 1. Diagnóstico da base

- `dashboard_catalog.dashboards` já guarda `estado` (`rascunho`/`publicado`), `publicado_em` e metadados; há uma constraint de consistência entre estado e data. Antes de adicionar `despublicado`, deve-se inventariar a constraint efetivamente instalada e a presença de dashboards legados.
- `dashboard_catalog.editor_layout_rascunhos` contém `blocos` JSONB e `revisao`, com escrita CAS em RPC privilegiada. A API atual de layout só aceita dashboards personalizados em rascunho. Não ampliar essa RPC sem revisão da versão V2 realmente instalada.
- `dashboard_catalog.acesso_dashboards` existente é contextual a `(usuario_id, topico_id, dashboard_id)` e depende de acesso ao tópico. **Não** usar essa tabela como ACL individual global dos novos dashboards; fazê-lo quebraria o requisito de permissão individual independente de tópico e criaria risco de compatibilidade dos dashboards legados.
- `dashboard_catalog.auditoria` já existe e deve preservar eventos mesmo quando versões restauráveis forem descartadas.
- O validador 4E.1 é diagnóstico client-side; o registro de renderizadores homologados continua vazio. Nenhum layout deve ser publicado com esse registro vazio.
- Não há conexão confirmada com o Supabase **self-hosted** de produção nem com o Coolify. Não utilizar outro projeto Supabase.

## 2. Modelo-alvo proposto (somente dashboards personalizados)

### 2.1 Ciclo de vida
Separar **estado** de **publicação histórica**: `rascunho` (nunca publicado), `publicado` (leitura habilitada) e `despublicado` (já publicado, leitura de gestores bloqueada). Campos candidatos em `dashboards`: `primeira_publicacao_em`, `versao_ativa_id` e `revisao_publicacao` (CAS). A coluna existente `publicado_em` requer definição inequívoca: timestamp da ativação vigente, nunca indicador exclusivo de primeira publicação.

**Compatibilidade:** primeiro inventariar RPCs, views e check constraints que assumam apenas `rascunho`/`publicado`. Não substituir constraints em produção antes dessa análise.

### 2.2 Configuração publicada
Nova tabela privada proposta: `dashboard_catalog.versoes_publicadas`:
`id uuid PK`, `dashboard_id uuid NOT NULL FK`, `numero bigint NOT NULL`, `blocos jsonb NOT NULL`, `revisao_origem bigint NOT NULL`, `origem text NOT NULL` (`publicacao_inicial`, `atualizacao_automatica`, `restauracao`), `versao_restaurada_id uuid NULL`, `criado_por uuid NOT NULL`, `criado_em timestamptz NOT NULL`; `UNIQUE(dashboard_id, numero)`.

A versão ativa é apontada por `dashboards.versao_ativa_id`, com FK composta ou trigger verificando que pertence ao mesmo dashboard. **Nunca** fazer leitura de rascunho na API de monitoramento. Cada versão é cópia integral e imutável do documento validado. Rotação mantém até 50 versões restauráveis, **incluindo a ativa**; auditoria nunca é expurgada por essa rotina.

### 2.3 Permissão individual
Nova tabela privada proposta: `dashboard_catalog.permissoes_dashboard_personalizado`: `dashboard_id uuid`, `usuario_id uuid`, `concedido_por uuid`, `concedido_em timestamptz`, PK (`dashboard_id`, `usuario_id`). Identidade referenciada em `auth.users`; somente gestores elegíveis entram no conjunto. Tabela separada de `acesso_dashboards` contextual legado.

Revisão ACL por dashboard (`revisao_permissoes bigint`, CAS); gravar o **conjunto completo** após clicar `Salvar permissões`, em transação, auditando individualmente concessões/revogações. A seção só existe se `primeira_publicacao_em IS NOT NULL`, inclusive quando despublicado. Nenhuma seleção local muda o servidor até confirmação.

### 2.4 Autorização de leitura
Exigir, **na API e na função de banco**, autenticação válida, perfil autenticado obtido de `auth.users.raw_app_meta_data`, `estado='publicado'`, `versao_ativa_id IS NOT NULL`, grant individual vigente para gestor. Administradores podem consultar conforme a política administrativa. Acesso a tópico **não** substitui grant do dashboard. Gravações administrativas usam identidade + role admin revalidados no banco, bloqueios de linha, CAS e auditoria na mesma transação.

Tabelas privadas com RLS habilitada e sem grants diretos para `anon`/`authenticated`; RPC pública `SECURITY INVOKER` chama função interna com privilégios mínimos, `search_path=''`, verificação explícita de identidade e owner auditado. Respostas HTTP privadas: `Cache-Control: private, no-store`. Nunca expor `service_role` ao navegador.

## 3. Operações transacionais futuras

1. **Publicar primeira vez:** travar dashboard, conferir estado nunca publicado, revisão de layout e elegibilidade no servidor, criar versão completa, atualizar ponteiro/estado, auditar. Permite zero gestores.
2. **Aplicar edição válida:** após autosave CAS do editor publicado, validar documento completo; se inválido, preservar versão ativa. Se válido e diferente, criar nova versão e trocar ponteiro atomicamente. Se despublicado, **não reativar** por autosave.
3. **Salvar permissões:** travar dashboard, verificar primeira publicação e revisão ACL; comparar conjuntos, aplicar somente diferenças e auditar por pessoa; conflito retorna 409 e não sobrescreve.
4. **Restaurar:** validar elegibilidade da versão escolhida e compatibilidade do renderer atual; criar **nova** versão com referência à origem e ativar quando publicado. Nunca editar snapshot histórico.
5. **Despublicar:** CAS + confirmação na UI, mudar estado e negar novas leituras imediatamente; preservar ACL, versões e rascunho.
6. **Reativar:** ação expressa de administrador, revalidação de documento integral, ativação atômica e auditoria. Concessões existentes não mudam.

Evitar dupla publicação e lacunas de número com lock no dashboard; requisição duplicada não pode gerar duas versões. Definir chave de idempotência ou CAS estrito antes das APIs.

## 4. Gates antes de produzir SQL de migração executável

Executar o preflight **somente leitura** `docs/sql/editor_visual_fase4e2_preflight_READONLY.sql` no **self-hosted correto** e comparar resultado com scripts versionados. Conferir especialmente:
- definição de tabelas/colunas/constraints/triggers, views dependentes e possíveis estados antigos;
- assinaturas e corpo das RPCs de layout, catálogo e ACL; seus owners, SECURITY DEFINER, grants, RLS e `search_path`;
- perfis reais de administrador/gestor; existência e quantidade de dashboards legados, publicados e personalizados;
- ausência de colisão com tabelas/funções candidatas e eventuais versões parciais de PR antiga;
- backup restaurável, ponto seguro no Git, janela de mudança e plano de rollback de aplicação/banco.

**Bloqueio:** sem resultado do preflight real e revisão de compatibilidade, NÃO criar migração executável nem aplicar DDL em produção. A 4E.2 entrega o contrato e a inspeção para construir o SQL final com segurança. Nenhuma alteração em `relatorio_chamadas`, `listar_filas` ou n8n.

## 5. Critérios de aceite da 4E.2

- Documento de estados, tabelas, índices, ACL, retenção, auditoria e CAS revisado.
- Preflight read-only versionado, sem alterar schema, usuários ou grants.
- Conflitos com a ACL contextual legada identificados e estratégia isolada definida.
- Nenhuma funcionalidade de publicação ativada prematuramente.
- Próxima etapa: gerar migração e rollback compatíveis com inventário **real**, testá-los em PostgreSQL efêmero, e só depois seguir à 4E.3.
