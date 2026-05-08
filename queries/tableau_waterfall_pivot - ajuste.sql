-- =====================================
-- QUERY: WATERFALL AGREGADO PARA TABLEAU (Faturado + Pago)
-- =====================================
-- Objetivo: Produz dados agregados por mÃªs com mÃ©tricas prÃ©-calculadas
-- para montar a tabela waterfall no Tableau.
--
-- SaÃ­da wide: 1 linha por mÃªs, 48 colunas:
--   - 24 colunas FATURADO (ci_*, novo_*, up_*, down_*, churn_*, cf_*)
--   - 24 colunas PAGO (pg_ci_*, pg_novo_*, pg_up_*, pg_down_*, pg_churn_*, pg_cf_*)
--
-- No Tableau:
--   1. Custom SQL â†’ cole esta query
--   2. Columns: mes_base â†’ Exact Date, Discrete
--   3. Rows: Measure Names (filtrar as 24 mÃ©tricas do tipo desejado)
--   4. Text: Measure Values
--   5. Sort: Manual order das mÃ©tricas (CI, Novo, Up, Down, Churn, CF)
--
-- IMPORTANTE: Use mes_base como Exact Date (nÃ£o MÃŠS) para nÃ£o somar anos!
-- =====================================

-- SEMÃ‚NTICA DE PAGAMENTOS:
--   * pg_total_oficial: soma de pagamentos recebidos no mÃªs (m4.pg_antecipado + m4.pg_mes + m4.pg_transcorrido + periodicos).
--     Representa caixa recebido no mÃªs (recebimentos oficiais).
--   * pg_cf_valor: pagamentos atribuÃ­dos ao pipeline/waterfall (soma dos componentes marcados como pagos na lÃ³gica de faturamento).
--     Representa pagamentos aplicados aos itens faturados deste mÃªs.
--   * pg_diff: diferenÃ§a entre caixa recebido e pagamentos aplicados a este mÃªs: pg_total_oficial - pg_cf_valor.
-- Recomendo expor ambos no relatÃ³rio (caixa vs alocaÃ§Ã£o), e usar `pg_diff` para identificar recebimentos relacionados a outros meses.


WITH dados AS (
    SELECT DISTINCT *,
        CASE
            WHEN canal_conta = 'Field' AND (estado IS NULL OR estado = '') THEN ''
            WHEN canal_conta = 'Field' AND estado IN ('RS', 'SC', 'PR') THEN 'Sul'
            WHEN canal_conta = 'Field' AND estado IN ('MG', 'ES') THEN 'MG/ES'
            WHEN canal_conta = 'Field' AND estado = 'RJ' THEN 'RJ'
            WHEN canal_conta = 'Field' AND estado IN ('MS', 'MT', 'GO', 'DF', 'TO', 'PA', 'AP', 'RO', 'AC', 'AM') THEN 'NO/CO'
            WHEN canal_conta = 'Field' AND estado IN ('BA', 'PI', 'MA', 'CE', 'RN', 'PB', 'PE', 'AL', 'SE') THEN 'NE'
            WHEN canal_conta = 'Field' AND estado = 'SP' AND municipio = 'SÃ£o Paulo' THEN 'Sp Capital'
            WHEN canal_conta = 'Field' AND estado = 'SP' AND municipio <> 'SÃ£o Paulo' THEN 'SP Interior & Litoral'
            WHEN canal_conta = 'Field' AND estado IN ('RJ', 'MG', 'ES') THEN 'RJ+MG+ES'
            WHEN canal_conta = 'Inside' AND estado IN ('RJ', 'MG', 'ES') THEN 'RJ+MG+ES'
            WHEN canal_conta = 'Inside' AND estado IN (
                'GO', 'BA', 'PB', 'PE', 'CE', 'DF', 'MS', 'MT', 'AL', 'MA',
                'PI', 'RN', 'SE', 'AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO'
            ) THEN 'N+NE+CO'
            WHEN canal_conta = 'Inside' AND estado IN ('SC', 'PR', 'RS') THEN 'Sul+SP Interior'
            WHEN canal_conta = 'Inside' AND estado = 'SP' THEN
                CASE
                    WHEN municipio IN (
                        'SÃ£o Paulo', 'SAO PAULO', 'Guarulhos', 'ArujÃ¡', 'Caieiras',
                        'Mogi das Cruzes', 'Osasco', 'Santana de ParnaÃ­ba', 'Santo AndrÃ©',
                        'Suzano', 'Cajamar', 'Diadema', 'Jandira', 'MairiporÃ£', 'Barueri',
                        'SÃ£o Caetano do Sul', 'Embu das Artes', 'SÃ£o Bernardo Do Campo',
                        'SAO BERNARDO DO CAMPO', 'TaboÃ£o da Serra', 'MauÃ¡', 'Cotia',
                        'Guararema', 'Franco da Rocha', 'CarapicuÃ­ba', 'Ferraz de Vasconcelos',
                        'Juquitiba', 'PoÃ¡', 'Itaquaquecetuba', 'Itapecerica da Serra',
                        'Santa Isabel', 'RibeirÃ£o Pires', 'Vargem Grande Paulista',
                        'Biritiba-Mirim', 'Itapevi', 'Embu-GuaÃ§u'
                    ) THEN 'SP Capital'
                    ELSE 'Sul+SP Interior'
                END
            ELSE 'Outros'
        END AS regionalizacao,
        CASE WHEN classificacao <> 'Novo' AND LAG(canal_conta, 1, 'inicio') OVER (PARTITION BY advertiser_id ORDER BY mes_base) <> canal_conta THEN 'Migrado' ELSE NULL END AS status_migrado,
        CASE WHEN classificacao <> 'Novo' AND LAG(canal_conta, 1, 'inicio') OVER (PARTITION BY advertiser_id ORDER BY mes_base) <> canal_conta THEN LAG(canal_conta, 1, 'inicio') OVER (PARTITION BY advertiser_id ORDER BY mes_base) ELSE NULL END AS aux_canal_out,
        CASE WHEN classificacao <> 'Novo' AND LAG(canal_conta, 1, 'inicio') OVER (PARTITION BY advertiser_id ORDER BY mes_base) <> canal_conta THEN LAG(cordenador, 1, 'inicio') OVER (PARTITION BY advertiser_id ORDER BY mes_base) ELSE NULL END AS aux_coord_out
    FROM planejamento.re_gold_receita_unificado_air
),
dados2 AS (
    SELECT *,
        CASE
            WHEN canal = 'Field' AND (estado_conta IS NULL OR estado_conta = '') THEN ''
            WHEN canal = 'Field' AND estado_conta IN ('RS', 'SC', 'PR') THEN 'Sul'
            WHEN canal = 'Field' AND estado_conta IN ('MG', 'ES') THEN 'MG/ES'
            WHEN canal = 'Field' AND estado_conta = 'RJ' THEN 'RJ'
            WHEN canal = 'Field' AND estado_conta IN ('MS', 'MT', 'GO', 'DF', 'TO', 'PA', 'AP', 'RO', 'AC', 'AM') THEN 'NO/CO'
            WHEN canal = 'Field' AND estado_conta IN ('BA', 'PI', 'MA', 'CE', 'RN', 'PB', 'PE', 'AL', 'SE') THEN 'NE'
            WHEN canal = 'Field' AND estado_conta = 'SP' AND cidade_conta = 'SÃ£o Paulo' THEN 'Sp Capital'
            WHEN canal = 'Field' AND estado_conta = 'SP' AND cidade_conta <> 'SÃ£o Paulo' THEN 'SP Interior & Litoral'
            WHEN canal = 'Inside' AND estado_conta IN ('RJ', 'MG', 'ES') THEN 'RJ+MG+ES'
            WHEN canal = 'Inside' AND estado_conta IN (
                'GO', 'BA', 'PB', 'PE', 'CE', 'DF', 'MS', 'MT', 'AL', 'MA',
                'PI', 'RN', 'SE', 'AC', 'AM', 'AP', 'PA', 'RO', 'RR', 'TO'
            ) THEN 'N+NE+CO'
            WHEN canal = 'Inside' AND estado_conta IN ('SC', 'PR', 'RS') THEN 'Sul+SP Interior'
            WHEN canal = 'Inside' AND estado_conta = 'SP' THEN
                CASE
                    WHEN cidade_conta IN (
                        'SÃ£o Paulo', 'SAO PAULO', 'Guarulhos', 'ArujÃ¡', 'Caieiras',
                        'Mogi das Cruzes', 'Osasco', 'Santana de ParnaÃ­ba', 'Santo AndrÃ©',
                        'Suzano', 'Cajamar', 'Diadema', 'Jandira', 'MairiporÃ£', 'Barueri',
                        'SÃ£o Caetano do Sul', 'Embu das Artes', 'SÃ£o Bernardo Do Campo',
                        'SAO BERNARDO DO CAMPO', 'TaboÃ£o da Serra', 'MauÃ¡', 'Cotia',
                        'Guararema', 'Franco da Rocha', 'CarapicuÃ­ba', 'Ferraz de Vasconcelos',
                        'Juquitiba', 'PoÃ¡', 'Itaquaquecetuba', 'Itapecerica da Serra',
                        'Santa Isabel', 'RibeirÃ£o Pires', 'Vargem Grande Paulista',
                        'Biritiba-Mirim', 'Itapevi', 'Embu-GuaÃ§u'
                    ) THEN 'SP Capital'
                    ELSE 'Sul+SP Interior'
                END
            ELSE 'Outros'
        END AS regionalizacao
    FROM planejamento.re_silver_planos_periodicos_cb
),
--Essas duas queries iniciais servem para montar a regionalizaÃ§Ã£o, a query Ã© exatamente igual a que o bryan fez na base dele
m4_pre AS (
    SELECT
        p.advertiser_id, p.mes_pago, p.antecipado, p.no_mes, p.transcorrido,
        c.canal_conta AS canal,
        CASE WHEN c.cordenador = '' THEN c.canal_conta ELSE c.cordenador END AS coordenador,
        c.estado, c.regionalizacao, c.tamanho, c.pacote,
        ROW_NUMBER() OVER(
            PARTITION BY p.advertiser_id, p.mes_pago
            ORDER BY (CASE WHEN c.mes_base = p.mes_pago THEN 1 ELSE 2 END), c.mes_base DESC
        ) AS rnk_desempate
    FROM planejamento.re_silver_receita_cb_paids_air p
    LEFT JOIN (
        SELECT *, ROW_NUMBER() OVER(PARTITION BY advertiser_id ORDER BY mes_base DESC) AS rnk
        FROM dados
    ) c ON p.advertiser_id = c.advertiser_id AND (c.mes_base = p.mes_pago OR c.rnk = 1)
    WHERE p.dt = (SELECT MAX(dt) FROM planejamento.re_silver_receita_cb_paids_air)
),

