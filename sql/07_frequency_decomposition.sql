-- Separate changes in insurer mix from changes in payment frequency.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/07_frequency_decomposition.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS frequency_decomposition_2021_2024;
CREATE VIEW frequency_decomposition_2021_2024 AS
WITH endpoints AS (
    -- Reuse the insurer panel. Weights are fractions that sum to one each year. Frequencies are percentages.
    SELECT year, insurer, reported, positive_payments, payment_frequency_pct,
           1.0 * reported / sum(reported) OVER (PARTITION BY year) AS weight
    FROM insurer_payment_frequency_2021_2024
    WHERE in_panel = 1 AND year IN (2021, 2024)
), pairs AS (
    SELECT a.insurer,
           a.reported AS reported_2021, b.reported AS reported_2024,
           a.positive_payments AS positive_payments_2021, b.positive_payments AS positive_payments_2024,
           a.weight AS w21, b.weight AS w24,
           a.payment_frequency_pct AS f21, b.payment_frequency_pct AS f24
    FROM endpoints a JOIN endpoints b ON a.insurer = b.insurer
    WHERE a.year = 2021 AND b.year = 2024
), contributions AS (
    -- First change frequencies using 2021 weights, then change weights using 2024 frequencies. Report
    -- contributions in percentage points.
    SELECT pairs.*,
           w21 * (f24 - f21) AS frequency_effect_pp,
           (w24 - w21) * f24 AS weight_effect_pp,
           w24 * f24 - w21 * f21 AS observed_change_pp,
           -- The symmetric calculation averages both replacement orders.
           (w21 + w24) / 2.0 * (f24 - f21) AS symmetric_frequency_effect_pp,
           (w24 - w21) * (f21 + f24) / 2.0 AS symmetric_weight_effect_pp
    FROM pairs
)
SELECT 'insurer' AS level, insurer, reported_2021, positive_payments_2021,
       reported_2024, positive_payments_2024,
       100.0 * w21 AS weight_2021_pct, 100.0 * w24 AS weight_2024_pct,
       f21 AS frequency_2021_pct, f24 AS frequency_2024_pct,
       weight_effect_pp, frequency_effect_pp, observed_change_pp,
       symmetric_weight_effect_pp, symmetric_frequency_effect_pp
FROM contributions
UNION ALL
-- Recalculate the total panel change from underlying counts to reconcile the insurer contributions.
SELECT 'panel', 'PANEL TOTAL', sum(reported_2021), sum(positive_payments_2021),
       sum(reported_2024), sum(positive_payments_2024),
       100.0 * sum(w21), 100.0 * sum(w24),
       100.0 * sum(positive_payments_2021) / sum(reported_2021),
       100.0 * sum(positive_payments_2024) / sum(reported_2024),
       sum(weight_effect_pp), sum(frequency_effect_pp),
       100.0 * sum(positive_payments_2024) / sum(reported_2024)
         - 100.0 * sum(positive_payments_2021) / sum(reported_2021),
       sum(symmetric_weight_effect_pp), sum(symmetric_frequency_effect_pp)
FROM contributions;
COMMIT;

.headers on
.mode csv
.once results/frequency_decomposition_2021_2024.csv
SELECT level, insurer, reported_2021, positive_payments_2021, reported_2024, positive_payments_2024,
       round(weight_2021_pct, 4) AS weight_2021_pct, round(weight_2024_pct, 4) AS weight_2024_pct,
       round(frequency_2021_pct, 4) AS frequency_2021_pct,
       round(frequency_2024_pct, 4) AS frequency_2024_pct,
       round(weight_effect_pp, 4) AS weight_effect_pp,
       round(frequency_effect_pp, 4) AS frequency_effect_pp,
       round(observed_change_pp, 4) AS observed_change_pp,
       round(symmetric_weight_effect_pp, 4) AS symmetric_weight_effect_pp,
       round(symmetric_frequency_effect_pp, 4) AS symmetric_frequency_effect_pp
FROM frequency_decomposition_2021_2024
ORDER BY level = 'panel', observed_change_pp, insurer;
