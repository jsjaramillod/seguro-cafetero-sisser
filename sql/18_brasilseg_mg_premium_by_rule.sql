-- Compare pure premiums under the two historical frequency rules.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/18_brasilseg_mg_premium_by_rule.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_premium_by_rule_2024;
CREATE VIEW brasilseg_mg_premium_by_rule_2024 AS
WITH assumptions AS (
    -- Both frequencies and the mean payment use pre-2024 observations. Impute only missing indemnities and add
    -- recorded payments later.
    SELECT r.rule, r.training_reported, r.training_positive_payments,
           b.policies, b.reported, b.missing_amounts, b.reported_payments_cents / 100.0 AS known_payments_brl,
           b.premium_cents / 100.0 AS net_premiums_brl, r.common_mean_payment_brl,
           1.0 * r.training_positive_payments / nullif(r.training_reported, 0) AS frequency
    FROM brasilseg_mg_frequency_rules AS r CROSS JOIN brasilseg_mg_2024_pricing_inputs AS b
    WHERE r.evaluation_year = 2024
), counts AS (
    SELECT assumptions.*, missing_amounts * frequency AS expected_paid_missing_policies,
           max(0.0, net_premiums_brl - known_payments_brl) AS initial_gap_brl
    FROM assumptions
), costs AS (
    SELECT counts.*, expected_paid_missing_policies * common_mean_payment_brl AS expected_missing_payments_brl,
           CASE WHEN initial_gap_brl = 0 THEN 0.0
                ELSE initial_gap_brl / nullif(common_mean_payment_brl, 0) END AS continuous_threshold
    FROM counts
), totals AS (
    SELECT costs.*, known_payments_brl + expected_missing_payments_brl AS expected_indemnities_brl,
           -- First integer number of positive payments sufficient to cover the premiums.
           cast(continuous_threshold AS INTEGER) + (continuous_threshold > cast(continuous_threshold AS INTEGER))
               AS required_paid_missing_policies
    FROM costs
)
SELECT rule, policies, reported, missing_amounts, training_positive_payments, training_reported,
       100.0 * frequency AS missing_payment_frequency_pct, common_mean_payment_brl, expected_paid_missing_policies,
       known_payments_brl, expected_missing_payments_brl, expected_indemnities_brl, net_premiums_brl,
       expected_indemnities_brl / nullif(policies, 0) AS pure_premium_brl_per_policy,
       100.0 * expected_indemnities_brl / nullif(net_premiums_brl, 0) AS indemnities_to_premiums_pct,
       expected_indemnities_brl - net_premiums_brl AS indemnities_minus_premiums_brl,
       expected_indemnities_brl >= net_premiums_brl AS covers_premiums,
       required_paid_missing_policies, 100.0 * required_paid_missing_policies / nullif(missing_amounts, 0) AS required_share_of_missing_pct,
       initial_gap_brl / nullif(expected_paid_missing_policies, 0) AS break_even_mean_payment_brl
FROM totals;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_premium_by_rule_2024.csv
SELECT rule, policies, reported, missing_amounts, training_positive_payments, training_reported,
       round(missing_payment_frequency_pct, 4) AS missing_payment_frequency_pct, round(common_mean_payment_brl, 2) AS common_mean_payment_brl,
       round(expected_paid_missing_policies, 4) AS expected_paid_missing_policies, known_payments_brl,
       round(expected_missing_payments_brl, 2) AS expected_missing_payments_brl,
       round(expected_indemnities_brl, 2) AS expected_indemnities_brl, net_premiums_brl,
       round(pure_premium_brl_per_policy, 2) AS pure_premium_brl_per_policy,
       round(indemnities_to_premiums_pct, 4) AS indemnities_to_premiums_pct,
       round(indemnities_minus_premiums_brl, 2) AS indemnities_minus_premiums_brl,
       covers_premiums, required_paid_missing_policies, round(required_share_of_missing_pct, 4) AS required_share_of_missing_pct,
       round(break_even_mean_payment_brl, 2) AS break_even_mean_payment_brl
FROM brasilseg_mg_premium_by_rule_2024
ORDER BY missing_payment_frequency_pct;
