-- Backtest across underwriting cohorts using aggregate reported payments on policies with observed outcomes.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/05_temporal_validation.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS coffee_temporal_validation;
CREATE VIEW coffee_temporal_validation AS
WITH by_state AS (
    SELECT year, state_code, count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           sum(indemnity_cents) AS payment_cents,
           sum(sum_insured_cents) FILTER (WHERE indemnity_cents IS NOT NULL) AS reported_sum_insured_cents,
           sum(sum_insured_cents) FILTER (WHERE indemnity_cents > 0) AS positive_sum_insured_cents
    FROM coffee_policies
    WHERE year BETWEEN 2021 AND 2024
    GROUP BY year, state_code
), by_year AS (
    SELECT year, 'BRAZIL' AS state_code, sum(policies) AS policies, sum(reported) AS reported,
           sum(positive_payments) AS positive_payments, sum(payment_cents) AS payment_cents,
           sum(reported_sum_insured_cents) AS reported_sum_insured_cents,
           sum(positive_sum_insured_cents) AS positive_sum_insured_cents
    FROM by_state GROUP BY year
), fit AS (
    -- For test year t, fit both methods on national data from 2021 through t-1 and apply them nationally and by
    -- state.
    SELECT validation_sample.year, min(hist.year) AS first_training_year, max(hist.year) AS last_training_year,
           sum(hist.reported) AS training_reported,
           1.0 * sum(hist.payment_cents) / nullif(sum(hist.reported), 0) AS fixed_cents,
           1.0 * sum(hist.positive_payments) / nullif(sum(hist.reported), 0) AS q,
           1.0 * sum(hist.payment_cents) / nullif(sum(hist.positive_sum_insured_cents), 0) AS r
    FROM by_year AS validation_sample JOIN by_year AS hist ON hist.year < validation_sample.year
    GROUP BY validation_sample.year
), areas AS (
    SELECT * FROM by_state UNION ALL SELECT * FROM by_year
), comparison AS (
    -- Evaluate only policies with observed outcomes. Without labels, keep the matching estimate NULL.
    SELECT z.*, a.first_training_year, a.last_training_year, a.training_reported, a.q, a.r, a.fixed_cents,
           CASE WHEN z.reported > 0 THEN a.fixed_cents * z.reported END AS fixed_estimate_cents,
           a.q * a.r * z.reported_sum_insured_cents AS insured_amount_estimate_cents
    FROM areas z JOIN fit a ON a.year = z.year
)
SELECT year, state_code, first_training_year, last_training_year, training_reported,
       policies, reported, positive_payments, 100.0 * reported / policies AS reporting_pct,
       fixed_cents / 100.0 AS fitted_fixed_brl_per_policy,
       q AS fitted_frequency, r AS fitted_severity_to_sum_insured,
       1.0 * positive_payments / nullif(reported, 0) AS observed_frequency,
       1.0 * payment_cents / nullif(positive_sum_insured_cents, 0) AS observed_severity_to_sum_insured,
       payment_cents / 100.0 AS observed_brl, fixed_estimate_cents / 100.0 AS fixed_estimate_brl,
       insured_amount_estimate_cents / 100.0 AS insured_amount_estimate_brl,
       (fixed_estimate_cents - payment_cents) / 100.0 AS fixed_error_brl,
       (insured_amount_estimate_cents - payment_cents) / 100.0 AS insured_amount_error_brl,
       100.0 * (fixed_estimate_cents - payment_cents) / nullif(payment_cents, 0) AS fixed_error_pct,
       100.0 * (insured_amount_estimate_cents - payment_cents) / nullif(payment_cents, 0) AS insured_amount_error_pct
FROM comparison;
COMMIT;

.headers on
.mode csv
.once results/coffee_temporal_validation.csv
SELECT year, state_code, first_training_year, last_training_year, training_reported, policies, reported, positive_payments,
       round(reporting_pct, 2) AS reporting_pct,
       round(100 * fitted_frequency, 2) AS fitted_frequency_pct,
       round(100 * observed_frequency, 2) AS observed_frequency_pct,
       round(100 * fitted_severity_to_sum_insured, 2) AS fitted_severity_pct_of_sum_insured,
       round(100 * observed_severity_to_sum_insured, 2) AS observed_severity_pct_of_sum_insured,
       round(observed_brl, 2) AS observed_brl,
       round(fixed_estimate_brl, 2) AS fixed_estimate_brl, round(insured_amount_estimate_brl, 2) AS insured_amount_estimate_brl,
       round(fixed_error_brl, 2) AS fixed_error_brl, round(insured_amount_error_brl, 2) AS insured_amount_error_brl,
       round(fixed_error_pct, 2) AS fixed_error_pct, round(insured_amount_error_pct, 2) AS insured_amount_error_pct
FROM coffee_temporal_validation
ORDER BY state_code <> 'BRAZIL', year, state_code;
