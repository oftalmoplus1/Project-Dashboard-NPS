# Editor Visual — Fase 4E: publicação controlada, permissões e versões

**Data:** 30/11/2026. **Estado:** especificação consolidada para revisão; nenhuma funcionalidade da 4E foi ativada por este documento.
**Base do inventário de código:** main em `8cdadd2958ced37dd421c25cd37eab41430ef6f4` (PRs #54 e #56 integradas).

## 1. Visão e objetivo

Permitir que administradores publiquem dashboards personalizados completos, controlem acesso individual de gestores, façam alterações sem republicação, mantenham versões restauráveis e despubliquem/reativem sem perder histórico ou permissões.
**Princípio:** a configuração em edição jamais deve substituir uma configuração ativa que ainda seja válida. Mudanças em conteúdo e permissões têm ciclos de confirmação independentes.

## 2. Regras de negócio aprovadas pelo responsável

| ID | Regra |
| --- | --- |
| RN-4E-001 | A primeira publicação e a reativação exigem **todos** os componentes completos, corretamente configurados e homologados. Um componente inválido bloqueia o dashboard inteiro, com erros identificados por componente. |
| RN-4E-002 | Gestores só visualizam dashboards publicados para os quais têm autorização **individual**; acesso ao tópico não concede automaticamente acesso ao dashboard. Admin pode visualizá-los. |
| RN-4E-003 | A primeira publicação pode ocorrer sem gestores autorizados. Nesse caso, permanece acessível apenas a administradores até concessão individual. |
| RN-4E-004 | Depois da primeira publicação, alterações válidas de conteúdo entram em vigor automaticamente após salvamento/validação, sem ação de republicar. |
| RN-4E-005 | Edições incompletas permanecem no documento de edição; gestores veem a última versão integralmente válida. Uma nova versão é aplicada atomicamente quando todo o dashboard está validado. |
| RN-4E-006 | Cada configuração válida aplicada gera uma versão identificável e auditável. Administradores podem restaurar uma versão anterior; restauração cria uma **nova** versão, preservando histórico. |
| RN-4E-007 | Gestores recebem novas configurações válidas automaticamente sem F5 nem mudança involuntária de rota; durante a transição continua visível a configuração anterior. |
| RN-4E-008 | Verificar a versão ativa a cada **30 segundos** em condições normais, atualizando sem recarregar a página. O intervalo não é SLA garantido sob rede/navegador suspenso. |
| RN-4E-009 | Manter no máximo **50 versões válidas restauráveis** por dashboard; a versão ativa não pode ser eliminada pela retenção. Registros de auditoria ficam separados e não são apagados com a rotação. |
| RN-4E-010 | Despublicar bloqueia novas consultas de gestores, retira o dashboard da galeria e preserva configurações, histórico e autorizações individuais. Admin continua podendo editar. |
| RN-4E-011 | Reativação é **manual e exclusiva do administrador**, exige validação completa, e volta a respeitar as permissões individuais que ainda estiverem vigentes. Salvar não reativa. |
| RN-4E-012 | Despublicação exige confirmação explícita com nome do dashboard e aviso de perda de acesso aos gestores. Cancelar não altera estado. |
| RN-4E-013 | Após despublicação, API recusa imediatamente novas consultas. Tela aberta bloqueia o conteúdo na próxima verificação de 30 segundos, quando conectada e ativa. |
| RN-4E-014 | A seção **Permissões**, na administração de cada dashboard, permite conceder/revogar individualmente o acesso de gestores; auditoria por operação. |
| RN-4E-015 | A seção Permissões é habilitada **somente depois da primeira publicação**; rascunhos nunca publicados não permitem gerenciar grants. |
| RN-4E-016 | Uma vez publicado ao menos uma vez, o dashboard mantém a seção Permissões disponível ao admin mesmo despublicado. Grants editados nessa situação não liberam acesso até reativar. |
| RN-4E-017 | As mudanças de permissão são temporárias na tela e somente se efetivam ao clicar **Salvar permissões**. Gravar conjunto completo atomicamente, sem sobrepor mudanças concorrentes silenciosamente; não cria versão de layout. |
| RN-4E-018 | Sair da seção Permissões com alterações pendentes exige aviso com **Continuar editando** ou **Sair sem salvar**. A segunda opção descarta seleções locais, não modifica grants. Navegação interna deve ser interceptada; fechar/recarregar usa o prompt nativo permitido pelo navegador. |

## 3. Fluxos administrativos e experiência de usuário

### 3.1 Primeira publicação

1. Admin edita e salva o rascunho; o sistema verifica persistência e a completude de todos os componentes.
2. Em falha, **Publicar** fica bloqueado com lista de componentes/campos incompletos. O rascunho continua editável e não se torna visível aos gestores.
3. Com conteúdo integralmente validado, admin solicita **Publicar**. O servidor revalida autorização, revisão e conteúdo; confirma a versão ativa em transação e registra auditoria.
4. Pode publicar sem grants. Apenas o admin visualiza até autorizar gestores na seção que é habilitada após a primeira publicação.

### 3.2 Edição de dashboard já publicado

1. A versão ativa é separada do documento editável. Alterações incompletas só ficam no editor.
2. Cada confirmação de autosave dispara avaliação **no servidor** da integridade de todo o documento. Se válido/homologado, criar e ativar nova versão atomicamente, sem republicar; se inválido, não tocar na versão ativa.
3. Não permitir que salvamento parcial, requisição duplicada ou concorrência gere versão inconsistente ou publique conteúdo incompleto. Estados de interface: salvando, salvo no editor mas não aplicável, versão aplicada, erro e conflito.
4. Os monitores consultam a versão ativa a cada 30s; mudam juntos para a nova configuração. Filtros e opções **fixos no componente publicado** não devem ser substituídos por escolhas locais do monitor.

### 3.3 Histórico e restauração

- Interface administrativa lista número de versão, data/hora, autor e origem (publicação inicial, atualização automática, restauração).
- Ao selecionar uma versão, mostrar resumo e confirmação; revalidar disponibilidade e completude antes de restaurar.
- A restauração cria nova versão ativa imutável. Nunca reescrever as versões históricas. Auditoria mantém referência da origem e do destino.
- Conter retenção de 50 versões restauráveis e proteger explicitamente a versão ativa contra exclusão. Auditoria não acompanha o expurgo.

### 3.4 Permissões e aviso de alterações pendentes

- A seção identifica o dashboard e seu estado (publicado/despublicado), lista gestores e seu acesso atual, busca/seleção e contador de alterações locais.
- O admin altera checkboxes sem efeito no servidor; **Salvar permissões** confirma uma única transação com revisão de ACL esperada e auditoria por gestor alterado.
- Se outra sessão mudou as permissões, informar **conflito** e solicitar recarga/reconciliação; não reaplicar a seleção antiga automaticamente.
- Ao sair com mudanças locais: modal com **Continuar editando** e **Sair sem salvar**; a última opção não envia nenhuma gravação. Ao pressionar F5/fechar aba, usar `beforeunload` somente com alterações pendentes, sabendo que o navegador escolhe o texto do aviso.
- Em erro de rede, manter a seleção e destacar **não salvo**. Só exibir sucesso após confirmação do servidor.
- Administrador consegue modificar grants de dashboard já publicado anteriormente enquanto despublicado, mas o gestor não consulta dados nesse estado.

### 3.5 Despublicação e reativação

- **Despublicar** mostra diálogo explícito com consequências. Servidor revalida admin, estado e revisão, altera visibilidade e audita em uma transação; revoga imediatamente novas leituras.
- Monitor já aberto detecta despublicação no ciclo de 30s quando online. Se ficar offline, não prometer um limite rígido; apresentar status de comunicação e avaliar política de ocultação de conteúdo obsoleto no desenho de segurança.
- **Reativar** é botão exclusivamente manual, após validação completa no servidor. Mantém grants existentes. Salvamento comum nunca muda o estado de despublicado para publicado.

## 4. Inventário factual da base antes de implementar

- `components/dashboard-visual-editor.tsx`: editor atual só salva documento de rascunho; **Publicar** permanece desabilitado. Já existe aviso para sair com autosave pendente, que NÃO equivale à confirmação de permissões.
- `app/api/editor/dashboards/[id]/layout/route.ts`: GET/PUT e RPCs atendem o documento editável, atualmente restrito a rascunho. Deve ser revisado antes de permitir atualização de dashboard já publicado.
- `docs/editor-visual-fase3b-autosave-e-modelo.md`: documenta documento de edição separado da futura versão publicada. Manter essa separação.
- `docs/editor-visual-fase4d-config-filas.md`: seleção, ordenação e limites de filas são persistidos; `listar_filas` representa última coleta (snapshot), **não histórico por datas**.
- PR #38 é um **rascunho legado**, não integrado à main: galeria com ACL e snapshot versionado de leitura. Pode ser referência para código/testes, mas não deve ser integrada sem atualizar contrato para as RN-4E-004 a 018 e verificar diferenças com main.
- As ferramentas conectadas não têm acesso comprovado ao **Supabase self-hosted de produção** nem ao Coolify; não aplicar mudanças usando projeto Supabase diferente.

## 5. Requisitos de validação e segurança

- Permissão efetiva requer sessão válida, role admin/gestor correto, dashboard publicado **e** grant individual vigente; nunca confiar na URL, no ocultamento de botões ou em `user_metadata`.
- CRUD de ACL, ativação, restauração e despublicação exigem verificação de autorização **também no banco**, revisão de concorrência e transação com auditoria.
- APIs de monitoramento jamais retornam rascunho. Respostas autenticadas devem impedir cache compartilhado; revogação e despublicação devem invalidar novas leituras no servidor.
- Não conceder acesso direto a tabelas privadas via Data API; aplicar RLS/GRANTs e conferir owners/SECURITY DEFINER/INVOKER antes de qualquer migração.
- Não extrapolar `listar_filas` para períodos arbitrários, Hoje/Ontem ou evolução sem histórico confiável. Componente que exija histórico ainda não homologado **bloqueia publicação**, mesmo que a prévia de snapshot esteja visível.
- Tipos candidatos à homologação inicial: texto, KPI, tabela e barras usando fontes operacionais já verificadas. Não presumir que o renderer publicado esteja implementado só porque existe prévia no editor.
- Nunca inventar valores, gráficos vazios classificados como sucesso, acesso a filas não autorizadas ou porcentagem com denominador zero; usar não aplicável quando exigido.

## 6. Critérios de aceite automatizáveis

1. Um único componente incompleto impede publicar/reativar; o dashboard previamente publicado permanece intacto.
2. Publicar sem grants deixa a galeria dos gestores vazia; URL direta e API negam leitura.
3. Conceder grant a A não concede a B nem a outros dashboards; revogar corta novas consultas de A imediatamente.
4. Checkboxes de permissões não alteram a ACL antes do botão Salvar; cancelamento/saída não alteram a ACL.
5. Alterações concorrentes de ACL provocam conflito recuperável, sem perda silenciosa.
6. Alteração válida em dashboard ativo cria versão inteira; monitor troca automaticamente em consulta subsequente e não enxerga edição inválida.
7. A restauração de v1 a partir de v2 cria v3; v1 e v2 persistem até a política de retenção.
8. Ao criar 51 versões, ficam até 50 restauráveis com a ativa incluída; eventos de auditoria de todas as operações continuam.
9. Despublicar exige confirmação; novas consultas recebem bloqueio e telas abertas detectam o estado no próximo polling quando conectadas.
10. Reativar exige ação de admin e conteúdo válido; grants existentes voltam a funcionar após reativação.
11. Playwright cobre confirmação de saída com alterações pendentes, conflito, erros, F5, mobile e acessibilidade.
12. Regressão obrigatória: Call Center (inclusive tooltip da linha de média), Editor Visual, autosave de filas e persistência do tema.

## 7. Plano incremental de desenvolvimento recomendado

| Incremento | Entrega | Portão de aceite |
| --- | --- | --- |
| 4E.0 — Esta PR | Especificação viva, estados de interface, critérios e riscos | Revisão das regras pelo responsável; nenhum deploy ou SQL |
| 4E.1 | Contratos TypeScript e validador puro de elegibilidade de publicação; testes de casos inválidos/legados | Testes unitários, lint, typecheck, build; nenhum botão ativo prematuramente |
| 4E.2 | Análise do schema self-hosted correto, proposta SQL versionada e preflight/rollback; desenho de ACL e versão ativa | Revisão de grants/RLS/concorrência, SQL em PostgreSQL efêmero; aprovação específica antes de produção |
| 4E.3 | APIs seguras de publicação, leitura/versionamento/despublicação/reativação e galeria autorizada | Smoke HTTP, negação de gestores não autorizados, integridade e auditoria |
| 4E.4 | Interface Permissões (somente após primeira publicação), Salvar manual e aviso de saída com alterações pendentes | Playwright de seleção não salva, cancelamento, conflito, revogação e dashboard despublicado |
| 4E.5 | Edição publicada com versão ativa separada, restauração e retenção de 50 | Testes de concorrência/retention + transição atômica; nenhuma publicação parcial |
| 4E.6 | Polling 30s, estados de reconexão, UX final, CI completa e deploy controlado | CI verde na revisão exata, preflight/posflight da produção, testes reais admin/gestor e regressão |

## 8. Pendências de produto que bloqueiam a publicação real

1. **Fonte histórica por intervalo de datas:** o MVP anterior exige datas arbitrárias, mas `listar_filas` hoje é a última coleta. Decidir se o primeiro release da 4E aceita **somente componentes baseados no snapshot atual**, mantendo componentes por período bloqueados até uma fonte histórica homologada, ou se a primeira publicação aguarda essa fonte.
2. **Elegibilidade operacional:** homologar renderer final e fonte do KPI/tabela/barras, não apenas controles de configuração na prévia. Conferir cálculos, zero, N/A e filas autorizadas.
3. **Modelo real de permissões e migração:** checar estrutura e privilégios no self-hosted antes de propor DDL; nenhuma migração está autorizada por este documento.
4. **Falha de rede prolongada:** detalhar UX de conteúdo obsoleto e política de ocultação em cenário offline para dados potencialmente sensíveis.

## 9. Restrições de execução

- Não alterar esquema de produção, Coolify nem N8N nesta etapa de documentação.
- Cada incremento terá PR pequena, CI própria, revisão de permissões, testes de segurança e verificação de regressão; não mesclar PR #38 integralmente sem rebase/avaliação.
- Não ativar **Publicar**, **Permissões** nem **Reativar** por trás de UI funcional sem API, auditoria e autorização reais.
- Não confundir o comportamento de autosave do editor com o salvamento explicitamente manual das permissões.
