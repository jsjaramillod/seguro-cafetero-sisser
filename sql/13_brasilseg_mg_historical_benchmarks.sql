-- Apply annual historical payment assumptions to 2024 missing outcomes.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/13_brasilseg_mg_historical_benchmarks.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_historical_benchmarks_2024;
CREATE VIEW brasilseg_mg_historical_benchmarks_2024 AS
WITH historical AS (
    -- Use coffee policies of the same insurer and state. Reported outcomes include explicit zeros. Each year
    -- supplies a frequency and a mean.
    SELECT year AS reference_year, count(*) AS reference_policies,
           count(indemnity_cents) AS reference_reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS reference_positive_payments,
           sum(indemnity_cents) AS reference_payments_cents
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG'
      AND year BETWEEN 2021 AND 2023
    GROUP BY year
), scenarios AS (
    -- Expected cost per missing policy is frequency times severity, or total payments divided by reported
    -- policy count. Retain the original cents and denominators through the calculation.
    SELECT h.*, b.missing_amounts AS missing_amounts_2024, b.reported_payments_cents, b.premium_cents,
           b.missing_amounts * h.reference_payments_cents AS missing_payment_numerator,
           b.reported_payments_cents * h.reference_reported + b.missing_amounts * h.reference_payments_cents AS total_numerator
    FROM historical h CROSS JOIN brasilseg_mg_2024_pricing_inputs b
)
SELECT reference_year, reference_policies, reference_reported, reference_positive_payments,
       100.0 * reference_reported / reference_policies AS reference_completeness_pct,
       100.0 * reference_positive_payments / nullif(reference_reported, 0) AS historical_frequency_pct,
       reference_payments_cents / (100.0 * nullif(reference_positive_payments, 0)) AS historical_mean_positive_payment_brl,
       missing_amounts_2024, 1.0 * missing_amounts_2024 * reference_positive_payments / nullif(reference_reported, 0) AS expected_paid_missing_policies,
       -- Find the minimum integer payment count at each year's mean.
       CASE WHEN reported_payments_cents >= premium_cents THEN 0
            WHEN reference_payments_cents > 0 THEN ((premium_cents - reported_payments_cents) * reference_positive_payments + reference_payments_cents - 1)
                                       / reference_payments_cents END AS required_paid_at_mean,
       reported_payments_cents / 100.0 AS reported_indemnities_2024_brl,
       missing_payment_numerator / (100.0 * nullif(reference_reported, 0)) AS expected_missing_payments_brl,
       total_numerator / (100.0 * nullif(reference_reported, 0)) AS total_expected_indemnities_brl,
       premium_cents / 100.0 AS net_premiums_2024_brl,
       (total_numerator - premium_cents * reference_reported) / (100.0 * nullif(reference_reported, 0)) AS indemnities_minus_premiums_brl,
       100.0 * total_numerator / nullif(premium_cents * reference_reported, 0) AS indemnities_to_premiums_pct,
       total_numerator >= premium_cents * reference_reported AS covers_premiums
FROM scenarios;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_historical_benchmarks_2024.csv
SELECT reference_year, reference_policies, reference_reported, reference_positive_payments,
       round(reference_completeness_pct, 4) AS reference_completeness_pct, round(historical_frequency_pct, 4) AS historical_frequency_pct,
       round(historical_mean_positive_payment_brl, 2) AS historical_mean_positive_payment_brl, missing_amounts_2024,
       round(expected_paid_missing_policies, 4) AS expected_paid_missing_policies, required_paid_at_mean,
       reported_indemnities_2024_brl, round(expected_missing_payments_brl, 2) AS expected_missing_payments_brl,
       round(total_expected_indemnities_brl, 2) AS total_expected_indemnities_brl,
       net_premiums_2024_brl, round(indemnities_minus_premiums_brl, 2) AS indemnities_minus_premiums_brl,
       round(indemnities_to_premiums_pct, 4) AS indemnities_to_premiums_pct, covers_premiums
FROM brasilseg_mg_historical_benchmarks_2024
ORDER BY reference_year;
