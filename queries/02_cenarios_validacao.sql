-- Consultas de validacao por cenario (para estudar a logica passo a passo)

-- 1) Novo, Upgrade, Downgrade, Churn no gold
SELECT
  mes_base,
  advertiser_id,
  classificacao,
  classificacao_churn,
  faturado_mes,
  delta,
  status_ts
FROM mock.re_gold_receita_unificado_air
ORDER BY advertiser_id, mes_base;

-- 2) SVA faturado x SVA pago
SELECT
  advertiser_id,
  mes_base,
  faturado_mes_bairro_vip,
  faturado_mes_topo_fixo,
  pago_mes_bairro,
  pago_mes_topo,
  (COALESCE(faturado_mes_bairro_vip, 0) + COALESCE(faturado_mes_topo_fixo, 0)) AS sva_faturado,
  (COALESCE(pago_mes_bairro, 0) + COALESCE(pago_mes_topo, 0)) AS sva_pago
FROM mock.re_gold_receita_unificado_air
ORDER BY advertiser_id, mes_base;

-- 3) Pagamentos oficiais por componente
SELECT
  advertiser_id,
  mes_pago,
  antecipado,
  no_mes,
  transcorrido,
  (COALESCE(antecipado, 0) + COALESCE(no_mes, 0) + COALESCE(transcorrido, 0)) AS pg_oficial_sem_periodico
FROM mock.re_silver_receita_cb_paids_air
ORDER BY advertiser_id, mes_pago;

-- 4) Periodicos (impacta pg_total_oficial)
SELECT
  id_conta_olx AS advertiser_id,
  competencia,
  status_recorrente,
  mes_churn,
  valor_mensal
FROM mock.re_silver_planos_periodicos_cb
ORDER BY id_conta_olx, competencia;
