-- Query resumida para estudo (mantem os principais blocos de negocio)
-- Fonte mock: schema mock criado em 00_duckdb_setup_mock.sql

WITH dados AS (
    SELECT
        advertiser_id,
        CAST(mes_base AS DATE) AS mes_base,
        tamanho,
        pacote,
        estado,
        municipio,
        status_ts,
        CAST(faturado_mes AS DOUBLE) AS faturado_mes,
        classificacao,
        classificacao_rec,
        classificacao_churn,
        CAST(dt_cancelado AS DATE) AS dt_cancelado,
        CAST(delta AS DOUBLE) AS delta,
        CAST(faturado_mes_bairro_vip AS DOUBLE) AS faturado_mes_bairro_vip,
        CAST(faturado_mes_topo_fixo AS DOUBLE) AS faturado_mes_topo_fixo,
        CAST(pago_mes_bairro AS DOUBLE) AS pago_mes_bairro,
        CAST(pago_mes_topo AS DOUBLE) AS pago_mes_topo,
        canal_conta,
        dono_conta,
        cordenador,
        advertiser_industry,
        CASE
            WHEN canal_conta = 'Field' AND estado = 'SP' AND municipio = 'São Paulo' THEN 'Sp Capital'
            WHEN canal_conta = 'Inside' AND estado IN ('RJ', 'MG', 'ES') THEN 'RJ+MG+ES'
            WHEN canal_conta = 'Inside' AND estado = 'SP' THEN 'SP Capital'
            ELSE 'Outros'
        END AS regionalizacao
    FROM mock.re_gold_receita_unificado_air
),
paids AS (
    SELECT
        advertiser_id,
        CAST(mes_pago AS DATE) AS mes_base,
        CAST(antecipado AS DOUBLE) AS pg_antecipado,
        CAST(no_mes AS DOUBLE) AS pg_no_mes,
        CAST(transcorrido AS DOUBLE) AS pg_transcorrido
    FROM mock.re_silver_receita_cb_paids_air
),
periodicos AS (
    SELECT
        id_conta_olx AS advertiser_id,
        CAST(competencia AS DATE) AS mes_base,
        CAST(valor_mensal AS DOUBLE) AS pagovl
    FROM mock.re_silver_planos_periodicos_cb
),
base AS (
    SELECT
        d.mes_base,
        d.advertiser_id,
        COALESCE(d.dono_conta, d.advertiser_id) AS advertiser_nome,
        CASE
            WHEN LOWER(COALESCE(d.advertiser_industry, '')) LIKE '%real estate%' THEN 'RE'
            WHEN LOWER(COALESCE(d.advertiser_industry, '')) LIKE '%broker%' THEN 'Broker'
            WHEN LOWER(COALESCE(d.advertiser_industry, '')) LIKE '%develop%' THEN 'Development'
            ELSE 'Outros'
        END AS divisao_comercial,
        d.canal_conta AS canal,
        d.pacote,
        d.tamanho AS tamanho_pacote,
        d.estado,
        d.regionalizacao,
        SUM(CASE WHEN d.classificacao = 'Novo' THEN d.faturado_mes ELSE 0 END) AS novo_valor,
        SUM(CASE WHEN d.classificacao = 'Upgrade' THEN d.delta ELSE 0 END) AS up_valor,
        SUM(CASE WHEN d.classificacao = 'Downgrade' THEN d.delta ELSE 0 END) AS down_valor,
        SUM(CASE WHEN d.classificacao_churn = 'CHURN' THEN -ABS(d.faturado_mes) ELSE 0 END) AS churn_valor,
        SUM(d.faturado_mes) AS cf_valor,
        SUM(COALESCE(d.faturado_mes_bairro_vip, 0) + COALESCE(d.faturado_mes_topo_fixo, 0)) AS sva_valor,
        SUM(COALESCE(d.pago_mes_bairro, 0) + COALESCE(d.pago_mes_topo, 0)) AS pg_sva_valor
    FROM dados d
    GROUP BY 1,2,3,4,5,6,7,8,9
),
base_pg AS (
    SELECT
        b.*,
        COALESCE(p.pg_antecipado, 0) + COALESCE(p.pg_no_mes, 0) + COALESCE(p.pg_transcorrido, 0) + COALESCE(pr.pagovl, 0) AS pg_total_oficial
    FROM base b
    LEFT JOIN paids p ON p.advertiser_id = b.advertiser_id AND p.mes_base = b.mes_base
    LEFT JOIN periodicos pr ON pr.advertiser_id = b.advertiser_id AND pr.mes_base = b.mes_base
)
SELECT
    mes_base,
    advertiser_id,
    advertiser_nome,
    divisao_comercial,
    canal,
    pacote,
    tamanho_pacote,
    estado,
    regionalizacao,
    novo_valor,
    up_valor,
    down_valor,
    churn_valor,
    cf_valor,
    sva_valor,
    pg_sva_valor,
    pg_total_oficial,
    pg_total_oficial - pg_sva_valor AS pg_diff_sva_caixa,
    LAG(cf_valor, 1) OVER (
        PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao
        ORDER BY mes_base
    ) AS cf_valor_prev_m,
    LAG(cf_valor, 12) OVER (
        PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao
        ORDER BY mes_base
    ) AS cf_valor_prev_y,
    cf_valor - COALESCE(LAG(cf_valor, 1) OVER (
        PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao
        ORDER BY mes_base
    ), 0) AS cf_valor_mom_delta,
    CASE
        WHEN LAG(cf_valor, 1) OVER (
            PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao
            ORDER BY mes_base
        ) IN (0, NULL) THEN NULL
        ELSE ROUND((cf_valor / LAG(cf_valor, 1) OVER (
            PARTITION BY advertiser_id, advertiser_nome, divisao_comercial, canal, pacote, tamanho_pacote, estado, regionalizacao
            ORDER BY mes_base
        ) - 1) * 100, 2)
    END AS cf_valor_mom_pct
FROM base_pg
ORDER BY mes_base, advertiser_id;
