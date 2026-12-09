# DrChat — Fase 7D.3: homologação HTTP real em ambiente controlado

Status: roteiro preparado; implantação e teste real pendentes. Não há acesso conectado ao Coolify neste atendimento. Não promover main, não modificar o recurso de produção nem criar usuários de teste. A API foi testada com autenticação simulada na fase 7D.1 (run 48333518536). Candidato revisado 7D.2: 6ebdee376158fb65b6859636e5dc7c4b8cfda7cb, branch feature/drchat-fase7d1. CI anterior 48334251793 falhou no teste browser: mock não contemplava a RPC legítima dashboard_catalogo_listar_topicos do AppShell. Corrigido exclusivamente no teste, com POST, token e corpo esperados, mantendo assert de consultas inesperadas zero. Novo CI https://github.com/oftalmoplus1/Project-Dashboard-NPS/actions/runs/48334879628. Confirmar ambos jobs concluídos success antes do deploy. Se o commit mudar, revisar diff e CI do novo SHA.

## Implantação temporária
- No Coolify, criar recurso separado a partir do mesmo repositório privado e branch feature/drchat-fase7d1, usando a integração GitHub existente. Não alterar o recurso de produção. Fixar o commit aprovado quando a configuração suportar; desabilitar deploy automático para a homologação. Conferir SHA efetivo do deploy.
- Usar build pack Docker Compose e arquivo compose.dashboard.yml, conforme recurso atual. O Dockerfile faz build standalone e expõe 3000; confirmar logs e domínio HTTPS separado, escolhido pelo administrador. Não publicar portas do banco.
- Usar mesma rede interna do Supabase somente se estiver no mesmo servidor autorizado. O compose já referencia supabase-kong:8000 e as redes externas existentes. Não criar rede, expor banco ou mudar Kong para solucionar erro. Confirmar que o domínio novo não redireciona ao domínio de produção.
- Configurar APP_ORIGIN com a origem HTTPS exata do novo domínio (sem caminho), SUPABASE_PUBLISHABLE_KEY com a chave publicável/anon existente pelo painel de variáveis, DRCHAT_ADMIN_PREVIEW_ENABLED=false. Nunca service_role, senha de banco ou segredo no repositório. Não enviar credenciais ao assistente.
- Restringir acesso ao ambiente a administradores autorizados, preferencialmente por acesso privado/VPN ou controle de acesso no proxy. O app completo compartilha o banco real, incluindo rotas administrativas capazes de alterar catálogos e layouts; não é uma cópia isolada dos dados. Durante a homologação usar apenas login e consultas GET especificadas abaixo. Se não houver como restringir o ambiente, não habilitar prévia.
- Depois do deploy com gate false, abrir o domínio de homologação e entrar pela tela de login normal. O cookie HttpOnly fica no domínio da sessão. Não copiar cookie/token nem usar service_role para simular usuário.

## Matriz de evidências (somente GET)
Caminho base /api/drchat/indicadores/diagnostico?start=2026-05-26&end=2026-05-31&dimension=total
1. Sem sessão (janela anônima separada): 401.
2. Admin autenticado, gate false: 503 com mensagem Prévia DrChat desabilitada.
3. Alterar somente a variável DRCHAT_ADMIN_PREVIEW_ENABLED=true no recurso de homologação e aplicar conforme o Coolify; verificar SHA e logs. Não alterar variável no recurso principal.
4. Admin autenticado, gate true: GET total HTTP 200; flags publicacao_permitida, cobertura_homologada, duracoes_homologadas false. Conferir Cache-Control private, no-store e Vary Cookie via aba Network. Resposta sem dados individuais.
5. Repetir GET trocando dimension para equipe, plataforma, origem. Todas as dimensões devem retornar 200 e conciliar com totais, ressalvadas alterações da sincronização entre consultas. Registrar somente status, contagem de grupos, total de iniciadas e flags. A última referência SQL foi 1349 iniciadas/concluídas, não um valor fixo esperado porque a carga continua.
6. GET com dimension=invalida e GET com start=2026-05-31&end=2026-05-26&dimension=total: 400. GET com parâmetro sql: 400. Não enviar comandos SQL reais.
7. Sem sessão novamente: 401. Se gestor real já existir, testar 403 com a própria sessão dele e autorização para o teste; caso contrário, registrar não testado. Não criar usuário, compartilhar tokens ou modificar papéis para homologar.
8. GET /api/catalogo/fontes-editor com admin: 200, três fontes, DrChat consultasHabilitadas=false. Não salvar componentes nem realizar publicações.
9. Enviar somente status e resumo agregado dos casos, sem cookies, headers de autorização, chaves, e-mails ou IDs individuais. Se houver erro 502/503 com gate true, registrar mensagem sanitizada e status; desligar gate e investigar, sem ampliar grants.
10. Ao terminar, desabilitar gate e parar/remover somente o recurso temporário conforme política do administrador. A main e os workflows permanecem intocados.

## Limites
Essa validação comprova chamada real pelo aplicativo e autorização do JWT atual, não cobertura histórica nem equivalência das durações com o relatório original. A flag restringe a rota Next, não revoga EXECUTE da RPC instalada. Não publicar dashboards. 7E depende de validação HTTP e contrato de layout. Corrigir primeira janela incremental antes de ativação; conciliar histórico completo antes da publicação operacional.