orig AS (
    SELECT canal_conta AS canal, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END AS coordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base FROM dados
    UNION
    SELECT aux_canal_out, CASE WHEN aux_coord_out = '' THEN aux_canal_out ELSE aux_coord_out END, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base FROM dados WHERE status_migrado = 'Migrado'
    UNION
    SELECT canal_conta, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END, estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado FROM dados WHERE classificacao_churn = 'CHURN'
    UNION
    SELECT aux_canal_out, CASE WHEN aux_coord_out = '' THEN aux_canal_out ELSE aux_coord_out END, estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado FROM dados WHERE classificacao_churn = 'CHURN'
    UNION
    SELECT canal_conta, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END, estado, regionalizacao, tamanho, pacote, advertiser_id, DATE_ADD('month', 1, mes_base) FROM dados
    UNION
    SELECT canal, coordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_pago FROM m4_pre WHERE rnk_desempate = 1
    UNION
    SELECT canal, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END, estado_conta, regionalizacao, tamanho, package_name, id_conta_olx AS advertiser_id, DATE_ADD('month', 1, competencia) FROM dados2
    UNION
    SELECT canal, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END, estado_conta, regionalizacao, tamanho, package_name, id_conta_olx AS advertiser_id, competencia FROM dados2
    UNION
    SELECT canal, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END, estado_conta, regionalizacao, tamanho, package_name, id_conta_olx AS advertiser_id, mes_churn FROM dados2 WHERE status_recorrente = 'Churn'
),

m1mout AS (
    SELECT aux_canal_out AS canal, CASE WHEN aux_coord_out = '' THEN aux_canal_out ELSE aux_coord_out END AS coordenador,
        estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base,
        SUM(CASE WHEN classificacao = 'Upgrade' AND status_migrado = 'Migrado' THEN delta ELSE 0 END) AS Upgradevl_MgOut,
        SUM(CASE WHEN classificacao = 'Upgrade' AND status_migrado = 'Migrado' THEN 1 ELSE 0 END) AS Upgradeqt_MgOut,
        SUM(CASE WHEN classificacao = 'Downgrade' AND status_migrado = 'Migrado' THEN delta ELSE 0 END) AS Downgradevl_MgOut,
        SUM(CASE WHEN classificacao = 'Downgrade' AND status_migrado = 'Migrado' THEN 1 ELSE 0 END) AS Downgradeqt_MgOut,
        SUM(CASE WHEN status_migrado = 'Migrado' THEN faturado_mes ELSE 0 END) AS Migra_out_vl,
        SUM(CASE WHEN status_migrado = 'Migrado' THEN 1 ELSE 0 END) AS Migra_out_qt
    FROM dados WHERE status_migrado = 'Migrado'
    GROUP BY aux_canal_out, aux_coord_out, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base
),

m1 AS (
    SELECT canal_conta AS canal, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END AS coordenador,
        estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base,
        SUM(CASE WHEN classificacao = 'Novo' THEN faturado_mes ELSE 0 END) AS Novovl,
        SUM(CASE WHEN classificacao = 'Novo' THEN 1 ELSE 0 END) AS Novoqt,
        SUM(CASE WHEN classificacao = 'Novo' AND COALESCE(classificacao_rec, '') = 'Novo' THEN faturado_mes ELSE 0 END) AS novo_cls_vl,
        SUM(CASE WHEN classificacao = 'Novo' AND COALESCE(classificacao_rec, '') = 'Novo' THEN 1 ELSE 0 END) AS novo_cls_qt,
        SUM(CASE WHEN COALESCE(classificacao_rec, '') = 'Recuperado' THEN faturado_mes ELSE 0 END) AS recuperado_vl,
        SUM(CASE WHEN COALESCE(classificacao_rec, '') = 'Recuperado' THEN 1 ELSE 0 END) AS recuperado_qt,
        SUM(CASE WHEN COALESCE(classificacao_rec, '') = 'Reativado' THEN faturado_mes ELSE 0 END) AS reativado_vl,
        SUM(CASE WHEN COALESCE(classificacao_rec, '') = 'Reativado' THEN 1 ELSE 0 END) AS reativado_qt,
        SUM(CASE WHEN classificacao = 'Upgrade' THEN delta ELSE 0 END) AS Upgradevl,
        SUM(CASE WHEN classificacao = 'Upgrade' THEN 1 ELSE 0 END) AS Upgradeqt,
        SUM(CASE WHEN classificacao = 'Downgrade' THEN delta ELSE 0 END) AS Downgradevl,
        SUM(CASE WHEN classificacao = 'Downgrade' THEN 1 ELSE 0 END) AS Downgradeqt,
        SUM(faturado_mes_campanha) AS campanha_vl,
        COALESCE(SUM(faturado_mes_bairro_vip), 0) + COALESCE(SUM(faturado_mes_topo_fixo), 0) AS sva_vl,
        SUM(pago_mes_campanha) AS pg_campanha_vl,
        COALESCE(SUM(pago_mes_bairro), 0) + COALESCE(SUM(pago_mes_topo), 0) AS pg_sva_vl,
        SUM(CASE WHEN classificacao = 'Novo' AND status_ts = '1-Paid' THEN faturado_mes ELSE 0 END) AS pg_Novovl,
        SUM(CASE WHEN classificacao = 'Novo' AND status_ts = '1-Paid' THEN 1 ELSE 0 END) AS pg_Novoqt,
        SUM(CASE WHEN classificacao = 'Upgrade' AND status_ts = '1-Paid' THEN delta ELSE 0 END) AS pg_Upgradevl,
        SUM(CASE WHEN classificacao = 'Upgrade' AND status_ts = '1-Paid' THEN 1 ELSE 0 END) AS pg_Upgradeqt,
        SUM(CASE WHEN classificacao = 'Downgrade' AND status_ts = '1-Paid' THEN delta ELSE 0 END) AS pg_Downgradevl,
        SUM(CASE WHEN classificacao = 'Downgrade' AND status_ts = '1-Paid' THEN 1 ELSE 0 END) AS pg_Downgradeqt
    FROM dados GROUP BY canal_conta, cordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base
),

