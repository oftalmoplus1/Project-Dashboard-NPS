# Editor Visual — Fase 4E.3B: primeira publicação transacional

**Estado:** proposta de migração e endpoint versionados, aguardando validação. **Não aplicados** ao Supabase self-hosted. Não liberar botão Publicar. Requer 4E.2 e 4E.3A instaladas e auditadas no ambiente certo.

## Necessidade de negócio
Administradores podem publicar pela primeira vez somente um dashboard personalizado completo, tornando uma versão imutável ativa. Podem existir zero gestores autorizados. Qualquer componente sem monitor homologado bloqueia **toda** a publicação. A leitura do monitor permanece independente dos rascunhos.

## Arquitetura incremental (4E.3B)
- `POST /api/editor/dashboards/[id]/publish`: cookie Supabase verificado, `administrador`, checagem de origem, body somente com `revision` (inteiro positivo) e `publicationRevision: 0`; sem `blocos` e sem parâmetros `renderer` enviados pelo cliente.
- Preflight de layout no servidor reutiliza `dashboard_editor_layout_ler`, `parseEditorLayoutSnapshot` e `assessEditorPublication` com registry interno de renderizadores homologados. Hoje `HOMOLOGATED_PUBLICATION_RENDERERS=[]`, logo a rota sempre rejeita a operação. Preflight não é fonte da verdade de concorrência.
- RPC pública `SECURITY INVOKER` passa para função interna com `SECURITY DEFINER`, `search_path=''`, perfil do operador conferido em `auth.users.raw_app_meta_data`. Sem acesso direto a tabelas.
- A função de banco trava a linha `dashboards FOR UPDATE`, exige `rascunho` nunca publicado e `revisao_publicacao=0`, exige revisão exata do documento persistido, avalia **todos** os componentes contra uma allowlist privada (vazia por padrão) e só então, em uma única transação, insere snapshot 1, atualiza status/versão ativa/revisão e audita.
- Concorrência: lock e CAS serializam chamadas; uma segunda chamada não gera segunda versão. Falhas de autenticação, revisão, estado ou homologação deixam estado intacto. Erros HTTP de confirmação não devem ser tratados pelo cliente como sucesso.
- O cadastro individual de permissões da 4E.2 não recebe inserções nesta etapa.

## Trava de segurança
`dashboard_catalog.renderizadores_publicacao_homologados` nasce **sem qualquer registro**, sem grants de leitura ou escrita para `anon`/`authenticated`; a RPC recusa todos os componentes enquanto não houver homologação administrativa. **Não** executar INSERT manual de homologação em produção como forma de liberar o botão.

Para homologar no futuro, será indispensável garantir correspondência do renderer real e da fonte/datas, validar no servidor também a estrutura V2 completa de cada componente (e não apenas título/tipo), e testar a leitura publicada ponta a ponta. O registry do Next.js e o do banco têm de ser aprovados conjuntamente. O teste sintético do banco insere `text/static` **somente no banco efêmero de CI**; não é uma homologação de produto.

## Verificações de aceitação
- Manager e anônimo impedidos de publicar.
- Layout vazio/incompleto e revisão incorreta rejeitados.
- Homologação vazia → zero novos snapshots, status e auditorias de publicação.
- Fixture sintético habilitado na CI: snapshot 1, incremento de revisão, auditoria única, sem grants para gestores e sem alteração nos 5 legados.
- Segunda publicação rejeitada sem mudança nos dados.
- Teste de rollback conservador 4E.2 volta a passar após teardown do fixture.
- Gates de produção: confirmar ambiente self-hosted, backup restaurável, revisar todas as RPCs dependentes, preflight + migração 4E.2 + posflight, 4E.3A, revisão de esquema instalado e testes com sessões reais. Não executar DDL no projeto cloud `patrimind-dev`.

## Limites intencionais
Não fornece renderer, não abre Publicar, não salva permissões, não despublica/reativa, não sincroniza autosaves de dashboards já publicados e não restaura versões. Essas atividades pertencem aos próximos recortes da Fase 4E.

**Critério de merge:** CI completa verde (SQL PostgreSQL, testes unitários, smoke HTTP/UI, lint, typecheck e build); ainda que integrada, nenhuma migração deve ser aplicada automaticamente.
