-- Backtest earlier payment experience against later cohorts with observed outcomes.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/16_brasilseg_mg_historical_validation.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_historical_validation;
CREATE VIEW brasilseg_mg_historical_validation AS
WITH cohorts AS (
    SELECT year, count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           sum(indemnity_cents) AS payment_cents
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG'
      AND year BETWEEN 2021 AND 2024
    GROUP BY year
), rates AS (
    SELECT cohorts.*, 1.0 * positive_payments / nullif(reported, 0) AS frequency,
           payment_cents / (100.0 * nullif(positive_payments, 0)) AS mean_brl
    FROM cohorts
), pairs AS (
    -- One row per reference year. Only the subsequent cohort's known outcomes, including explicit zeros,
    -- contribute to the exposure in the error calculation.
    SELECT r.year AS reference_year, e.year AS evaluation_year,
           r.policies AS reference_policies, r.reported AS reference_reported, r.positive_payments AS reference_positive_payments,
           e.policies AS evaluation_policies, e.reported AS evaluation_reported, e.positive_payments AS evaluation_positive_payments,
           100.0 * e.reported / e.policies AS evaluation_completeness_pct,
           100.0 * r.frequency AS historical_frequency_pct, 100.0 * e.frequency AS evaluation_frequency_pct,
           r.mean_brl AS reference_mean_brl, e.mean_brl AS evaluation_mean_brl,
           r.frequency * e.reported AS estimated_positive_payments,
           -- Frequency times severity equals reference payments divided by the number of known outcomes.
           e.reported * r.payment_cents / (100.0 * nullif(r.reported, 0)) AS estimated_payment_brl,
           e.payment_cents / 100.0 AS observed_payment_brl
    FROM rates r JOIN rates e ON r.year < e.year
    WHERE e.reported > 0
)
SELECT pairs.*, historical_frequency_pct - evaluation_frequency_pct AS frequency_error_pp,
       reference_mean_brl - evaluation_mean_brl AS severity_error_brl,
       estimated_payment_brl - observed_payment_brl AS total_error_brl,
       100.0 * (estimated_payment_brl - observed_payment_brl) / nullif(observed_payment_brl, 0) AS total_error_pct,
       -- Symmetric attribution of the monetary error on evaluated policies.
       (estimated_positive_payments - evaluation_positive_payments) * (reference_mean_brl + evaluation_mean_brl) / 2.0 AS frequency_contribution_brl,
       (reference_mean_brl - evaluation_mean_brl) * (estimated_positive_payments + evaluation_positive_payments) / 2.0 AS severity_contribution_brl
FROM pairs;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_historical_validation.csv
SELECT reference_year, evaluation_year, reference_policies, reference_reported, reference_positive_payments,
       evaluation_policies, evaluation_reported, evaluation_positive_payments, round(evaluation_completeness_pct, 4) AS evaluation_completeness_pct,
       round(historical_frequency_pct, 4) AS historical_frequency_pct, round(evaluation_frequency_pct, 4) AS evaluation_frequency_pct,
       round(frequency_error_pp, 4) AS frequency_error_pp,
       round(reference_mean_brl, 2) AS reference_mean_brl, round(evaluation_mean_brl, 2) AS evaluation_mean_brl,
       round(severity_error_brl, 2) AS severity_error_brl, round(estimated_positive_payments, 4) AS estimated_positive_payments,
       round(estimated_payment_brl, 2) AS estimated_payment_brl, round(observed_payment_brl, 2) AS observed_payment_brl,
       round(total_error_brl, 2) AS total_error_brl, round(total_error_pct, 4) AS total_error_pct,
       round(frequency_contribution_brl, 2) AS frequency_contribution_brl, round(severity_contribution_brl, 2) AS severity_contribution_brl
FROM brasilseg_mg_historical_validation
ORDER BY evaluation_year, reference_year;
