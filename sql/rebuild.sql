-- From the project root run: sqlite3 data/derived/coffee.sqlite < sql/rebuild.sql
.bail on
.read sql/00_load_coffee.sql
.read sql/01_coffee_2024.sql
.read sql/02_indemnity_data_quality.sql
.read sql/03_missing_payments_by_insurer.sql
.read sql/04_pure_premium_2024.sql
.read sql/05_temporal_validation.sql
.read sql/06_insurer_mix.sql
.read sql/07_frequency_decomposition.sql
.read sql/08_brasilseg_by_state.sql
.read sql/09_brasilseg_mg_by_municipality.sql
.read sql/10_brasilseg_mg_missing_payment_sensitivity.sql
.read sql/11_brasilseg_mg_pure_premium_2024.sql
.read sql/12_brasilseg_mg_claims_to_premiums_threshold.sql
.read sql/13_brasilseg_mg_historical_benchmarks.sql
.read sql/14_brasilseg_mg_frequency_severity_grid.sql
.read sql/15_brasilseg_mg_scenario_decomposition.sql
.read sql/16_brasilseg_mg_historical_validation.sql
.read sql/17_brasilseg_mg_frequency_rules.sql
.read sql/18_brasilseg_mg_premium_by_rule.sql

-- Example pure premium using a 10% payment frequency and a BRL 100,000 mean payment.
.parameter set :frequency_pct 10
.parameter set :mean_payment_brl 100000
.headers on
.mode csv
.once results/brasilseg_mg_pure_premium_calculator_2024.csv
.read sql/19_brasilseg_mg_pure_premium_calculator.sql
.parameter unset :frequency_pct
.parameter unset :mean_payment_brl

-- Commercial premium under the reference risk scenario and illustrative loads.
.parameter set :expenses_pct 15
.parameter set :commissions_pct 10
.parameter set :margin_pct 5
.headers on
.mode csv
.once results/brasilseg_mg_commercial_premium_2024.csv
.read sql/20_brasilseg_mg_commercial_premium.sql
.parameter unset :expenses_pct
.parameter unset :commissions_pct
.parameter unset :margin_pct

-- Compare four scenarios with the recorded premium using 15% expenses, 10% commissions and a 5% target margin.
.parameter set :expenses_pct 15
.parameter set :commissions_pct 10
.parameter set :margin_pct 5
.headers on
.mode csv
.once results/brasilseg_mg_margin_at_recorded_premium_2024.csv
.read sql/21_brasilseg_mg_margin_at_recorded_premium.sql
.parameter unset :expenses_pct
.parameter unset :commissions_pct
.parameter unset :margin_pct

-- Reconcile municipal headroom at the default loads with the statewide total.
.parameter unset :municipality_code
.headers on
.mode csv
.once results/brasilseg_mg_municipal_margins_2024.csv
.read sql/22_brasilseg_mg_municipal_margins.sql

-- For Campos Gerais, export maximum payment counts and mean payments that preserve the 5% margin.
.parameter unset :mean_payment_brl
.parameter set :show_limits 0
.headers on
.mode csv
.once results/campos_gerais_missing_payment_threshold_2024.csv
.read sql/23_campos_gerais_missing_payment_threshold_2024.sql
.parameter set :show_limits 1
.once results/campos_gerais_max_mean_payment_by_count_2024.csv
.read sql/23_campos_gerais_missing_payment_threshold_2024.sql
.parameter unset :show_limits

-- Export the historical pricing reference at the default illustrative loads.
.parameter unset :frequency_pct
.parameter unset :mean_payment_brl
.parameter unset :expenses_pct
.parameter unset :commissions_pct
.parameter unset :margin_pct
.headers on
.mode csv
.once results/pricing_reference_2024.csv
.read sql/24_pricing_calculator.sql

-- Link each proposal to the latest municipal coffee indicators released before its proposal date.
.read sql/25_economic_coverage.sql

-- Compare recorded premiums after federal support with municipal gross output on the insured area.
.read sql/26_coffee_premium_burden.sql

-- Prepare the proposal-date predictors and payment labels. Fit the optional ML models separately in Python.
.read sql/27_payment_frequency_features.sql

-- Load the published Minas Gerais totals for comparing municipal and state coffee unit values.
.read sql/29_minas_gerais_coffee_values.sql
