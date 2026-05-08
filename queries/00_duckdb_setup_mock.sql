-- Setup local para estudo com DuckDB
-- Uso sugerido: duckdb waterfall_lab.duckdb -init queries/00_duckdb_setup_mock.sql

INSTALL httpfs;
LOAD httpfs;

CREATE SCHEMA IF NOT EXISTS mock;

CREATE OR REPLACE VIEW mock.re_gold_receita_unificado_air AS
SELECT *
FROM read_csv_auto('bases_referencia_mock/re_gold_receita_unificado_air_mock.csv', header = true);

CREATE OR REPLACE VIEW mock.re_silver_planos_periodicos_cb AS
SELECT *
FROM read_csv_auto('bases_referencia_mock/re_silver_planos_periodicos_cb_mock.csv', header = true);

CREATE OR REPLACE VIEW mock.re_silver_receita_cb_paids_air AS
SELECT *
FROM read_csv_auto('bases_referencia_mock/re_silver_receita_cb_paids_air_mock.csv', header = true);

-- Sanity checks
SELECT 'gold' AS tabela, COUNT(*) AS linhas FROM mock.re_gold_receita_unificado_air
UNION ALL
SELECT 'periodicos' AS tabela, COUNT(*) AS linhas FROM mock.re_silver_planos_periodicos_cb
UNION ALL
SELECT 'paids' AS tabela, COUNT(*) AS linhas FROM mock.re_silver_receita_cb_paids_air;
