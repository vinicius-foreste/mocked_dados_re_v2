# Guia Detalhado - Waterfall Faturado + Pago (Lab de Fim de Semana)

## 1) Objetivo do pacote
Este laboratório foi montado para você estudar a lógica da query waterfall de ponta a ponta, reproduzir os cálculos com dados controlados e depois montar no Tableau.

O pacote inclui:
- query real de referência (versão completa): `queries/tableau_waterfall_pivot - ajuste.sql`
- bases mock com colunas espelhadas da fonte
- query resumida de treino, mantendo os pontos críticos de negócio
- consultas de validação por cenário

## 2) Estrutura do laboratório
- `bases_referencia_mock/re_gold_receita_unificado_air_mock.csv`
- `bases_referencia_mock/re_silver_planos_periodicos_cb_mock.csv`
- `bases_referencia_mock/re_silver_receita_cb_paids_air_mock.csv`
- `queries/00_duckdb_setup_mock.sql`
- `queries/01_waterfall_mock_resumida.sql`
- `queries/02_cenarios_validacao.sql`
- `queries/tableau_waterfall_pivot - ajuste.sql`

## 3) Cenários cobertos (todos com valor mock)
1. Novo
2. Upgrade
3. Downgrade
4. Churn
5. Migração de canal (Field -> Inside)
6. SVA (faturado e pago)
7. Pagamentos oficiais (antecipado, no mês, transcorrido)
8. Pagamentos periódicos (com novo e churn)
9. Diferença entre caixa recebido e valor alocado

## 4) Mapeamento das fontes
### 4.1 Gold (`re_gold_receita_unificado_air`)
Base de faturamento e classificação principal:
- carteira/faturamento: `faturado_mes`, `delta`, `classificacao`, `classificacao_churn`
- status de pagamento por item: `status_ts`
- SVA: `faturado_mes_bairro_vip`, `faturado_mes_topo_fixo`, `pago_mes_bairro`, `pago_mes_topo`
- dimensões: `advertiser_id`, `dono_conta`, `advertiser_industry`, `canal_conta`, `estado`, `municipio`, `tamanho`, `pacote`

### 4.2 Paids (`re_silver_receita_cb_paids_air`)
Base de recebimentos oficiais:
- `antecipado`, `no_mes`, `transcorrido`
- chave temporal: `mes_pago`
- chave de conta: `advertiser_id`

### 4.3 Periódicos (`re_silver_planos_periodicos_cb`)
Base complementar de contratos recorrentes:
- valor: `valor_mensal`
- evento: `status_recorrente` e `mes_churn`
- chave de conta: `id_conta_olx`

## 5) Lógica de negócio (resumo operacional)
### 5.1 Blocos do waterfall faturado
1. Carteira Inicial (CI)
2. Novo
3. Upgrade
4. Downgrade
5. Churn
6. Carteira Final (CF)

Relação principal:
\[
CF = CI + Novo + Upgrade + Downgrade + Churn
\]

Observação: `Downgrade` e `Churn` tendem a ser negativos na visão líquida.

### 5.2 Blocos pagos
Você trabalha com duas lentes de pagamento:
1. Pagamento alocado ao pipeline do mês (`pg_cf_valor` no modelo completo)
2. Caixa oficialmente recebido no mês (`pg_total_oficial`)

Diferença-chave:
\[
pg\_diff = pg\_total\_oficial - pg\_cf\_valor
\]

Interpretação de `pg_diff`:
- positivo: entrou mais caixa do que foi alocado para o faturado daquele mês
- negativo: alocação no mês maior do que o caixa reconhecido no mesmo recorte

### 5.3 Por que `pg_sva_valor` pode ser muito menor que `pg_total_oficial`
`pg_sva_valor` representa apenas o subconjunto de pagamentos SVA (bairro + topo).

\[
pg\_sva\_valor = pago\_mes\_bairro + pago\_mes\_topo
\]

`pg_total_oficial` inclui todo o caixa oficial (não só SVA):
\[
pg\_total\_oficial = antecipado + no\_mes + transcorrido + periodicos
\]

Portanto, não é esperado que esses dois números sejam próximos.

### 5.4 Segmentação por divisão comercial
A query segmenta por `advertiser_industry`:
- `Real Estate` -> `RE`
- contém `Broker` -> `Broker`
- contém `Develop` -> `Development`
- demais -> `Outros`

## 6) Como reproduzir sozinho
## 6.1 Rodar local com DuckDB (rápido para treino)
No diretório `weekend_waterfall_lab`:
1. rode o setup `queries/00_duckdb_setup_mock.sql`
2. valide cenários com `queries/02_cenarios_validacao.sql`
3. execute a query de treino `queries/01_waterfall_mock_resumida.sql`

## 6.2 Levar para Tableau
1. Conecte Tableau ao banco local (ou camada SQL que você preferir).
2. Use `Custom SQL` com `queries/01_waterfall_mock_resumida.sql`.
3. Coloque `mes_base` em colunas como data discreta.
4. Monte medidas para cada bloco (novo, up, down, churn, cf).
5. Crie cartões auxiliares para:
- `pg_total_oficial`
- `pg_sva_valor`
- `pg_diff_sva_caixa`

## 6.3 Checklist de conferência
1. `CF` segue a identidade do waterfall no recorte escolhido.
2. `pg_total_oficial` bate com paids + periódicos.
3. `pg_sva_valor` bate com `pago_mes_bairro + pago_mes_topo`.
4. `MoM` muda quando há mudança de mês no mesmo particionamento.
5. Segmentação por `divisao_comercial` separa RE/Broker/Development.

## 7) Como gerar seus próprios valores mock
Estratégia recomendada:
1. Escolha 3-5 anunciantes com perfis diferentes.
2. Gere uma linha por mês por anunciante no gold.
3. Defina explicitamente eventos por mês:
- mês 1: Novo
- mês 2: Upgrade
- mês 3: Downgrade ou Churn
4. Preencha SVA em parte dos anunciantes (não em todos).
5. Em paids, distribua `antecipado/no_mes/transcorrido` de forma diferente da alocação do pipeline para criar `pg_diff` realista.
6. Em periódicos, adicione pelo menos 1 conta nova e 1 churn para validar impacto paralelo.

Dica prática:
- sempre comece por uma planilha com colunas: `advertiser_id`, `mes_base`, `evento`, `valor`, `valor_pago`, `sva_pago`.
- depois expanda para os campos da fonte.

## 8) Diferença entre query real e query de treino
- query real (`tableau_waterfall_pivot - ajuste.sql`): completa, com alta granularidade e muitas colunas derivadas (inclui ampla cobertura MoM/YoY e detalhes operacionais).
- query de treino (`01_waterfall_mock_resumida.sql`): compacta para aprendizado rápido, mantendo os pontos-chave de negócio e reconciliação de pagamentos.

## 9) Próxima evolução sugerida
Se você quiser elevar o treino para nível produção, o próximo passo é criar uma versão intermediária:
1. reutilizando 100% da modelagem de CTEs da query real
2. trocando apenas os schemas reais por `mock.*`
3. adicionando testes de reconciliação por mês/advertiser
