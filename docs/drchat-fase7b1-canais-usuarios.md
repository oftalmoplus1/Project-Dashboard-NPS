# DrChat — Fase 7B.1: homologação de canais e usuários

Data: 09/12/2026. Diagnóstico real, somente leitura na API DrChat; sem mudança no Supabase ou em workflows publicados. Workflow auxiliar UeYCWeWZ7UVgLR90, inativo, execução manual. Execuções agregadas 51031, 51033 e 51034 na tabela auxiliar n8n; sem dados individuais persistidos. Base: especificação 7A e diagnóstico 7B.

## Evidência
- GET /chat/v1/channel?ChannelType=ALL: HTTP 200, array com 2 canais distintos, ambos ativos, ambos com plataforma em identity.platform. Não há companyId no objeto de canal; vincular somente por evidência de equipes com companyId. identity.displayName ausente nos dois. Não persistir number, numberFormatted, humanId ou a identity completa.
- GET /core/v2/department: HTTP 200, 11 equipes, 13 vínculos de canais; 2 IDs distintos, ambos com uma única empresa identificada pelos vínculos. Três vínculos têm nome não vazio, todos relativos a um dos canais. Um canal tem nome unívoco, outro não possui nome; sem conflitos observados. Os nomes estão em channels[].name, não no cadastro principal de canais. Atribuir nome só quando não vazio e não ambíguo, não usar número como fallback.
- GET /core/v2/user e GET /core/v1/user: candidatas não confirmadas pela documentação DrChat; HTTP 401 com credencial existente. Isso não prova que existam nem que estejam indisponíveis para toda credencial. Não repetir nem ampliar permissões sem documentação/validação do fornecedor.
- Equipes: agents[] contém departmentId, isAgent, isSupervisor e userId. 36 vínculos, 12 usuários distintos e 12 pares empresa/usuário. Nenhum nome nesses vínculos; não confundir vínculo atual com trajetória histórica.
- Amostra histórica: 77 sessões atualizadas em 27/05/2026 09h–13h BRT (janela inteira observada). 77/77 channelId encontrados no cadastro; 0/77 com nome de canal por vínculo de equipe/empresa. 77 com userId (3 distintos), nenhum encontrado no cadastro atual de equipes e nenhum agentDetails.name preenchido.
- Amostra recente: primeiras 100 de 223 sessões atualizadas em 08/12/2026 08h–10h BRT. 100/100 channelId encontrados; 9/100 com nome de canal por vínculo de equipe/empresa. 5 com userId (2 distintos), todos encontrados em agents[].userId e com agentDetails.name associado ao mesmo userId. Ausência de nome ou vínculo não implica automação. Amostras não provam cobertura do histórico completo.

## Decisão recomendada
MVP: manter equipe, plataforma e origem. Canal pode ser agrupado por identificador estável company_id + channel_id, com rótulo não pessoal definido pelo administrador quando nome confiável indisponível. Não expor números de telefone, IDs de sessão, contatos, conteúdo de mensagens ou credenciais. Avaliar pequena tabela de dimensão drchat.canais somente se necessário para persistência de rótulos e cadastro de referência; não criar antes de definir responsabilidade de manutenção, regra de precedência e escopo de autorização. Uma dimensão de canais precisaria separar nome de origem (opcional) de alias administrativo, conservar canais históricos/inativos e não apagar registros ausentes em uma coleta. Não assumir que canal atual pertence à mesma empresa de qualquer conversa sem validação. Não usar aliases/IDs recebidos do navegador para acesso fora do escopo autorizado.

Atendentes: adiar exposição nominal e tabela drchat.usuarios até confirmar endpoint oficial, permissões, IDs e cobertura histórica. Não obter dados pessoais desnecessários nem interpretar bot_id como classificação humana/automática. Os vínculos atuais não cobrem os usuários históricos da amostra. A ausência de cadastro nominal não impede KPIs agregados de volume e duração.

Próximo: 7C.1 proposta de RPC agregada administrativa para equipe/plataforma/origem e indicadores da 7A, com testes sintéticos e autorização contextual; liberar consulta operacional só após conciliação e confirmação das fórmulas. Não habilitar novos renderizadores automaticamente. Confirmar política de rótulos dos canais e obter do fornecedor rota oficial de listagem de usuários para incremento posterior. Não usar patrimind-dev.

## Referências
- Autenticação DrChat: https://flwchat.readme.io/reference/autentica%C3%A7%C3%A3o
- Listagem de canais da mesma API WTS (documentação de outra marca, confirmada por chamada real): https://envolve.readme.io/reference/get_v1-channel
- Execuções agregadas do workflow auxiliar: 51031, 51033, 51034.
