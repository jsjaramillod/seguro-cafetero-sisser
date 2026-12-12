-- Decompose Brasilseg's frequency change across property states.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/08_brasilseg_by_state.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_state_decomposition_2021_2024;
CREATE VIEW brasilseg_state_decomposition_2021_2024 AS
WITH counts AS (
    -- Include every state with exposure in either endpoint year. COUNT includes explicit zeros and excludes
    -- missing amounts.
    SELECT state_code,
           count(*) FILTER (WHERE year = 2021) AS policies_2021,
           count(indemnity_cents) FILTER (WHERE year = 2021) AS reported_2021,
           count(*) FILTER (WHERE year = 2021 AND indemnity_cents > 0) AS positive_payments_2021,
           count(*) FILTER (WHERE year = 2024) AS policies_2024,
           count(indemnity_cents) FILTER (WHERE year = 2024) AS reported_2024,
           count(*) FILTER (WHERE year = 2024 AND indemnity_cents > 0) AS positive_payments_2024
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND year IN (2021, 2024)
    GROUP BY state_code
), totals AS (
    SELECT counts.*,
           sum(reported_2021) OVER () AS total_reported_2021,
           sum(reported_2024) OVER () AS total_reported_2024
    FROM counts
), rates AS (
    -- Use all Brasilseg policies with known outcomes in each year for weights. State rates require at least one
    -- reported outcome.
    SELECT totals.*,
           1.0 * reported_2021 / total_reported_2021 AS w21,
           1.0 * reported_2024 / total_reported_2024 AS w24,
           100.0 * positive_payments_2021 / nullif(reported_2021, 0) AS f21,
           100.0 * positive_payments_2024 / nullif(reported_2024, 0) AS f24,
           100.0 * positive_payments_2024 / total_reported_2024
             - 100.0 * positive_payments_2021 / total_reported_2021 AS observed_change_pp,
           CASE WHEN reported_2021 > 0 AND reported_2024 > 0 THEN 'both'
                WHEN reported_2021 > 0 THEN 'only_2021'
                WHEN reported_2024 > 0 THEN 'only_2024'
                ELSE 'neither' END AS years_with_amounts
    FROM totals
), contributions AS (
    -- Use separate frequency and mix components when both rates exist. Show net entry and exit contributions
    -- separately. Average the two orders for the symmetric estimates.
    SELECT rates.*,
           CASE WHEN years_with_amounts = 'both' THEN w21 * (f24 - f21) END AS frequency_effect_pp,
           CASE WHEN years_with_amounts = 'both' THEN (w24 - w21) * f24 END AS mix_effect_pp,
           CASE WHEN years_with_amounts IN ('only_2021', 'only_2024')
                THEN observed_change_pp ELSE 0.0 END AS entry_exit_pp,
           CASE WHEN years_with_amounts = 'both'
                THEN (w21 + w24) / 2.0 * (f24 - f21) END AS symmetric_frequency_effect_pp,
           CASE WHEN years_with_amounts = 'both'
                THEN (w24 - w21) * (f21 + f24) / 2.0 END AS symmetric_mix_effect_pp
    FROM rates
)
SELECT 'state' AS level, state_code, years_with_amounts,
       policies_2021, reported_2021, positive_payments_2021, policies_2024, reported_2024, positive_payments_2024,
       100.0 * w21 AS weight_2021_pct, 100.0 * w24 AS weight_2024_pct,
       f21 AS frequency_2021_pct, f24 AS frequency_2024_pct,
       mix_effect_pp, frequency_effect_pp, entry_exit_pp, observed_change_pp,
       symmetric_mix_effect_pp, symmetric_frequency_effect_pp
FROM contributions
UNION ALL
-- Recalculate Brasilseg's change from counts and compare it with the sum of state contributions, including
-- states with one observed rate.
SELECT 'insurer', 'BRASILSEG TOTAL', NULL,
       sum(policies_2021), sum(reported_2021), sum(positive_payments_2021),
       sum(policies_2024), sum(reported_2024), sum(positive_payments_2024),
       sum(w21) * 100.0, sum(w24) * 100.0,
       100.0 * sum(positive_payments_2021) / sum(reported_2021),
       100.0 * sum(positive_payments_2024) / sum(reported_2024),
       sum(mix_effect_pp), sum(frequency_effect_pp), sum(entry_exit_pp),
       100.0 * sum(positive_payments_2024) / sum(reported_2024)
         - 100.0 * sum(positive_payments_2021) / sum(reported_2021),
       sum(symmetric_mix_effect_pp), sum(symmetric_frequency_effect_pp)
FROM contributions;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_state_decomposition_2021_2024.csv
SELECT level, state_code, years_with_amounts,
       policies_2021, reported_2021, positive_payments_2021, policies_2024, reported_2024, positive_payments_2024,
       round(weight_2021_pct, 4) AS weight_2021_pct, round(weight_2024_pct, 4) AS weight_2024_pct,
       round(frequency_2021_pct, 4) AS frequency_2021_pct,
       round(frequency_2024_pct, 4) AS frequency_2024_pct,
       round(mix_effect_pp, 4) AS mix_effect_pp,
       round(frequency_effect_pp, 4) AS frequency_effect_pp,
       round(entry_exit_pp, 4) AS entry_exit_pp,
       round(observed_change_pp, 4) AS observed_change_pp,
       round(symmetric_mix_effect_pp, 4) AS symmetric_mix_effect_pp,
       round(symmetric_frequency_effect_pp, 4) AS symmetric_frequency_effect_pp
FROM brasilseg_state_decomposition_2021_2024
ORDER BY level = 'insurer', state_code;
