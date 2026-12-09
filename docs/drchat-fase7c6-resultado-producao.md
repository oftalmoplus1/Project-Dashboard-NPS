# DrChat — Fase 7C.6: homologação SQL em produção

Data: 09/12/2026. Evidências recebidas: Supabase Snippet Untitled query 919 (5).csv (15 linhas de posflight) e (6).csv (20 linhas de homologação funcional). Ambos lidos diretamente. Não versionar CSVs brutos; registrar somente metadados e agregados.

## Menor privilégio confirmado
- drchat_dashboard_reader existe; NOLOGIN, NOINHERIT, NOSUPERUSER, NOBYPASSRLS, NOCREATEDB, NOCREATEROLE, NOREPLICATION, zero membros e associações.
- Proprietário da função privada definer: drchat_dashboard_reader. Wrapper público invoker: supabase_admin. Ambos search_path vazio; hashes 0d97edf90c83e10adb45ad30df93aa5a (privada) e 6b4a530545905a5acf0deb9a349b1022 (pública), idênticos ao preflight. EXECUTE authenticated sim, PUBLIC/anon/service_role não.
- RLS habilitada nas quatro tabelas. Leitor tem SELECT apenas nas 18 colunas previstas (11 conversas, 3 equipes, 2 sync_state, 2 auth.users), nenhum SELECT de tabela inteira ou privilégio de escrita. Clientes anon/authenticated sem SELECT de tabela. service_role mantém SELECT nas três tabelas DrChat.
- Cinco policies SELECT específicas do leitor: três permissivas DrChat e duas Auth (permissiva e restritiva, id=auth.uid()). Nenhum CREATE do leitor em auth, dashboard_private, drchat, public.

## Resultado funcional
Snapshot REPEATABLE READ READ ONLY, 26–31/05/2026, America/Sao_Paulo, coorte created_at de registros sincronizados. Referência independente conciliada com a RPC: 1349 iniciadas/concluídas, 0 pendentes/em andamento/outras, taxa 100%. TME n=392, soma=18405709 s, média=46953.33928571428 s; TMA n=1349, soma=228214359 s, média=169172.9866567828 s; primeira resposta n=397, soma=18755815.248945 s, média=47243.86712580604 s. Equipe 4 grupos, plataforma 1, origem 2; todas conciliadas. Latências observadas em uma chamada por dimensão: total 9.41 ms, equipe 8.18 ms, plataforma 18.75 ms, origem 5.66 ms. Média aritmética das quatro medições=10.5 ms, não é benchmark representativo nem latência HTTP.

PASS: admin SQL simulado, anon, período/dimensão inválidos, usuário inexistente, sem sessão. Não administrador: NAO_TESTADO_SEM_USUARIO, não criar usuário em produção só para este teste. JWT HTTP real: PENDENTE. CI anterior testou perfis sintéticos. SQL comprova cálculo sobre os dados observados, não equivalência semântica com o relatório DrChat. TMA elevado e amostras incompletas de espera/resposta exigem investigação de duração e reconciliação após histórico completo; não limitar ou excluir durações arbitrariamente.

## Histórico
Último lote n8n consultado 51183: checkpoint 09/06/2026 12:07 UTC (09:07 BRT), 16 lotes agregados, 174 janelas, 2311 registros lidos, 2298 escritas/atualizações, zero lotes bloqueados, cobertura temporal 7,2994% do intervalo planejado. Escritas não são contagem única. A cobertura do recorte por criação não é garantida pelo checkpoint de atualização.

## Decisão recomendada
7C.5 concluída; 7C.6 SQL aprovada, homologação HTTP pendente. Próximo incremento 7D.1: preparar rota administrativa de prévia, isolada e não publicável, reutilizar autenticação server-side e papel atual; JWT real do usuário, sem service_role; validar parâmetros e resposta agregada estritamente; no-store; não mudar layout publicado nem registry de renderers. Prévia somente após revisão, testes sintéticos e confirmação de HTTP real com sessão administrativa, sem solicitar token. Se não houver outro perfil real, registrar limitação; não inventar sucesso. Proibir publicação e consultas operacionais até conclusão do histórico, transição incremental e conciliação do relatório original. Revisar defeito da primeira janela incremental antes da ativação. Nenhum SQL executado pelo agente nesta etapa; sem alterações em produção, workflows ativos ou main.