m2 AS (
    SELECT canal_conta AS canal, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END AS coordenador,
        estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado AS mes_base,
        SUM(CASE WHEN classificacao_churn = 'CHURN' THEN COALESCE(faturado_mes, 0) * -1 ELSE 0 END) AS churnvl,
        SUM(CASE WHEN classificacao_churn = 'CHURN' THEN -1 ELSE 0 END) AS churnqt,
        SUM(CASE WHEN classificacao_churn = 'CHURN' AND status_ts = '1-Paid' THEN COALESCE(faturado_mes, 0) * -1 ELSE 0 END) AS pg_churnvl,
        SUM(CASE WHEN classificacao_churn = 'CHURN' AND status_ts = '1-Paid' THEN -1 ELSE 0 END) AS pg_churnqt
    FROM dados GROUP BY canal_conta, cordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado
),

m2mOut AS (
    SELECT aux_canal_out AS canal, CASE WHEN aux_coord_out = '' THEN aux_canal_out ELSE aux_coord_out END AS coordenador,
        estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado AS mes_base,
        SUM(CASE WHEN classificacao_churn = 'CHURN' AND status_migrado = 'Migrado' THEN COALESCE(faturado_mes, 0) * -1 ELSE 0 END) AS churnvl_MgOut,
        SUM(CASE WHEN classificacao_churn = 'CHURN' AND status_migrado = 'Migrado' THEN -1 ELSE 0 END) AS churnqt_MgOut
    FROM dados WHERE status_migrado = 'Migrado'
    GROUP BY aux_canal_out, aux_coord_out, estado, regionalizacao, tamanho, pacote, advertiser_id, dt_cancelado
),

m3 AS (
    SELECT canal_conta AS canal, CASE WHEN cordenador = '' THEN canal_conta ELSE cordenador END AS coordenador,
        estado, regionalizacao, tamanho, pacote, advertiser_id, DATE_ADD('month', 1, mes_base) AS mes_base,
        SUM(CASE WHEN dt_cancelado <> mes_base THEN faturado_mes WHEN dt_cancelado IS NULL THEN faturado_mes ELSE 0 END) AS carteira_inicialvl,
        SUM(CASE WHEN dt_cancelado <> mes_base THEN 1 WHEN dt_cancelado IS NULL THEN 1 ELSE 0 END) AS carteira_inicialqt,
        SUM(CASE WHEN dt_cancelado <> mes_base AND status_ts = '1-Paid' THEN faturado_mes WHEN dt_cancelado IS NULL AND status_ts = '1-Paid' THEN faturado_mes ELSE 0 END) AS pg_carteira_inicialvl,
        SUM(CASE WHEN dt_cancelado <> mes_base AND status_ts = '1-Paid' THEN 1 WHEN dt_cancelado IS NULL AND status_ts = '1-Paid' THEN 1 ELSE 0 END) AS pg_carteira_inicialqt
    FROM dados GROUP BY canal_conta, cordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_base
),

m4 AS (
    SELECT canal, coordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_pago AS mes_base,
        SUM(antecipado) AS pg_antecipado,
        SUM(CASE WHEN antecipado <> 0 THEN 1 ELSE 0 END) AS pg_antecipado_q,
        SUM(no_mes) AS pg_mes,
        SUM(CASE WHEN no_mes <> 0 THEN 1 ELSE 0 END) AS pg_mes_q,
        SUM(transcorrido) AS pg_transcorrido,
        SUM(CASE WHEN transcorrido <> 0 THEN 1 ELSE 0 END) AS pg_transcorrido_q
    FROM m4_pre WHERE rnk_desempate = 1
    GROUP BY canal, coordenador, estado, regionalizacao, tamanho, pacote, advertiser_id, mes_pago
),

ct_periodicos AS (
    SELECT tamanho, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END AS coordenador,
        canal, estado_conta AS estado, regionalizacao, package_name AS pacote, id_conta_olx AS advertiser_id, DATE_ADD('month', 1, competencia) AS mes_base,
        SUM(CASE WHEN mes_churn <> competencia THEN valor_mensal WHEN mes_churn IS NULL THEN valor_mensal ELSE 0 END) AS carteira_inicialvl,
        SUM(CASE WHEN mes_churn <> competencia THEN 1 WHEN mes_churn IS NULL THEN 1 ELSE 0 END) AS carteira_inicialqt
    FROM dados2 GROUP BY tamanho, coordenador_conta, canal, estado_conta, regionalizacao, package_name, id_conta_olx, competencia
),

novo_periodico AS (
    SELECT tamanho, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END AS coordenador,
        canal, estado_conta AS estado, regionalizacao, package_name AS pacote, id_conta_olx AS advertiser_id, competencia AS mes_base,
        SUM(CASE WHEN status_recorrente = 'Novo' THEN valor_mensal ELSE 0 END) AS Novovl,
        SUM(CASE WHEN status_recorrente = 'Novo' THEN 1 ELSE 0 END) AS Novoqt,
        SUM(valor_mensal) AS pagovl, COUNT(valor_mensal) AS pagoqt
    FROM dados2 GROUP BY tamanho, coordenador_conta, canal, estado_conta, regionalizacao, package_name, id_conta_olx, competencia
),

churn_periodicos AS (
    SELECT tamanho, CASE WHEN coordenador_conta = '' THEN canal ELSE coordenador_conta END AS coordenador,
        canal, estado_conta AS estado, regionalizacao, package_name AS pacote, id_conta_olx AS advertiser_id, mes_churn AS mes_base,
        SUM(CASE WHEN status_recorrente = 'Churn' THEN COALESCE(valor_mensal, 0) * -1 ELSE 0 END) AS churnvl,
        SUM(CASE WHEN status_recorrente = 'Churn' THEN -1 ELSE 0 END) AS churnqt
    FROM dados2 GROUP BY tamanho, coordenador_conta, canal, estado_conta, regionalizacao, package_name, id_conta_olx, mes_churn
),

advertiser_dim AS (
    SELECT
        advertiser_id,
        MAX_BY(advertiser_nome, ref_mes) AS advertiser_nome,
        MAX_BY(advertiser_industry, ref_mes) AS advertiser_industry
    FROM (
        SELECT
            advertiser_id,
            COALESCE(dono_conta, advertiser_id) AS advertiser_nome,
            mes_base AS ref_mes,
            advertiser_industry
        FROM dados
        WHERE advertiser_id IS NOT NULL

        UNION ALL

        SELECT
            id_conta_olx AS advertiser_id,
            COALESCE(nome_da_conta, id_conta_olx) AS advertiser_nome,
            competencia AS ref_mes,
            advertiser_industry
        FROM dados2
        WHERE id_conta_olx IS NOT NULL
    ) s
    GROUP BY advertiser_id
),

advertiser_name_map AS (
    SELECT id_conta_olx AS advertiser_id, MAX_BY(nome_da_conta, competencia) AS nome_da_conta
    FROM dados2
    GROUP BY id_conta_olx
),

top_anunciante AS (
    SELECT
        tb.mes_base,
        tb.canal,
        tb.estado,
        tb.regionalizacao,
        tb.tamanho,
        tb.pacote,
        COALESCE(an.nome_da_conta, tb.advertiser_id) AS top_anunciante_nome,
        CAST(tb.receita_faturada AS DECIMAL(18,2)) AS top_anunciante_receita
    FROM (
        SELECT
            d.mes_base,
            d.canal_conta AS canal,
            d.estado,
            d.regionalizacao,
            d.tamanho,
            d.pacote,
            d.advertiser_id,
            SUM(COALESCE(d.faturado_mes, 0)) AS receita_faturada,
            ROW_NUMBER() OVER (
                PARTITION BY d.mes_base, d.canal_conta, d.estado, d.regionalizacao, d.tamanho, d.pacote
                ORDER BY SUM(COALESCE(d.faturado_mes, 0)) DESC, d.advertiser_id
            ) AS rn
        FROM dados d
        GROUP BY d.mes_base, d.canal_conta, d.estado, d.regionalizacao, d.tamanho, d.pacote, d.advertiser_id
    ) tb
    LEFT JOIN advertiser_name_map an ON an.advertiser_id = tb.advertiser_id
    WHERE tb.rn = 1
),

