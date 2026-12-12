-- Find when indemnities reach or exceed total recorded net premiums (VL_PREMIO_LIQUIDO).
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/12_brasilseg_mg_claims_to_premiums_threshold.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_claims_threshold_2024;
CREATE VIEW brasilseg_mg_claims_threshold_2024 AS
WITH base AS (
    SELECT policies, positive_payments, missing_amounts, premium_cents, reported_payments_cents,
           max(0, premium_cents - reported_payments_cents) AS shortfall_cents
    FROM brasilseg_mg_2024_pricing_inputs
), multipliers(scenario, numerator, denominator) AS (
    VALUES ('half_observed_mean', 1, 2),
           ('observed_mean', 1, 1),
           ('one_and_a_half', 3, 2)
), severities(scenario, numerator_cents, denominator) AS (
    -- Retain all three averages as fractions of a cent through the calculations.
    SELECT scenario, reported_payments_cents * numerator, positive_payments * denominator
    FROM base CROSS JOIN multipliers WHERE positive_payments > 0
    UNION ALL
    -- Smallest mean payment in whole cents that closes the gap if every missing policy pays.
    SELECT 'minimum_if_all_paid', (shortfall_cents + missing_amounts - 1) / missing_amounts, 1
    FROM base WHERE missing_amounts > 0 AND shortfall_cents > 0
), thresholds AS (
    -- k is the smallest integer such that k * numerator_cents >= shortfall_cents * denominator.
    SELECT base.*, s.*, (shortfall_cents * denominator + numerator_cents - 1) / numerator_cents
                           AS required_paid_missing_policies
    FROM base CROSS JOIN severities s
), result AS (
    SELECT thresholds.*, required_paid_missing_policies <= missing_amounts AS achievable,
           1.0 * numerator_cents / denominator AS mean_payment_cents
    FROM thresholds
)
SELECT scenario, policies, positive_payments, missing_amounts,
       premium_cents / 100.0 AS net_premiums_brl,
       reported_payments_cents / 100.0 AS reported_payments_brl,
       shortfall_cents / 100.0 AS shortfall_brl,
       mean_payment_cents / 100.0 AS mean_payment_brl,
       required_paid_missing_policies, achievable,
       CASE WHEN achievable THEN 100.0 * required_paid_missing_policies / nullif(missing_amounts, 0) END AS required_share_of_missing_pct,
       CASE WHEN achievable AND required_paid_missing_policies > 0
            THEN (reported_payments_cents + (required_paid_missing_policies - 1) * mean_payment_cents) / 100.0
            END AS indemnities_one_fewer_payment_brl,
       CASE WHEN achievable THEN (reported_payments_cents + required_paid_missing_policies * mean_payment_cents) / 100.0
            END AS indemnities_at_threshold_brl,
       (reported_payments_cents + missing_amounts * mean_payment_cents) / 100.0 AS indemnities_if_all_paid_brl
FROM result;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_claims_to_premiums_threshold_2024.csv
SELECT scenario, policies, positive_payments AS reported_positive_payments, missing_amounts, net_premiums_brl,
       reported_payments_brl, shortfall_brl, round(mean_payment_brl, 6) AS mean_payment_brl,
       required_paid_missing_policies, achievable, round(required_share_of_missing_pct, 2) AS required_share_of_missing_pct,
       round(indemnities_one_fewer_payment_brl, 2) AS indemnities_one_fewer_payment_brl,
       round(indemnities_at_threshold_brl, 2) AS indemnities_at_threshold_brl,
       round(indemnities_if_all_paid_brl, 2) AS indemnities_if_all_paid_brl
FROM brasilseg_mg_claims_threshold_2024 ORDER BY mean_payment_brl, scenario;
