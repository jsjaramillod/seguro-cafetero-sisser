-- Attribute the change in modeled indemnities to payment frequency and severity.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/15_brasilseg_mg_scenario_decomposition.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_scenario_decomposition_2024;
CREATE VIEW brasilseg_mg_scenario_decomposition_2024 AS
WITH combinations AS (
    -- All four endpoints are expected payments for the same 2024 portfolio. The first year selects frequency
    -- and the second year selects severity.
    SELECT max(total_expected_indemnities_brl)
               FILTER (WHERE frequency_year = 2021 AND mean_payment_year = 2021) AS total_2021_brl,
           max(total_expected_indemnities_brl)
               FILTER (WHERE frequency_year = 2023 AND mean_payment_year = 2021) AS frequency_2023_only_brl,
           max(total_expected_indemnities_brl)
               FILTER (WHERE frequency_year = 2021 AND mean_payment_year = 2023) AS severity_2023_only_brl,
           max(total_expected_indemnities_brl)
               FILTER (WHERE frequency_year = 2023 AND mean_payment_year = 2023) AS total_2023_brl
    FROM brasilseg_mg_frequency_severity_grid_2024
    WHERE frequency_year IN (2021, 2023) AND mean_payment_year IN (2021, 2023)
), orders AS (
    SELECT 'frequency_first' AS method,
           frequency_2023_only_brl - total_2021_brl AS frequency_effect_brl,
           total_2023_brl - frequency_2023_only_brl AS severity_effect_brl
    FROM combinations
    UNION ALL
    SELECT 'severity_first',
           total_2023_brl - severity_2023_only_brl,
           severity_2023_only_brl - total_2021_brl
    FROM combinations
), methods AS (
    SELECT method, frequency_effect_brl, severity_effect_brl FROM orders
    UNION ALL
    -- Split the interaction equally by averaging each factor's contribution across both orders.
    SELECT 'symmetric', avg(frequency_effect_brl), avg(severity_effect_brl) FROM orders
), comparison AS (
    SELECT total_2021_brl, total_2023_brl, total_2023_brl - total_2021_brl AS total_change_brl
    FROM combinations
)
SELECT method, total_2021_brl, total_2023_brl, total_change_brl,
       frequency_effect_brl, severity_effect_brl,
       100.0 * frequency_effect_brl / nullif(total_change_brl, 0) AS frequency_share_of_change_pct,
       100.0 * severity_effect_brl / nullif(total_change_brl, 0) AS severity_share_of_change_pct
FROM methods CROSS JOIN comparison;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_scenario_decomposition_2021_2023.csv
SELECT method, round(total_2021_brl, 2) AS total_2021_brl,
       round(total_2023_brl, 2) AS total_2023_brl, round(total_change_brl, 2) AS total_change_brl,
       round(frequency_effect_brl, 2) AS frequency_effect_brl,
       round(severity_effect_brl, 2) AS severity_effect_brl,
       round(frequency_share_of_change_pct, 4) AS frequency_share_of_change_pct,
       round(severity_share_of_change_pct, 4) AS severity_share_of_change_pct
FROM brasilseg_mg_scenario_decomposition_2024
ORDER BY method <> 'symmetric', method;
