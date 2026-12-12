-- Compare prior-year and pooled historical frequencies out of sample.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/17_brasilseg_mg_frequency_rules.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_frequency_rules;
CREATE VIEW brasilseg_mg_frequency_rules AS
WITH cohorts AS (
    SELECT year, count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           sum(indemnity_cents) AS payment_cents
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG'
      AND year BETWEEN 2021 AND 2024
    GROUP BY year
), fit AS (
    -- Both training windows end in the year before the evaluation cohort.
    SELECT cohorts.*,
           sum(reported) OVER prior_year AS prior_year_reported,
           sum(positive_payments) OVER prior_year AS prior_year_positive_payments,
           sum(reported) OVER historical AS pooled_reported,
           sum(positive_payments) OVER historical AS pooled_positive_payments,
           sum(payment_cents) OVER historical AS pooled_payments_cents
    FROM cohorts
    WINDOW prior_year  AS (ORDER BY year RANGE BETWEEN 1 PRECEDING AND 1 PRECEDING),
           historical AS (ORDER BY year RANGE BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)
), rules(rule) AS (
    VALUES ('last_year'), ('pooled_history')
), samples AS (
    SELECT year AS evaluation_year, rule, policies, reported, positive_payments, payment_cents,
           CASE rule WHEN 'last_year' THEN prior_year_reported ELSE pooled_reported END AS training_reported,
           CASE rule WHEN 'last_year' THEN prior_year_positive_payments ELSE pooled_positive_payments END AS training_positive_payments,
           -- Both rules use the same pooled severity, weighted by the count of positive payments.
           pooled_payments_cents / (100.0 * nullif(pooled_positive_payments, 0)) AS common_mean_payment_brl
    FROM fit CROSS JOIN rules
    WHERE year BETWEEN 2022 AND 2024
), frequencies AS (
    SELECT samples.*, 1.0 * training_positive_payments / nullif(training_reported, 0) AS estimated_frequency,
           1.0 * positive_payments / nullif(reported, 0) AS observed_frequency
    FROM samples
), estimates AS (
    SELECT frequencies.*, reported * estimated_frequency AS estimated_positive_payments,
           reported * estimated_frequency * common_mean_payment_brl AS estimated_amount_brl,
           payment_cents / 100.0 AS observed_amount_brl
    FROM frequencies
)
SELECT evaluation_year, rule, training_reported, training_positive_payments, policies, reported, positive_payments,
       100.0 * observed_frequency AS observed_frequency_pct, 100.0 * estimated_frequency AS estimated_frequency_pct,
       100.0 * (estimated_frequency - observed_frequency) AS frequency_error_pp,
       estimated_positive_payments, estimated_positive_payments - positive_payments AS payment_count_error,
       common_mean_payment_brl, estimated_amount_brl, observed_amount_brl,
       estimated_amount_brl - observed_amount_brl AS payment_error_brl,
       -- Value the payment count error at the common mean payment.
       (estimated_positive_payments - positive_payments) * common_mean_payment_brl AS frequency_only_error_brl
FROM estimates;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_frequency_rules_2022_2024.csv
SELECT evaluation_year, rule, training_reported, training_positive_payments, policies, reported, positive_payments,
       round(observed_frequency_pct, 4) AS observed_frequency_pct,
       round(estimated_frequency_pct, 4) AS estimated_frequency_pct,
       round(frequency_error_pp, 4) AS frequency_error_pp, round(estimated_positive_payments, 4) AS estimated_positive_payments,
       round(payment_count_error, 4) AS payment_count_error, round(common_mean_payment_brl, 2) AS common_mean_payment_brl,
       round(estimated_amount_brl, 2) AS estimated_amount_brl, round(observed_amount_brl, 2) AS observed_amount_brl,
       round(payment_error_brl, 2) AS payment_error_brl, round(frequency_only_error_brl, 2) AS frequency_only_error_brl
FROM brasilseg_mg_frequency_rules
ORDER BY evaluation_year, rule DESC;
