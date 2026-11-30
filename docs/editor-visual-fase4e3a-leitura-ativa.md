# Fase 4E.3A — leitura isolada da versao ativa

Este incremento entrega **somente** o caminho de leitura. Nao habilita o botao Publicar, nao instala tabelas ou RPCs na producao, nao expoe rascunhos e nao cria ACL automaticamente.

## Contrato implementado
- GET `/api/editor/dashboards/[id]/published` exige cookie de sessao, valida JWT via Auth e consulta com o JWT do proprio usuario.
- RPC `public.dashboard_editor_versao_ativa(uuid)` (proposta SQL) e wrapper SECURITY INVOKER; implementacao privilegiada fica no schema privado.
- Autorizacao na funcao interna: `auth.uid()`, papel obtido de `auth.users.raw_app_meta_data`, estado publicado, dashboard personalizado, ponteiro da versao ativa, e grant individual vigente para gestor.
- Administrador pode consultar versao ativa publicada. Gestor sem grant ou dashboard despublicado nao recebe linhas. A funcao nao diferencia motivo da ausencia.
- HTTP com `private, no-store`. A rota valida formato, tamanho logico e a estrutura dos componentes antes de devolver. Nao consulta tabelas diretamente.

## Dependencias e gates
- A 4E.2 foi apenas versionada na main: **nao esta instalada no self-hosted**. Sem a instalacao segura e posflight da 4E.2, a RPC deste incremento nao deve ser executada.
- O renderer publicado da 4E.1 continua sem homologacao. Assim, publicar/reativar, escrita de ACL e restauracao continuam desabilitados.
- Antes de integrar para uso produtivo: testes de anon, manager com/sem grant, admin, usuario sem perfil, despublicacao, permissao revogada e dashboard de outro tipo. Conferir codigo da RPC instalada, ownership e grants.
- Nao utilizar projeto Supabase cloud `patrimind-dev`. Nenhum SQL de producao foi executado.

## Proximo recorte recomendado (4E.3B)
Criar RPC transacional de primeira publicacao com revisao CAS, validacao de completude no servidor com registry homologado **interno**, auditoria, idempotencia e atomicidade. Sem renderizadores homologados, rejeitar todas as tentativas de publicar; nao criar bypass temporario. Em seguida, implementar operacoes de despublicar/reativar e catalogo autorizado.
