-- Scenario pure premium in BRL per coffee policy written in 2024. For an older database run sql/rebuild.sql
-- first.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/04_pure_premium_2024.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS coffee_pure_premium_2024;
CREATE VIEW coffee_pure_premium_2024 AS
WITH states AS (
    SELECT state_code, count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts,
           sum(indemnity_cents) AS reported_payments_cents,
           sum(sum_insured_cents) AS total_sum_insured_cents,
           sum(CASE WHEN indemnity_cents > 0 THEN sum_insured_cents ELSE 0 END) AS positive_sum_insured_cents,
           sum(CASE WHEN original_indemnity = '-' THEN sum_insured_cents ELSE 0 END) AS missing_sum_insured_cents
    FROM coffee_policies WHERE year = 2024
    GROUP BY state_code
), brazil AS (
    SELECT 'BRAZIL' AS state_code, sum(policies) AS policies, sum(reported) AS reported,
           sum(positive_payments) AS positive_payments, sum(missing_amounts) AS missing_amounts,
           sum(reported_payments_cents) AS reported_payments_cents, sum(total_sum_insured_cents) AS total_sum_insured_cents,
           sum(positive_sum_insured_cents) AS positive_sum_insured_cents, sum(missing_sum_insured_cents) AS missing_sum_insured_cents
    FROM states HAVING count(*) > 0
), areas AS (
    SELECT * FROM states UNION ALL SELECT * FROM brazil
), multipliers(scenario, frequency_multiplier, severity_multiplier) AS (
    -- Apply the scenario multipliers to the 2024 national reference assumptions for missing amounts.
    VALUES ('missing_policies_unpaid',  0.0, 1.0),
           ('half_frequency', 0.5, 1.0),
           ('reference',       1.0, 1.0),
           ('severity_plus_25', 1.0, 1.25)
), assumptions AS (
    -- q is payment frequency among policies with known outcomes. r is the ratio of payment to sum insured,
    -- weighted by sum insured among policies with a positive payment.
    SELECT scenario, frequency_multiplier * positive_payments / nullif(reported, 0) AS q,
           severity_multiplier * reported_payments_cents / nullif(positive_sum_insured_cents, 0) AS r
    FROM multipliers CROSS JOIN brazil
), costs AS (
    SELECT areas.*, scenario, q, r,
           CASE WHEN q = 0 OR missing_amounts = 0 THEN 0.0
                ELSE q * r * missing_sum_insured_cents END AS assumed_missing_payments_cents
    FROM areas CROSS JOIN assumptions
)
SELECT state_code, scenario, policies, reported, positive_payments, missing_amounts,
       100.0 * reported / policies AS reported_share_pct,
       reported_payments_cents / 100.0 AS reported_payments_brl,
       total_sum_insured_cents / 100.0 AS sum_insured_brl,
       missing_sum_insured_cents / 100.0 AS sum_insured_missing_policies_brl,
       q AS missing_payment_probability, r AS paid_share_of_sum_insured,
       assumed_missing_payments_cents / 100.0 AS assumed_missing_payments_brl,
       -- Keep reported payments NULL when all amounts in the group are missing. The observed contribution to
       -- scenario costs then starts at zero.
       (coalesce(reported_payments_cents, 0) + assumed_missing_payments_cents) / (100.0 * policies) AS pure_premium_brl_per_policy,
       100.0 * (coalesce(reported_payments_cents, 0) + assumed_missing_payments_cents) / total_sum_insured_cents AS pure_rate_pct_of_sum_insured,
       assumed_missing_payments_cents / (100.0 * policies) AS increase_above_floor_brl_per_policy
FROM costs;
COMMIT;

-- Compare states and the national total of 9,527 policies. Retain full precision in the view.
.headers on
.mode csv
.once results/coffee_pure_premium_by_state_2024.csv
SELECT state_code, policies, reported, positive_payments, missing_amounts, round(reported_share_pct, 2) AS reported_pct,
       round(reported_payments_brl, 2) AS reported_payments_brl,
       round(sum_insured_missing_policies_brl, 2) AS sum_insured_missing_policies_brl,
       round(max(pure_premium_brl_per_policy) FILTER (WHERE scenario = 'missing_policies_unpaid'), 2) AS no_payment_brl_per_policy,
       round(max(pure_premium_brl_per_policy) FILTER (WHERE scenario = 'half_frequency'), 2) AS half_frequency_brl_per_policy,
       round(max(pure_premium_brl_per_policy) FILTER (WHERE scenario = 'reference'), 2) AS reference_brl_per_policy,
       round(max(pure_premium_brl_per_policy) FILTER (WHERE scenario = 'severity_plus_25'), 2) AS severity_plus_25_brl_per_policy,
       round(max(increase_above_floor_brl_per_policy) FILTER (WHERE scenario = 'reference'), 2) AS reference_above_floor_brl_per_policy
FROM coffee_pure_premium_2024
GROUP BY state_code, policies, reported, positive_payments, missing_amounts, reported_share_pct, reported_payments_brl, sum_insured_missing_policies_brl
ORDER BY state_code = 'BRAZIL', policies DESC, state_code;
