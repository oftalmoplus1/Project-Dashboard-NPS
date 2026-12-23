-- Somente leitura. Executar no banco do aplicativo, nao no banco de telefonia.
BEGIN TRANSACTION READ ONLY;
SELECT '01_COLUNAS' AS secao, table_name AS item,
 jsonb_agg(jsonb_build_object('coluna',column_name,'tipo',data_type,'nullable',is_nullable) ORDER BY ordinal_position) AS detalhe
FROM information_schema.columns
WHERE table_schema='dashboard_catalog'
AND table_name IN ('dashboards','topicos','topico_dashboards','versoes_publicadas','permissoes_dashboard_personalizado')
GROUP BY table_name
UNION ALL
SELECT '02_CONSTRAINTS',c.conrelid::regclass::text,
 jsonb_agg(jsonb_build_object('nome',c.conname,'definicao',pg_get_constraintdef(c.oid)))
FROM pg_constraint c JOIN pg_class r ON r.oid=c.conrelid JOIN pg_namespace n ON n.oid=r.relnamespace
WHERE n.nspname='dashboard_catalog' AND r.relname IN ('dashboards','topicos','topico_dashboards','versoes_publicadas','permissoes_dashboard_personalizado')
GROUP BY c.conrelid
UNION ALL
SELECT '03_FUNCOES',p.oid::regprocedure::text,jsonb_build_object('definer',p.prosecdef,'config',p.proconfig,'definicao',pg_get_functiondef(p.oid))
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='dashboard_catalog' AND p.prokind='f' AND (p.proname LIKE '%associ%' OR p.proname LIKE '%vincul%' OR p.proname LIKE '%topico%' OR p.proname='drchat_listar_monitoramentos')
UNION ALL
SELECT '04_DRCHAT',t.slug,jsonb_build_object('categoria',t.nome,'monitoramentos',count(DISTINCT d.id))
FROM dashboard_catalog.topicos t
LEFT JOIN dashboard_catalog.topico_dashboards td ON td.topico_id=t.id
LEFT JOIN dashboard_catalog.dashboards d ON d.id=td.dashboard_id AND d.codigo IS NULL AND d.estado='publicado'
LEFT JOIN dashboard_catalog.versoes_publicadas v ON v.dashboard_id=d.id AND v.id=d.versao_ativa_id
WHERE lower(t.nome)='drchat' OR (v.id IS NOT NULL AND jsonb_array_length(v.blocos)>0 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.blocos) b WHERE b->>'source' IS DISTINCT FROM 'drchat_conversas'))
GROUP BY t.slug,t.nome
ORDER BY 1,2;
COMMIT;
