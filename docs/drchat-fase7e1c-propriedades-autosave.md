# DrChat — Fase 7E.1C: propriedades e autosave V3

Base segura 4d63bb1a8ef6e300cd3a99388e9792bdbbdd3c93. CI 48336878853 (7E.1B) concluído success nos dois jobs. Preflight V2 produtivo aprovado; SQL V3 ainda não instalado.

## Implementação
- DRCHAT_DRAFT_V3_ENABLED=false por padrão no compose e .env.example. Valor lido no servidor, entregue à página admin e verificado na API de layout. Quando false, GET/PUT usam o contrato legado e rejeitam V3; quando true, GET/PUT e autosave usam parser de rascunho V3, preservando V1/V2 e revisão CAS. Gate da prévia de dados continua separado e false. Nenhum SQL, deploy ou merge nesta fase.
- Painel integrado ao editor existente para KPI/tabela/barras. Fonte DrChat, uma de nove métricas, datas civis encerradas, todas ou IDs explícitos de equipes, dimensão, ordenação, limite e orientação de barras existente. Seleção inicial usa 26/05/2026 a 26/05/2026, todas, iniciadas (dimensão total ou equipe). Administrador ajusta período. Campos de filtros são temporários até Aplicar configuração DrChat; somente configuração validada entra no autosave. Alterar fonte remove config incompatível. Prévia é placeholder sem consulta DrChat.
- Limitação deliberada: não existe catálogo autorizado de equipes DrChat independente da coorte. Entrada por IDs conhecidos, um por linha, apenas para desenvolvimento controlado; não inventar nomes/IDs nem inferir lista por grupos observados. Antes de liberar uso operacional, implementar listagem nominal agregada/escopada e seleção por nomes; RPC valida equipes no momento da consulta.
- Mantidos autenticação admin, origem, limite 128 KiB, confirmação do JSONB normalizado, erro/conflito trava autosave, ausência de publicação. Parser legado da publicação continua rejeitando V3. O gate da aplicação não é autorização do banco; RPC SQL aplica contrato e RBAC independentemente. Desativar flag após salvar V3 torna o layout ilegível para o editor legado, não apaga dados: não usar como rollback cego.
- Atenção: mudanças de filtros não aplicadas podem ser descartadas ao mudar componente; o texto da interface informa Aplicar. Reavaliar aviso de alterações locais antes de liberação geral.

## Validação
Smoke visual existente executado com gate false e true. Testes planejados: ausência da opção e rejeição de V3 válido com gate false; com gate true seleção DrChat, período inválido sem gravação, alterações válidas, reload, remoção de queueConfig, publicação bloqueada, conflitos e regressões V1/V2. Testes em simulador, não Supabase real. Conferir CI final antes de instalar.

## Próximo incremento
7E.2: preparar renderizadores KPI/tabela/barras com fixtures, formatação de duração >24h, null, top N, ordenação, total independente do recorte exibido. Preparar lista autorizada de equipes separadamente. Não ativar persistência em produção antes de CI verde, backup do rascunho, verificação atual de hashes, implantação coordenada de banco e cliente, controle de escrita durante transição e posflight. 7D.3 HTTP real permanece adiada, não aprovada; histórico, incremental e conciliação semântica continuam bloqueios da publicação.
