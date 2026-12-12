-- Estimate the 2024 pure premium per Brasilseg policy in Minas Gerais.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/11_brasilseg_mg_pure_premium_2024.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_pure_premium_2024;
DROP VIEW IF EXISTS brasilseg_mg_2024_pricing_inputs;
CREATE VIEW brasilseg_mg_2024_pricing_inputs AS
-- Sum known payments in cents, including explicit zeros. Reference severity is the mean among positive
-- payments.
SELECT count(*) AS policies,
       count(indemnity_cents) AS reported,
       count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
       count(*) FILTER (WHERE indemnity_cents = 0) AS explicit_zeros,
       count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts,
       sum(indemnity_cents) AS reported_payments_cents,
       avg(indemnity_cents) FILTER (WHERE indemnity_cents > 0) AS mean_positive_cents,
       sum(premium_cents_per_policy) AS premium_cents
FROM coffee_policies
WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG' AND year = 2024;

CREATE VIEW brasilseg_mg_pure_premium_2024 AS
WITH RECURSIVE counts(missing_policies_paid) AS (
    -- Consider every integer from zero to the total number of missing outcomes.
    VALUES (0)
    UNION ALL
    SELECT missing_policies_paid + 1 FROM counts
    WHERE missing_policies_paid < (SELECT missing_amounts FROM brasilseg_mg_2024_pricing_inputs)
), multipliers(mean_payment_multiplier) AS (
    VALUES (0.5), (1.0), (1.5)
), scenarios AS (
    SELECT b.*, c.missing_policies_paid, f.mean_payment_multiplier,
           f.mean_payment_multiplier * b.mean_positive_cents AS assumed_mean_payment_cents
    FROM brasilseg_mg_2024_pricing_inputs b CROSS JOIN counts c CROSS JOIN multipliers f
), costs AS (
    -- Apply the scenario payment assumption only to the missing policies that receive payment.
    SELECT scenarios.*,
           CASE WHEN missing_policies_paid = 0 THEN 0.0
                ELSE missing_policies_paid * assumed_mean_payment_cents END AS missing_payments_cents
    FROM scenarios
)
SELECT policies, reported, positive_payments, explicit_zeros, missing_amounts, reported_payments_cents / 100.0 AS reported_payments_brl,
       missing_policies_paid, 100.0 * missing_policies_paid / nullif(missing_amounts, 0) AS paid_share_of_missing_pct,
       mean_payment_multiplier, assumed_mean_payment_cents / 100.0 AS mean_payment_if_paid_brl,
       missing_payments_cents / 100.0 AS assumed_payment_for_missing_brl,
       (reported_payments_cents + missing_payments_cents) / 100.0 AS scenario_total_payments_brl,
       missing_payments_cents / (100.0 * policies) AS increase_above_floor_brl_per_policy,
       (reported_payments_cents + missing_payments_cents) / (100.0 * policies) AS pure_premium_brl_per_policy
FROM costs;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_pure_premium_2024.csv
SELECT policies, reported, positive_payments, explicit_zeros, missing_amounts, reported_payments_brl,
       missing_policies_paid, round(paid_share_of_missing_pct, 4) AS paid_share_of_missing_pct,
       mean_payment_multiplier, round(mean_payment_if_paid_brl, 6) AS mean_payment_if_paid_brl,
       round(assumed_payment_for_missing_brl, 2) AS assumed_payment_for_missing_brl,
       round(scenario_total_payments_brl, 2) AS scenario_total_payments_brl,
       round(increase_above_floor_brl_per_policy, 2) AS increase_above_floor_brl_per_policy,
       round(pure_premium_brl_per_policy, 2) AS pure_premium_brl_per_policy
FROM brasilseg_mg_pure_premium_2024
ORDER BY missing_policies_paid, mean_payment_multiplier;
