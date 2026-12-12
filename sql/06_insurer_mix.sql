-- Compare payment frequency using constant insurer weights.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/06_insurer_mix.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS fixed_mix_payment_frequency_2021_2024;
DROP VIEW IF EXISTS insurer_payment_frequency_2021_2024;

-- Create one row per active insurer and year. Reported outcomes determine frequency. All policies determine the
-- share with dashes.
CREATE VIEW insurer_payment_frequency_2021_2024 AS
WITH calendar(year) AS (VALUES (2021), (2022), (2023), (2024)),
counts AS (
    SELECT year, insurer, count(*) AS policies,
           count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts
    FROM coffee_policies
    WHERE year BETWEEN 2021 AND 2024
    GROUP BY year, insurer
), insurers AS (
    SELECT DISTINCT insurer FROM counts
), common_sample AS (
    -- An annual frequency requires at least one known outcome.
    SELECT insurer,
           max(reported) FILTER (WHERE year = 2021) AS base_reported,
           max(policies) FILTER (WHERE year = 2021) AS base_policies
    FROM counts
    GROUP BY insurer
    HAVING count(*) FILTER (WHERE reported > 0) = (SELECT count(*) FROM calendar)
), weights AS (
    SELECT insurer,
           1.0 * base_reported / sum(base_reported) OVER () AS reported_weight_2021,
           1.0 * base_policies / sum(base_policies) OVER () AS policy_weight_2021
    FROM common_sample
)
SELECT a.year, s.insurer,
       coalesce(c.policies, 0) AS policies, coalesce(c.reported, 0) AS reported,
       coalesce(c.positive_payments, 0) AS positive_payments, coalesce(c.missing_amounts, 0) AS missing_amounts,
       100.0 * c.missing_amounts / nullif(c.policies, 0) AS dash_pct,
       100.0 * c.positive_payments / nullif(c.reported, 0) AS payment_frequency_pct,
       p.insurer IS NOT NULL AS in_panel,
       p.reported_weight_2021, p.policy_weight_2021
FROM calendar a CROSS JOIN insurers s
LEFT JOIN counts c ON c.year = a.year AND c.insurer = s.insurer
LEFT JOIN weights p ON p.insurer = s.insurer;

-- Compare the panel's crude frequency with insurer frequencies weighted by their 2021 shares.
CREATE VIEW fixed_mix_payment_frequency_2021_2024 AS
WITH annual AS (
    SELECT year, sum(policies) AS policies, sum(missing_amounts) AS missing_amounts,
           sum(reported) AS reported, sum(positive_payments) AS positive_payments,
           sum(in_panel) AS panel_insurers,
           sum(reported) FILTER (WHERE in_panel = 1) AS panel_reported,
           sum(positive_payments) FILTER (WHERE in_panel = 1) AS panel_positive_payments,
           sum(reported_weight_2021 * payment_frequency_pct) AS fixed_mix_pct,
           sum(policy_weight_2021 * payment_frequency_pct) AS fixed_policy_weights_pct
    FROM insurer_payment_frequency_2021_2024
    GROUP BY year
), rates AS (
    SELECT annual.*,
           100.0 * positive_payments / nullif(reported, 0) AS crude_total_pct,
           100.0 * panel_reported / nullif(reported, 0) AS reported_panel_share_pct,
           100.0 * panel_positive_payments / nullif(panel_reported, 0) AS crude_panel_pct
    FROM annual
)
SELECT rates.*,
       fixed_mix_pct - crude_panel_pct AS fixed_minus_crude_panel_pp,
       fixed_mix_pct - max(fixed_mix_pct) FILTER (WHERE year = 2021) OVER () AS fixed_mix_change_since_2021_pp
FROM rates;
COMMIT;

-- Keep full precision in the views and round the exported results.
.headers on
.mode csv
.once results/fixed_mix_payment_frequency_2021_2024.csv
SELECT year, policies, missing_amounts, reported, positive_payments, panel_insurers, panel_reported, panel_positive_payments,
       round(reported_panel_share_pct, 2) AS reported_panel_share_pct,
       round(crude_total_pct, 2) AS crude_total_pct, round(crude_panel_pct, 2) AS crude_panel_pct,
       round(fixed_mix_pct, 2) AS fixed_mix_pct, round(fixed_mix_change_since_2021_pp, 2) AS fixed_mix_change_since_2021_pp,
       round(fixed_minus_crude_panel_pp, 2) AS fixed_minus_crude_panel_pp,
       round(fixed_policy_weights_pct, 2) AS fixed_policy_weights_pct
FROM fixed_mix_payment_frequency_2021_2024
ORDER BY year;

-- Calculate the period percentage from pooled counts. Years with no policies have zero counts and NULL
-- percentages.
.once results/missing_amounts_and_frequency_by_insurer_2021_2024.csv
WITH periods AS (
    SELECT insurer, cast(year AS TEXT) AS period, policies, reported, positive_payments, missing_amounts,
           in_panel, reported_weight_2021, policy_weight_2021
    FROM insurer_payment_frequency_2021_2024
    UNION ALL
    SELECT insurer, '2021-2024', sum(policies), sum(reported), sum(positive_payments), sum(missing_amounts),
           in_panel, reported_weight_2021, policy_weight_2021
    FROM insurer_payment_frequency_2021_2024
    GROUP BY insurer, in_panel, reported_weight_2021, policy_weight_2021
)
SELECT insurer, period, policies, reported, positive_payments, missing_amounts,
       round(100.0 * missing_amounts / nullif(policies, 0), 2) AS dash_pct,
       round(100.0 * positive_payments / nullif(reported, 0), 2) AS payment_frequency_pct,
       in_panel, round(100.0 * reported_weight_2021, 4) AS reported_weight_2021_pct,
       round(100.0 * policy_weight_2021, 4) AS policy_weight_2021_pct
FROM periods
ORDER BY insurer, period = '2021-2024', period;
