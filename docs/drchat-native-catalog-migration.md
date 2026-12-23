# Catálogo nativo DrChat — contrato de migração

Estado: proposta, não executar em produção.

## Identidades
- drchat-visao-geral: overview
- drchat-plataformas: platform
- drchat-origens: origin

Categoria inicial: slug drchat. O diagnóstico confirma um monitoramento publicado associado.

## Isolamento
Não alterar funções, registros, consultas, componentes ou permissões do Call Center. Não inserir códigos novos no catálogo legado antes de garantir que seus consumidores não rejeitem os códigos ou encaminhem ao renderizador de chamadas.

Reutilizar a categoria existente e a fonte operacional autorizada. A associação de apresentação não concede acesso aos dados. Não copiar ACLs automaticamente. Preservar o monitoramento publicado original e sua versão ativa.

## Sequência
1. Revisar consumidores do catálogo legado, políticas, grants, triggers e auditoria.
2. Definir contrato exclusivo de leitura e associação DrChat, com validação de sessão e papel admin para mutações, lista fechada de três códigos e verificação da fonte autorizada.
3. Implementar persistência independente por visualização e categoria, com unicidade, integridade referencial e proteção contra acesso direto não autorizado. Avaliar reutilização das tabelas existentes versus relação específica DrChat; não modificar o comportamento legado.
4. Integrar Gerenciar categorias e navegação, mantendo o editor em pausa.
5. Validar em ambiente de teste antes de ativar. Não executar SQL de produção nesta fase.

## Aceite
- Três visualizações inicialmente associadas a drchat.
- Associação e remoção independente em outras categorias.
- Nenhuma concessão automática de ACL; gerente sem acesso à fonte não recebe dados.
- Revogação de acesso à fonte bloqueia as três visualizações.
- Nenhuma alteração nos quatro dashboards legados, inclusive navegação e cálculos.
- Lint, typecheck, build, testes de autorização e regressão aprovados.
- Rollback preserva monitoramento publicado, categorias e dados originais.

## Limitação transitória
A leitura atual depende da versão publicada e dos seletores de blocos. A independência do Editor Visual no backend exige etapa própria; não declarar concluída apenas por ocultar a interface.