-- Flat intermediÃ¡ria (mesmo cÃ¡lculo da mensal_flat)
flat AS (
    SELECT
        m8.mes_base,
        m8.advertiser_id,
        COALESCE(ad.advertiser_nome, m8.advertiser_id) AS advertiser_nome,
        CASE
            WHEN LOWER(COALESCE(ad.advertiser_industry, '')) LIKE '%real estate%' OR LOWER(COALESCE(ad.advertiser_industry, '')) = 're' THEN 'RE'
            WHEN LOWER(COALESCE(ad.advertiser_industry, '')) LIKE '%broker%' THEN 'Broker'
            WHEN LOWER(COALESCE(ad.advertiser_industry, '')) LIKE '%develop%' THEN 'Development'
            ELSE COALESCE(ad.advertiser_industry, 'Outros')
        END AS divisao_comercial,
        m8.canal,
        m8.pacote,
        m8.tamanho AS tamanho_pacote,
        m8.estado,
        m8.regionalizacao,
        CASE
            WHEN COALESCE(m8.regionalizacao, '') <> '' THEN 'REGIAO'
            WHEN COALESCE(m8.estado, '') <> '' THEN 'ESTADO'
            ELSE 'SEM_CLASSIFICACAO_GEO'
        END AS geo_classificacao,
        -- === FATURADO ===
        -- Carteira Inicial Total
        COALESCE(m5.carteira_inicialvl, 0) + COALESCE(m3.carteira_inicialvl, 0) AS ci_v,
        COALESCE(m5.carteira_inicialqt, 0) + COALESCE(m3.carteira_inicialqt, 0) AS ci_q,
        COALESCE(m3.pg_carteira_inicialvl, 0) AS ci_pg,
        -- Novo Total
        COALESCE(m1.Novovl, 0) + COALESCE(m7.Novovl, 0) AS novo_v,
        COALESCE(m1.Novoqt, 0) + COALESCE(m7.Novoqt, 0) AS novo_q,
        COALESCE(m1.pg_Novovl, 0) AS novo_pg,
        COALESCE(m1.novo_cls_vl, 0) AS cls_novo_v,
        COALESCE(m1.novo_cls_qt, 0) AS cls_novo_q,
        COALESCE(m1.recuperado_vl, 0) AS cls_recuperado_v,
        COALESCE(m1.recuperado_qt, 0) AS cls_recuperado_q,
        COALESCE(m1.reativado_vl, 0) AS cls_reativado_v,
        COALESCE(m1.reativado_qt, 0) AS cls_reativado_q,
        -- Upgrade
        COALESCE(m1.Upgradevl, 0) AS up_v,
        COALESCE(m1.Upgradeqt, 0) AS up_q,
        COALESCE(m1.pg_Upgradevl, 0) AS up_pg,
        -- Downgrade
        COALESCE(m1.Downgradevl, 0) AS down_v,
        COALESCE(m1.Downgradeqt, 0) AS down_q,
        COALESCE(m1.pg_Downgradevl, 0) AS down_pg,
        -- Churn Total
        COALESCE(m6.churnvl, 0) + COALESCE(m2.churnvl, 0) AS churn_v,
        COALESCE(m6.churnqt, 0) + COALESCE(m2.churnqt, 0) AS churn_q,
        COALESCE(m2.pg_churnvl, 0) AS churn_pg,
        -- Carteira Final (P) = CI_total + Novo_total + Up + Down + Churn_total
        (COALESCE(m5.carteira_inicialvl, 0) + COALESCE(m3.carteira_inicialvl, 0))
          + (COALESCE(m1.Novovl, 0) + COALESCE(m7.Novovl, 0))
          + COALESCE(m1.upgradevl, 0)
          + COALESCE(m1.downgradevl, 0)
          + (COALESCE(m6.churnvl, 0) + COALESCE(m2.churnvl, 0)) AS cf_v,
        (COALESCE(m5.carteira_inicialqt, 0) + COALESCE(m3.carteira_inicialqt, 0))
          + (COALESCE(m1.Novoqt, 0) + COALESCE(m7.Novoqt, 0))
          + COALESCE(m1.upgradeqt, 0)
          + COALESCE(m1.downgradeqt, 0)
          + (COALESCE(m6.churnqt, 0) + COALESCE(m2.churnqt, 0)) AS cf_q,
        COALESCE(m4.pg_antecipado, 0) + COALESCE(m4.pg_mes, 0) + COALESCE(m4.pg_transcorrido, 0) + COALESCE(m7.pagovl, 0) AS cf_pg,

        -- === PAGO OFICIAL (paids) ===
        -- CI Pago
        COALESCE(m3.pg_carteira_inicialvl, 0) AS pci_v,
        COALESCE(m3.pg_carteira_inicialqt, 0) AS pci_q,
        -- Novo Pago
        COALESCE(m1.pg_Novovl, 0) AS pnovo_v,
        COALESCE(m1.pg_Novoqt, 0) AS pnovo_q,
        -- Upgrade Pago
        COALESCE(m1.pg_Upgradevl, 0) AS pup_v,
        COALESCE(m1.pg_Upgradeqt, 0) AS pup_q,
        -- Downgrade Pago
        COALESCE(m1.pg_Downgradevl, 0) AS pdown_v,
        COALESCE(m1.pg_Downgradeqt, 0) AS pdown_q,
        -- Churn Pago
        COALESCE(m2.pg_churnvl, 0) AS pchurn_v,
        COALESCE(m2.pg_churnqt, 0) AS pchurn_q,
        -- CF Pago = soma dos acima
        COALESCE(m3.pg_carteira_inicialvl, 0) + COALESCE(m1.pg_Novovl, 0)
          + COALESCE(m1.pg_Upgradevl, 0) + COALESCE(m1.pg_Downgradevl, 0)
          + COALESCE(m2.pg_churnvl, 0) AS pcf_v,
        COALESCE(m3.pg_carteira_inicialqt, 0) + COALESCE(m1.pg_Novoqt, 0)
          + COALESCE(m1.pg_Upgradeqt, 0) + COALESCE(m1.pg_Downgradeqt, 0)
          + COALESCE(m2.pg_churnqt, 0) AS pcf_q,
        -- Total Pago Oficial (paids table + periodicos)
        COALESCE(m4.pg_antecipado, 0) + COALESCE(m4.pg_mes, 0) + COALESCE(m4.pg_transcorrido, 0) + COALESCE(m7.pagovl, 0) AS ptl_v,
        -- breakdown de pagamentos oficiais (valor + quantidade)
        COALESCE(m4.pg_antecipado, 0) AS pg_antecipado,
        COALESCE(m4.pg_mes, 0) AS pg_no_mes,
        COALESCE(m4.pg_transcorrido, 0) AS pg_transcorrido,
        COALESCE(m7.pagovl, 0) AS pg_periodico,
        COALESCE(m4.pg_antecipado_q, 0) AS pg_antecipado_q,
        COALESCE(m4.pg_mes_q, 0) AS pg_no_mes_q,
        COALESCE(m4.pg_transcorrido_q, 0) AS pg_transcorrido_q,
        COALESCE(m7.pagoqt, 0) AS pg_periodico_q,
        -- SVA
        COALESCE(m1.sva_vl, 0) AS sva_v,
        COALESCE(m1.pg_sva_vl, 0) AS pg_sva_v
    FROM orig AS m8
    LEFT JOIN advertiser_dim ad ON ad.advertiser_id = m8.advertiser_id
    LEFT JOIN m3 ON m8.mes_base = m3.mes_base AND m8.tamanho = m3.tamanho AND m8.pacote = m3.pacote AND m8.advertiser_id = m3.advertiser_id AND m8.coordenador = m3.coordenador AND m8.canal = m3.canal AND m8.estado = m3.estado AND m8.regionalizacao = m3.regionalizacao
    LEFT JOIN m1mout ON m1mout.mes_base = m8.mes_base AND m1mout.tamanho = m8.tamanho AND m1mout.pacote = m8.pacote AND m1mout.advertiser_id = m8.advertiser_id AND m1mout.coordenador = m8.coordenador AND m1mout.canal = m8.canal AND m1mout.estado = m8.estado AND m8.regionalizacao = m1mout.regionalizacao
    LEFT JOIN m1 ON m1.mes_base = m8.mes_base AND m1.tamanho = m8.tamanho AND m1.pacote = m8.pacote AND m1.advertiser_id = m8.advertiser_id AND m1.coordenador = m8.coordenador AND m1.canal = m8.canal AND m1.estado = m8.estado AND m8.regionalizacao = m1.regionalizacao
    LEFT JOIN m2 ON m2.mes_base = m8.mes_base AND m2.tamanho = m8.tamanho AND m2.pacote = m8.pacote AND m2.advertiser_id = m8.advertiser_id AND m2.coordenador = m8.coordenador AND m2.canal = m8.canal AND m2.estado = m8.estado AND m8.regionalizacao = m2.regionalizacao
    LEFT JOIN m2mOut ON m2mOut.mes_base = m8.mes_base AND m2mOut.tamanho = m8.tamanho AND m2mOut.pacote = m8.pacote AND m2mOut.advertiser_id = m8.advertiser_id AND m2mOut.coordenador = m8.coordenador AND m2mOut.canal = m8.canal AND m2mOut.estado = m8.estado AND m8.regionalizacao = m2mOut.regionalizacao
    LEFT JOIN m4 ON m4.mes_base = m8.mes_base AND m4.tamanho = m8.tamanho AND m4.pacote = m8.pacote AND m4.advertiser_id = m8.advertiser_id AND m4.coordenador = m8.coordenador AND m4.canal = m8.canal AND m4.estado = m8.estado AND m8.regionalizacao = m4.regionalizacao
    LEFT JOIN ct_periodicos m5 ON m5.mes_base = m8.mes_base AND m5.tamanho = m8.tamanho AND m5.pacote = m8.pacote AND m5.advertiser_id = m8.advertiser_id AND m5.coordenador = m8.coordenador AND m5.canal = m8.canal AND m5.estado = m8.estado AND m8.regionalizacao = m5.regionalizacao
    LEFT JOIN churn_periodicos m6 ON m6.mes_base = m8.mes_base AND m6.tamanho = m8.tamanho AND m6.pacote = m8.pacote AND m6.advertiser_id = m8.advertiser_id AND m6.coordenador = m8.coordenador AND m6.canal = m8.canal AND m6.estado = m8.estado AND m8.regionalizacao = m6.regionalizacao
    LEFT JOIN novo_periodico m7 ON m7.mes_base = m8.mes_base AND m7.tamanho = m8.tamanho AND m7.pacote = m8.pacote AND m7.advertiser_id = m8.advertiser_id AND m7.coordenador = m8.coordenador AND m7.canal = m8.canal AND m7.estado = m8.estado AND m8.regionalizacao = m7.regionalizacao
    WHERE m8.mes_base >= DATE '2025-01-01' AND m8.mes_base <= date_trunc('month', CURRENT_DATE)
)
-- AgregaÃ§Ã£o final por mÃªs â€” saÃ­da wide para Tableau Measure Names/Values
,mensal as(
    SELECT
    f.mes_base,
    f.advertiser_id,
    f.advertiser_nome,
    f.divisao_comercial,
    f.canal,
    f.pacote,
    f.tamanho_pacote,
    f.estado,
    f.regionalizacao,
    f.geo_classificacao,
    MAX(ta.top_anunciante_nome) AS top_anunciante_nome,
    CAST(MAX(ta.top_anunciante_receita) AS DECIMAL(18,2)) AS top_anunciante_receita,
    -- ===== FATURADO =====
    -- 1. Carteira Inicial Total
    CAST(SUM(ci_v) AS DECIMAL(18,2)) AS ci_valor,
    CAST(SUM(ci_q) AS DECIMAL(18,0)) AS ci_quantidade,
    CASE WHEN SUM(ci_q) <> 0 THEN CAST(ROUND(SUM(ci_v) / SUM(ci_q)) AS DECIMAL(18,0)) ELSE 0 END AS ci_arpu,
    CASE WHEN SUM(ci_v) <> 0 THEN CAST(ROUND(SUM(ci_pg) / SUM(ci_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS ci_tx_pagamento,
    -- 2. Novo Total
    CAST(SUM(novo_v) AS DECIMAL(18,2)) AS novo_valor,
    CAST(SUM(novo_q) AS DECIMAL(18,0)) AS novo_quantidade,
    CAST(SUM(cls_novo_v) AS DECIMAL(18,2)) AS novo_cls_valor,
    CAST(SUM(cls_novo_q) AS DECIMAL(18,0)) AS novo_cls_quantidade,
    CAST(SUM(cls_recuperado_v) AS DECIMAL(18,2)) AS recuperado_valor,
    CAST(SUM(cls_recuperado_q) AS DECIMAL(18,0)) AS recuperado_quantidade,
    CAST(SUM(cls_reativado_v) AS DECIMAL(18,2)) AS reativado_valor,
    CAST(SUM(cls_reativado_q) AS DECIMAL(18,0)) AS reativado_quantidade,
    CASE WHEN SUM(novo_q) <> 0 THEN CAST(ROUND(SUM(novo_v) / SUM(novo_q)) AS DECIMAL(18,0)) ELSE 0 END AS novo_arpu,
    CASE WHEN SUM(novo_v) <> 0 THEN CAST(ROUND(SUM(novo_pg) / SUM(novo_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS novo_tx_pagamento,
    -- 3. Upgrade
    CAST(SUM(up_v) AS DECIMAL(18,2)) AS up_valor,
    CAST(SUM(up_q) AS DECIMAL(18,0)) AS up_quantidade,
    CASE WHEN SUM(up_q) <> 0 THEN CAST(ROUND(SUM(up_v) / SUM(up_q)) AS DECIMAL(18,0)) ELSE 0 END AS up_arpu,
    CASE WHEN SUM(up_v) <> 0 THEN CAST(ROUND(SUM(up_pg) / SUM(up_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS up_tx_pagamento,
    -- 4. Downgrade
    CAST(SUM(down_v) AS DECIMAL(18,2)) AS down_valor,
    CAST(SUM(down_q) AS DECIMAL(18,0)) AS down_quantidade,
    CASE WHEN SUM(down_q) <> 0 THEN CAST(ROUND(SUM(down_v) / SUM(down_q)) AS DECIMAL(18,0)) ELSE 0 END AS down_arpu,
    CASE WHEN SUM(down_v) <> 0 THEN CAST(ROUND(SUM(down_pg) / SUM(down_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS down_tx_pagamento,
    -- 5. Churn Total
    CAST(SUM(churn_v) AS DECIMAL(18,2)) AS churn_valor,
    CAST(SUM(churn_q) AS DECIMAL(18,0)) AS churn_quantidade,
    CASE WHEN SUM(churn_q) <> 0 THEN CAST(ROUND(SUM(churn_v) / SUM(churn_q)) AS DECIMAL(18,0)) ELSE 0 END AS churn_arpu,
    CASE WHEN SUM(churn_v) <> 0 THEN CAST(ROUND(SUM(churn_pg) / SUM(churn_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS churn_tx_pagamento,
    -- 6. Carteira Final (P)
    CAST(SUM(cf_v) AS DECIMAL(18,2)) AS cf_valor,
    CAST(SUM(cf_q) AS DECIMAL(18,0)) AS cf_quantidade,
    CASE WHEN SUM(cf_q) <> 0 THEN CAST(ROUND(SUM(cf_v) / SUM(cf_q)) AS DECIMAL(18,0)) ELSE 0 END AS cf_arpu,
    CASE WHEN SUM(cf_v) <> 0 THEN CAST(ROUND(SUM(cf_pg) / SUM(cf_v) * 100) AS DECIMAL(18,0)) ELSE 0 END AS cf_tx_pagamento,
    -- manter alias cf_final e split faturado/sva
    CAST(SUM(cf_v) AS DECIMAL(18,2)) AS cf_final,
    CAST(SUM(sva_v) AS DECIMAL(18,2)) AS cf_final_sva,
    CAST(SUM(cf_v) - SUM(sva_v) AS DECIMAL(18,2)) AS cf_final_faturado,
    -- ===== PAGO OFICIAL =====
    -- 1. CI Pago
    CAST(SUM(pci_v) AS DECIMAL(18,2)) AS pg_ci_valor,
    CAST(SUM(pci_q) AS DECIMAL(18,0)) AS pg_ci_quantidade,
    CASE WHEN SUM(pci_q) <> 0 THEN CAST(ROUND(SUM(pci_v) / SUM(pci_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_ci_arpu,
    -- 2. Novo Pago
    CAST(SUM(pnovo_v) AS DECIMAL(18,2)) AS pg_novo_valor,
    CAST(SUM(pnovo_q) AS DECIMAL(18,0)) AS pg_novo_quantidade,
    CASE WHEN SUM(pnovo_q) <> 0 THEN CAST(ROUND(SUM(pnovo_v) / SUM(pnovo_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_novo_arpu,
    -- 3. Upgrade Pago
    CAST(SUM(pup_v) AS DECIMAL(18,2)) AS pg_up_valor,
    CAST(SUM(pup_q) AS DECIMAL(18,0)) AS pg_up_quantidade,
    CASE WHEN SUM(pup_q) <> 0 THEN CAST(ROUND(SUM(pup_v) / SUM(pup_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_up_arpu,
    -- 4. Downgrade Pago
    CAST(SUM(pdown_v) AS DECIMAL(18,2)) AS pg_down_valor,
    CAST(SUM(pdown_q) AS DECIMAL(18,0)) AS pg_down_quantidade,
    CASE WHEN SUM(pdown_q) <> 0 THEN CAST(ROUND(SUM(pdown_v) / SUM(pdown_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_down_arpu,
    -- 5. Churn Pago
    CAST(SUM(pchurn_v) AS DECIMAL(18,2)) AS pg_churn_valor,
    CAST(SUM(pchurn_q) AS DECIMAL(18,0)) AS pg_churn_quantidade,
    CASE WHEN SUM(pchurn_q) <> 0 THEN CAST(ROUND(SUM(pchurn_v) / SUM(pchurn_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_churn_arpu,
    -- 6. Carteira Final Paga
    CAST(SUM(pcf_v) AS DECIMAL(18,2)) AS pg_cf_valor,
    CAST(SUM(pcf_q) AS DECIMAL(18,0)) AS pg_cf_quantidade,
    CASE WHEN SUM(pcf_q) <> 0 THEN CAST(ROUND(SUM(pcf_v) / SUM(pcf_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_cf_arpu,
    -- aliases pagos: total + split faturado / sva
    CAST(SUM(pcf_v) AS DECIMAL(18,2)) AS pg_cf_final,
    CAST(SUM(pg_sva_v) AS DECIMAL(18,2)) AS pg_cf_final_sva,
    CAST(SUM(pcf_v) - SUM(pg_sva_v) AS DECIMAL(18,2)) AS pg_cf_final_faturado,
    -- 7. Total Pago Oficial (antecipado + no_mes + transcorrido + periodicos)
    CAST(SUM(ptl_v) AS DECIMAL(18,2)) AS pg_total_oficial,
    -- detalhe pagos oficiais
    CAST(SUM(pg_antecipado) AS DECIMAL(18,2)) AS pg_antecipado_valor,
    CAST(SUM(pg_antecipado_q) AS DECIMAL(18,0)) AS pg_antecipado_quantidade,
    CASE WHEN SUM(pg_antecipado_q) <> 0 THEN CAST(ROUND(SUM(pg_antecipado) / SUM(pg_antecipado_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_antecipado_arpu,

    CAST(SUM(pg_no_mes) AS DECIMAL(18,2)) AS pg_no_mes_valor,
    CAST(SUM(pg_no_mes_q) AS DECIMAL(18,0)) AS pg_no_mes_quantidade,
    CASE WHEN SUM(pg_no_mes_q) <> 0 THEN CAST(ROUND(SUM(pg_no_mes) / SUM(pg_no_mes_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_no_mes_arpu,

    CAST(SUM(pg_transcorrido) AS DECIMAL(18,2)) AS pg_transcorrido_valor,
    CAST(SUM(pg_transcorrido_q) AS DECIMAL(18,0)) AS pg_transcorrido_quantidade,
    CASE WHEN SUM(pg_transcorrido_q) <> 0 THEN CAST(ROUND(SUM(pg_transcorrido) / SUM(pg_transcorrido_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_transcorrido_arpu,

    CAST(SUM(pg_periodico) AS DECIMAL(18,2)) AS pg_periodico_valor,
    CAST(SUM(pg_periodico_q) AS DECIMAL(18,0)) AS pg_periodico_quantidade,
    CASE WHEN SUM(pg_periodico_q) <> 0 THEN CAST(ROUND(SUM(pg_periodico) / SUM(pg_periodico_q)) AS DECIMAL(18,0)) ELSE 0 END AS pg_periodico_arpu,
    -- ===== SVA =====
    CAST(SUM(sva_v) AS DECIMAL(18,2)) AS sva_valor,
    CAST(SUM(pg_sva_v) AS DECIMAL(18,2)) AS pg_sva_valor
FROM flat f
LEFT JOIN top_anunciante ta
    ON ta.mes_base = f.mes_base
    AND ta.canal = f.canal
    AND ta.estado = f.estado
    AND ta.regionalizacao = f.regionalizacao
    AND ta.tamanho = f.tamanho_pacote
    AND ta.pacote = f.pacote
GROUP BY f.mes_base, f.advertiser_id, f.advertiser_nome, f.divisao_comercial, f.canal, f.pacote, f.tamanho_pacote, f.estado, f.regionalizacao, f.geo_classificacao)


---- Select final: MoM / YoY para mÃ©tricas de valor

SELECT
  mes_base,
    advertiser_id,      -- Identificador único do anunciante (chave de granularidade)
    advertiser_nome,    -- Nome literal do anunciante (resolvido por advertiser_id)
    divisao_comercial,  -- Segmentação comercial padronizada: RE, Broker, Development ou Outros
    canal,
    pacote,
    tamanho_pacote,
    estado,
    regionalizacao,
    geo_classificacao,
    top_anunciante_nome,
    top_anunciante_receita,

  -- Carteira Inicial (Faturado)
  CAST(ci_valor AS DECIMAL(18,2)) AS ci_valor,
  LAG(ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS ci_valor_prev_m,
  LAG(ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS ci_valor_prev_y,
  CAST(ci_valor - COALESCE(LAG(ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS ci_valor_mom_delta,
  CASE WHEN LAG(ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((ci_valor / LAG(ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS ci_valor_mom_pct,
  CAST(ci_valor - COALESCE(LAG(ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS ci_valor_yoy_delta,
  CASE WHEN LAG(ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((ci_valor / LAG(ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS ci_valor_yoy_pct,

  -- Novo
  CAST(novo_valor AS DECIMAL(18,2)) AS novo_valor,
    CAST(novo_cls_valor AS DECIMAL(18,2)) AS novo_cls_valor,
    CAST(novo_cls_quantidade AS DECIMAL(18,0)) AS novo_cls_quantidade,
    CAST(recuperado_valor AS DECIMAL(18,2)) AS recuperado_valor,
    CAST(recuperado_quantidade AS DECIMAL(18,0)) AS recuperado_quantidade,
    CAST(reativado_valor AS DECIMAL(18,2)) AS reativado_valor,
    CAST(reativado_quantidade AS DECIMAL(18,0)) AS reativado_quantidade,
  LAG(novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS novo_valor_prev_m,
  LAG(novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS novo_valor_prev_y,
  CAST(novo_valor - COALESCE(LAG(novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS novo_valor_mom_delta,
  CASE WHEN LAG(novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((novo_valor / LAG(novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS novo_valor_mom_pct,
  CAST(novo_valor - COALESCE(LAG(novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS novo_valor_yoy_delta,
  CASE WHEN LAG(novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((novo_valor / LAG(novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS novo_valor_yoy_pct,

  -- Upgrade
  CAST(up_valor AS DECIMAL(18,2)) AS up_valor,
  LAG(up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS up_valor_prev_m,
  LAG(up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS up_valor_prev_y,
  CAST(up_valor - COALESCE(LAG(up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS up_valor_mom_delta,
  CASE WHEN LAG(up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((up_valor / LAG(up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS up_valor_mom_pct,
  CAST(up_valor - COALESCE(LAG(up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS up_valor_yoy_delta,
  CASE WHEN LAG(up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((up_valor / LAG(up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS up_valor_yoy_pct,

  -- Downgrade
  CAST(down_valor AS DECIMAL(18,2)) AS down_valor,
  LAG(down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS down_valor_prev_m,
  LAG(down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS down_valor_prev_y,
  CAST(down_valor - COALESCE(LAG(down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS down_valor_mom_delta,
  CASE WHEN LAG(down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((down_valor / LAG(down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS down_valor_mom_pct,
  CAST(down_valor - COALESCE(LAG(down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS down_valor_yoy_delta,
  CASE WHEN LAG(down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((down_valor / LAG(down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS down_valor_yoy_pct,

  -- Churn
  CAST(churn_valor AS DECIMAL(18,2)) AS churn_valor,
  LAG(churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS churn_valor_prev_m,
  LAG(churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS churn_valor_prev_y,
  CAST(churn_valor - COALESCE(LAG(churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS churn_valor_mom_delta,
  CASE WHEN LAG(churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((churn_valor / LAG(churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS churn_valor_mom_pct,
  CAST(churn_valor - COALESCE(LAG(churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS churn_valor_yoy_delta,
  CASE WHEN LAG(churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((churn_valor / LAG(churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS churn_valor_yoy_pct,

  -- Carteira Final
  CAST(cf_valor AS DECIMAL(18,2)) AS cf_valor,
  LAG(cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_valor_prev_m,
  LAG(cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_valor_prev_y,
  CAST(cf_valor - COALESCE(LAG(cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_valor_mom_delta,
  CASE WHEN LAG(cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_valor / LAG(cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_valor_mom_pct,
  CAST(cf_valor - COALESCE(LAG(cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_valor_yoy_delta,
  CASE WHEN LAG(cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_valor / LAG(cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_valor_yoy_pct,

  -- Carteira Final (split: total / faturado / sva)
  CAST(cf_final AS DECIMAL(18,2)) AS cf_final,
  LAG(cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_prev_m,
  LAG(cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_prev_y,
  CAST(cf_final - COALESCE(LAG(cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_mom_delta,
  CASE WHEN LAG(cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final / LAG(cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_mom_pct,
  CAST(cf_final - COALESCE(LAG(cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_yoy_delta,
  CASE WHEN LAG(cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final / LAG(cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_yoy_pct,

  CAST(cf_final_faturado AS DECIMAL(18,2)) AS cf_final_faturado,
  LAG(cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_faturado_prev_m,
  LAG(cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_faturado_prev_y,
  CAST(cf_final_faturado - COALESCE(LAG(cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_faturado_mom_delta,
  CASE WHEN LAG(cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final_faturado / LAG(cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_faturado_mom_pct,
  CAST(cf_final_faturado - COALESCE(LAG(cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_faturado_yoy_delta,
  CASE WHEN LAG(cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final_faturado / LAG(cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_faturado_yoy_pct,

  CAST(cf_final_sva AS DECIMAL(18,2)) AS cf_final_sva,
  LAG(cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_sva_prev_m,
  LAG(cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS cf_final_sva_prev_y,
  CAST(cf_final_sva - COALESCE(LAG(cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_sva_mom_delta,
  CASE WHEN LAG(cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final_sva / LAG(cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_sva_mom_pct,
  CAST(cf_final_sva - COALESCE(LAG(cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS cf_final_sva_yoy_delta,
  CASE WHEN LAG(cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((cf_final_sva / LAG(cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS cf_final_sva_yoy_pct,

  -- SVA
  CAST(sva_valor AS DECIMAL(18,2)) AS sva_valor,
  LAG(sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS sva_valor_prev_m,
  LAG(sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS sva_valor_prev_y,
  CAST(sva_valor - COALESCE(LAG(sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS sva_valor_mom_delta,
  CASE WHEN LAG(sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((sva_valor / LAG(sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS sva_valor_mom_pct,
  CAST(sva_valor - COALESCE(LAG(sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS sva_valor_yoy_delta,
  CASE WHEN LAG(sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((sva_valor / LAG(sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS sva_valor_yoy_pct,

  -- Pago Oficial (valores)
  CAST(pg_ci_valor AS DECIMAL(18,2)) AS pg_ci_valor,
  LAG(pg_ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_ci_valor_prev_m,
  LAG(pg_ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_ci_valor_prev_y,
  CAST(pg_ci_valor - COALESCE(LAG(pg_ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_ci_valor_mom_delta,
  CASE WHEN LAG(pg_ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_ci_valor / LAG(pg_ci_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_ci_valor_mom_pct,
  CAST(pg_ci_valor - COALESCE(LAG(pg_ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_ci_valor_yoy_delta,
  CASE WHEN LAG(pg_ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_ci_valor / LAG(pg_ci_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_ci_valor_yoy_pct,

  CAST(pg_novo_valor AS DECIMAL(18,2)) AS pg_novo_valor,
  LAG(pg_novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_novo_valor_prev_m,
  LAG(pg_novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_novo_valor_prev_y,
  CAST(pg_novo_valor - COALESCE(LAG(pg_novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_novo_valor_mom_delta,
  CASE WHEN LAG(pg_novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_novo_valor / LAG(pg_novo_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_novo_valor_mom_pct,
  CAST(pg_novo_valor - COALESCE(LAG(pg_novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_novo_valor_yoy_delta,
  CASE WHEN LAG(pg_novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_novo_valor / LAG(pg_novo_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_novo_valor_yoy_pct,

  CAST(pg_up_valor AS DECIMAL(18,2)) AS pg_up_valor,
  LAG(pg_up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_up_valor_prev_m,
  LAG(pg_up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_up_valor_prev_y,
  CAST(pg_up_valor - COALESCE(LAG(pg_up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_up_valor_mom_delta,
  CASE WHEN LAG(pg_up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_up_valor / LAG(pg_up_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_up_valor_mom_pct,
  CAST(pg_up_valor - COALESCE(LAG(pg_up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_up_valor_yoy_delta,
  CASE WHEN LAG(pg_up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_up_valor / LAG(pg_up_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_up_valor_yoy_pct,

  CAST(pg_down_valor AS DECIMAL(18,2)) AS pg_down_valor,
  LAG(pg_down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_down_valor_prev_m,
  LAG(pg_down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_down_valor_prev_y,
  CAST(pg_down_valor - COALESCE(LAG(pg_down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_down_valor_mom_delta,
  CASE WHEN LAG(pg_down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_down_valor / LAG(pg_down_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_down_valor_mom_pct,
  CAST(pg_down_valor - COALESCE(LAG(pg_down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_down_valor_yoy_delta,
  CASE WHEN LAG(pg_down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_down_valor / LAG(pg_down_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_down_valor_yoy_pct,

  CAST(pg_churn_valor AS DECIMAL(18,2)) AS pg_churn_valor,
  LAG(pg_churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_churn_valor_prev_m,
  LAG(pg_churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_churn_valor_prev_y,
  CAST(pg_churn_valor - COALESCE(LAG(pg_churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_churn_valor_mom_delta,
  CASE WHEN LAG(pg_churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_churn_valor / LAG(pg_churn_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_churn_valor_mom_pct,
  CAST(pg_churn_valor - COALESCE(LAG(pg_churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_churn_valor_yoy_delta,
  CASE WHEN LAG(pg_churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_churn_valor / LAG(pg_churn_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_churn_valor_yoy_pct,

  CAST(pg_cf_valor AS DECIMAL(18,2)) AS pg_cf_valor,
  LAG(pg_cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_valor_prev_m,
  LAG(pg_cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_valor_prev_y,
  CAST(pg_cf_valor - COALESCE(LAG(pg_cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_valor_mom_delta,
  CASE WHEN LAG(pg_cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_valor / LAG(pg_cf_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_valor_mom_pct,
  CAST(pg_cf_valor - COALESCE(LAG(pg_cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_valor_yoy_delta,
  CASE WHEN LAG(pg_cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_valor / LAG(pg_cf_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_valor_yoy_pct,

  -- Carteira Final Paga (split: total / faturado / sva)
  CAST(pg_cf_final AS DECIMAL(18,2)) AS pg_cf_final,
  LAG(pg_cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_prev_m,
  LAG(pg_cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_prev_y,
  CAST(pg_cf_final - COALESCE(LAG(pg_cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_mom_delta,
  CASE WHEN LAG(pg_cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final / LAG(pg_cf_final,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_mom_pct,
  CAST(pg_cf_final - COALESCE(LAG(pg_cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_yoy_delta,
  CASE WHEN LAG(pg_cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final / LAG(pg_cf_final,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_yoy_pct,

  CAST(pg_cf_final_faturado AS DECIMAL(18,2)) AS pg_cf_final_faturado,
  LAG(pg_cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_faturado_prev_m,
  LAG(pg_cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_faturado_prev_y,
  CAST(pg_cf_final_faturado - COALESCE(LAG(pg_cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_faturado_mom_delta,
  CASE WHEN LAG(pg_cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final_faturado / LAG(pg_cf_final_faturado,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_faturado_mom_pct,
  CAST(pg_cf_final_faturado - COALESCE(LAG(pg_cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_faturado_yoy_delta,
  CASE WHEN LAG(pg_cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final_faturado / LAG(pg_cf_final_faturado,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_faturado_yoy_pct,

  CAST(pg_cf_final_sva AS DECIMAL(18,2)) AS pg_cf_final_sva,
  LAG(pg_cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_sva_prev_m,
  LAG(pg_cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_cf_final_sva_prev_y,
  CAST(pg_cf_final_sva - COALESCE(LAG(pg_cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_sva_mom_delta,
  CASE WHEN LAG(pg_cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final_sva / LAG(pg_cf_final_sva,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_sva_mom_pct,
  CAST(pg_cf_final_sva - COALESCE(LAG(pg_cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_cf_final_sva_yoy_delta,
  CASE WHEN LAG(pg_cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_cf_final_sva / LAG(pg_cf_final_sva,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_cf_final_sva_yoy_pct,

  -- Pagamentos oficiais: breakdown (valor, quantidade, ARPU + MoM/YoY para valor)
  CAST(pg_antecipado_valor AS DECIMAL(18,2)) AS pg_antecipado_valor,
  LAG(pg_antecipado_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_antecipado_valor_prev_m,
  LAG(pg_antecipado_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_antecipado_valor_prev_y,
  CAST(pg_antecipado_valor - COALESCE(LAG(pg_antecipado_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_antecipado_valor_mom_delta,
  CASE WHEN LAG(pg_antecipado_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_antecipado_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_antecipado_valor / LAG(pg_antecipado_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_antecipado_valor_mom_pct,
  CAST(pg_antecipado_valor - COALESCE(LAG(pg_antecipado_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_antecipado_valor_yoy_delta,
  CASE WHEN LAG(pg_antecipado_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_antecipado_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_antecipado_valor / LAG(pg_antecipado_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_antecipado_valor_yoy_pct,
  CAST(pg_antecipado_quantidade AS DECIMAL(18,0)) AS pg_antecipado_quantidade,
  CAST(pg_antecipado_arpu AS DECIMAL(18,0)) AS pg_antecipado_arpu,

  CAST(pg_no_mes_valor AS DECIMAL(18,2)) AS pg_no_mes_valor,
  LAG(pg_no_mes_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_no_mes_valor_prev_m,
  LAG(pg_no_mes_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_no_mes_valor_prev_y,
  CAST(pg_no_mes_valor - COALESCE(LAG(pg_no_mes_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_no_mes_valor_mom_delta,
  CASE WHEN LAG(pg_no_mes_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_no_mes_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_no_mes_valor / LAG(pg_no_mes_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_no_mes_valor_mom_pct,
  CAST(pg_no_mes_valor - COALESCE(LAG(pg_no_mes_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_no_mes_valor_yoy_delta,
  CASE WHEN LAG(pg_no_mes_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_no_mes_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_no_mes_valor / LAG(pg_no_mes_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_no_mes_valor_yoy_pct,
  CAST(pg_no_mes_quantidade AS DECIMAL(18,0)) AS pg_no_mes_quantidade,
  CAST(pg_no_mes_arpu AS DECIMAL(18,0)) AS pg_no_mes_arpu,

  CAST(pg_transcorrido_valor AS DECIMAL(18,2)) AS pg_transcorrido_valor,
  LAG(pg_transcorrido_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_transcorrido_valor_prev_m,
  LAG(pg_transcorrido_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_transcorrido_valor_prev_y,
  CAST(pg_transcorrido_valor - COALESCE(LAG(pg_transcorrido_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_transcorrido_valor_mom_delta,
  CASE WHEN LAG(pg_transcorrido_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_transcorrido_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_transcorrido_valor / LAG(pg_transcorrido_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_transcorrido_valor_mom_pct,
  CAST(pg_transcorrido_valor - COALESCE(LAG(pg_transcorrido_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_transcorrido_valor_yoy_delta,
  CASE WHEN LAG(pg_transcorrido_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_transcorrido_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_transcorrido_valor / LAG(pg_transcorrido_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_transcorrido_valor_yoy_pct,
  CAST(pg_transcorrido_quantidade AS DECIMAL(18,0)) AS pg_transcorrido_quantidade,
  CAST(pg_transcorrido_arpu AS DECIMAL(18,0)) AS pg_transcorrido_arpu,

  CAST(pg_periodico_valor AS DECIMAL(18,2)) AS pg_periodico_valor,
  LAG(pg_periodico_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_periodico_valor_prev_m,
  LAG(pg_periodico_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_periodico_valor_prev_y,
  CAST(pg_periodico_valor - COALESCE(LAG(pg_periodico_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_periodico_valor_mom_delta,
  CASE WHEN LAG(pg_periodico_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_periodico_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_periodico_valor / LAG(pg_periodico_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_periodico_valor_mom_pct,
  CAST(pg_periodico_valor - COALESCE(LAG(pg_periodico_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_periodico_valor_yoy_delta,
  CASE WHEN LAG(pg_periodico_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_periodico_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_periodico_valor / LAG(pg_periodico_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_periodico_valor_yoy_pct,
  CAST(pg_periodico_quantidade AS DECIMAL(18,0)) AS pg_periodico_quantidade,
  CAST(pg_periodico_arpu AS DECIMAL(18,0)) AS pg_periodico_arpu,

  CAST(pg_total_oficial AS DECIMAL(18,2)) AS pg_total_oficial,
  LAG(pg_total_oficial,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_total_oficial_prev_m,
  LAG(pg_total_oficial,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_total_oficial_prev_y,
  CAST(pg_total_oficial - COALESCE(LAG(pg_total_oficial,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_total_oficial_mom_delta,
  CASE WHEN LAG(pg_total_oficial,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_total_oficial,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_total_oficial / LAG(pg_total_oficial,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_total_oficial_mom_pct,
  CAST(pg_total_oficial - COALESCE(LAG(pg_total_oficial,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_total_oficial_yoy_delta,
  CASE WHEN LAG(pg_total_oficial,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_total_oficial,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_total_oficial / LAG(pg_total_oficial,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_total_oficial_yoy_pct,

  -- DiferenÃ§a entre caixa recebido no mÃªs e pagamentos aplicados ao faturado deste mÃªs
  CAST((pg_total_oficial - pg_cf_valor) AS DECIMAL(18,2)) AS pg_diff,
  LAG((pg_total_oficial - pg_cf_valor),1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_diff_prev_m,
  LAG((pg_total_oficial - pg_cf_valor),12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_diff_prev_y,
  CAST((pg_total_oficial - pg_cf_valor) - COALESCE(LAG((pg_total_oficial - pg_cf_valor),1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_diff_mom_delta,
  CASE WHEN LAG((pg_total_oficial - pg_cf_valor),1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG((pg_total_oficial - pg_cf_valor),1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND(((pg_total_oficial - pg_cf_valor) / LAG((pg_total_oficial - pg_cf_valor),1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_diff_mom_pct,
  CAST((pg_total_oficial - pg_cf_valor) - COALESCE(LAG((pg_total_oficial - pg_cf_valor),12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_diff_yoy_delta,
  CASE WHEN LAG((pg_total_oficial - pg_cf_valor),12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG((pg_total_oficial - pg_cf_valor),12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND(((pg_total_oficial - pg_cf_valor) / LAG((pg_total_oficial - pg_cf_valor),12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_diff_yoy_pct,

  CAST(pg_sva_valor AS DECIMAL(18,2)) AS pg_sva_valor,
  LAG(pg_sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_sva_valor_prev_m,
  LAG(pg_sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) AS pg_sva_valor_prev_y,
  CAST(pg_sva_valor - COALESCE(LAG(pg_sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_sva_valor_mom_delta,
  CASE WHEN LAG(pg_sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_sva_valor / LAG(pg_sva_valor,1) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_sva_valor_mom_pct,
  CAST(pg_sva_valor - COALESCE(LAG(pg_sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base), 0) AS DECIMAL(18,2)) AS pg_sva_valor_yoy_delta,
  CASE WHEN LAG(pg_sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) IS NULL OR LAG(pg_sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) = 0 THEN NULL
      ELSE ROUND((pg_sva_valor / LAG(pg_sva_valor,12) OVER (PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao, geo_classificacao ORDER BY mes_base) - 1) * 100, 2) END AS pg_sva_valor_yoy_pct

FROM mensal
ORDER BY mes_base

