-- Decompose Brasilseg's Minas Gerais payment frequency change by municipality.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/09_brasilseg_mg_by_municipality.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_by_municipality_2021_2024;
CREATE VIEW brasilseg_mg_by_municipality_2021_2024 AS
WITH portfolio AS (
    SELECT year, municipality_code, municipality, indemnity_cents
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG'
      AND year IN (2021, 2024)
), names AS (
    -- Group by property municipality code and display all recorded names with the most frequent first. This
    -- keeps spelling variants together.
    SELECT municipality_code, group_concat(municipality, ' / ') AS sisser_names
    FROM (
        SELECT municipality_code, municipality, count(*) AS occurrences
        FROM portfolio
        GROUP BY municipality_code, municipality
        ORDER BY municipality_code, occurrences DESC, municipality
    )
    GROUP BY municipality_code
), counts AS (
    SELECT municipality_code,
           count(*) FILTER (WHERE year = 2021) AS policies_2021,
           count(indemnity_cents) FILTER (WHERE year = 2021) AS reported_2021,
           count(*) FILTER (WHERE year = 2021 AND indemnity_cents > 0) AS positive_payments_2021,
           count(*) FILTER (WHERE year = 2024) AS policies_2024,
           count(indemnity_cents) FILTER (WHERE year = 2024) AS reported_2024,
           count(*) FILTER (WHERE year = 2024 AND indemnity_cents > 0) AS positive_payments_2024
    FROM portfolio
    GROUP BY municipality_code
), totals AS (
    -- Include every policy with a known outcome in the statewide denominators, including records without a
    -- code.
    SELECT counts.*,
           sum(reported_2021) OVER () AS total_2021,
           sum(reported_2024) OVER () AS total_2024
    FROM counts
), rates AS (
    SELECT totals.*,
           1.0 * reported_2021 / total_2021 AS w21, 1.0 * reported_2024 / total_2024 AS w24,
           100.0 * positive_payments_2021 / nullif(reported_2021, 0) AS f21,
           100.0 * positive_payments_2024 / nullif(reported_2024, 0) AS f24,
           100.0 * positive_payments_2024 / total_2024 - 100.0 * positive_payments_2021 / total_2021 AS change_pp,
           CASE WHEN reported_2021 > 0 AND reported_2024 > 0 THEN 'both'
                WHEN reported_2021 > 0 THEN 'only_2021'
                WHEN reported_2024 > 0 THEN 'only_2024'
                ELSE 'neither' END AS years_with_amounts
    FROM totals
), contributions AS (
    -- For municipalities with both rates, first change frequencies at 2021 weights. Show municipalities with
    -- missing rates separately.
    SELECT rates.*,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'both'
                THEN w21 * (f24 - f21) END AS frequency_effect_pp,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'both'
                THEN (w24 - w21) * f24 END AS mix_effect_pp,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'only_2024'
                THEN change_pp ELSE 0.0 END AS entry_pp,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'only_2021'
                THEN change_pp ELSE 0.0 END AS exit_pp,
           CASE WHEN municipality_code IS NULL THEN change_pp ELSE 0.0 END AS missing_code_pp,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'both'
                THEN (w21 + w24) / 2.0 * (f24 - f21) END AS symmetric_frequency_effect_pp,
           CASE WHEN municipality_code IS NOT NULL AND years_with_amounts = 'both'
                THEN (w24 - w21) * (f24 + f21) / 2.0 END AS symmetric_mix_effect_pp
    FROM rates
)
SELECT CASE WHEN a.municipality_code IS NULL THEN 'missing_code' ELSE 'municipality' END AS level,
       a.municipality_code, n.sisser_names, a.years_with_amounts,
       policies_2021, reported_2021, positive_payments_2021, policies_2024, reported_2024, positive_payments_2024,
       100.0 * w21 AS weight_2021_pct, 100.0 * w24 AS weight_2024_pct,
       f21 AS frequency_2021_pct, f24 AS frequency_2024_pct,
       frequency_effect_pp, mix_effect_pp, entry_pp, exit_pp, missing_code_pp,
       change_pp AS observed_change_pp, symmetric_frequency_effect_pp, symmetric_mix_effect_pp
FROM contributions a JOIN names n ON n.municipality_code IS a.municipality_code
UNION ALL
-- Independently recalculate the state change from policy counts.
SELECT 'state', NULL, 'MINAS GERAIS TOTAL', NULL,
       sum(policies_2021), sum(reported_2021), sum(positive_payments_2021),
       sum(policies_2024), sum(reported_2024), sum(positive_payments_2024),
       sum(w21) * 100.0, sum(w24) * 100.0,
       100.0 * sum(positive_payments_2021) / sum(reported_2021),
       100.0 * sum(positive_payments_2024) / sum(reported_2024),
       sum(frequency_effect_pp), sum(mix_effect_pp), sum(entry_pp), sum(exit_pp), sum(missing_code_pp),
       100.0 * sum(positive_payments_2024) / sum(reported_2024)
         - 100.0 * sum(positive_payments_2021) / sum(reported_2021),
       sum(symmetric_frequency_effect_pp), sum(symmetric_mix_effect_pp)
FROM contributions;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_by_municipality_2021_2024.csv
SELECT level, municipality_code, sisser_names, years_with_amounts,
       policies_2021, reported_2021, positive_payments_2021, policies_2024, reported_2024, positive_payments_2024,
       round(weight_2021_pct, 4) AS weight_2021_pct, round(weight_2024_pct, 4) AS weight_2024_pct,
       round(frequency_2021_pct, 4) AS frequency_2021_pct,
       round(frequency_2024_pct, 4) AS frequency_2024_pct,
       round(frequency_effect_pp, 4) AS frequency_effect_pp,
       round(mix_effect_pp, 4) AS mix_effect_pp,
       round(entry_pp, 4) AS entry_pp, round(exit_pp, 4) AS exit_pp,
       round(missing_code_pp, 4) AS missing_code_pp, round(observed_change_pp, 4) AS observed_change_pp,
       round(symmetric_frequency_effect_pp, 4) AS symmetric_frequency_effect_pp,
       round(symmetric_mix_effect_pp, 4) AS symmetric_mix_effect_pp
FROM brasilseg_mg_by_municipality_2021_2024
ORDER BY level = 'state', level = 'missing_code', observed_change_pp, municipality_code;
