-- Measure sensitivity of the statewide frequency change to policies with missing amounts.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/10_brasilseg_mg_missing_payment_sensitivity.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_missing_payment_threshold_2021_2024;
DROP VIEW IF EXISTS brasilseg_mg_frequency_bounds;
CREATE VIEW brasilseg_mg_frequency_bounds AS
WITH counts AS (
    SELECT year, count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           count(*) FILTER (WHERE indemnity_cents = 0) AS explicit_zeros,
           count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts
    FROM coffee_policies
    WHERE insurer = 'BRASILSEG COMPANHIA DE SEGUROS' AND state_code = 'MG' AND year BETWEEN 2021 AND 2024
    GROUP BY year
)
-- Allow between zero and one paid outcome per policy with a missing amount.
SELECT counts.*, policies - reported - missing_amounts AS other_missing_amounts,
       100.0 * reported / policies AS reporting_pct,
       100.0 * positive_payments / nullif(reported, 0) AS frequency_among_reported_pct,
       100.0 * positive_payments / policies AS portfolio_lower_bound_pct,
       100.0 * (positive_payments + policies - reported) / policies AS portfolio_upper_bound_pct
FROM counts;

CREATE VIEW brasilseg_mg_missing_payment_threshold_2021_2024 AS
WITH RECURSIVE endpoints AS (
    SELECT a.policies AS n21, a.positive_payments AS p21, a.missing_amounts AS g21,
           b.policies AS n24, b.positive_payments AS p24, b.missing_amounts AS g24
    FROM brasilseg_mg_frequency_bounds a CROSS JOIN brasilseg_mg_frequency_bounds b
    WHERE a.year = 2021 AND b.year = 2024 AND a.other_missing_amounts = 0 AND b.other_missing_amounts = 0
), assumptions(paid_missing_policies_2021) AS (
    -- Enumerate all possible integer counts of missing-outcome policies that were paid in 2021.
    VALUES (0)
    UNION ALL
    SELECT paid_missing_policies_2021 + 1 FROM assumptions
    WHERE paid_missing_policies_2021 < (SELECT g21 FROM endpoints)
), comparison AS (
    SELECT endpoints.*, paid_missing_policies_2021,
           1.0 * paid_missing_policies_2021 / nullif(g21, 0) AS missing_payment_rate_2021,
           100.0 * (p21 + paid_missing_policies_2021) / n21 AS frequency_2021_pct,
           -- The condition (p24+x24)/n24 >= (p21+x21)/n21 requires n21*x24 >= n24*(p21+x21)-n21*p24.
           n24 * (p21 + paid_missing_policies_2021) - n21 * p24 AS difference
    FROM assumptions CROSS JOIN endpoints
), thresholds AS (
    SELECT comparison.*,
           -- Round the required count up to the next integer. Zero additional payments suffice if the condition
           -- already holds.
           (max(0, difference) + n21 - 1) / n21 AS minimum_integer,
           100.0 * (p24 + missing_payment_rate_2021 * g24) / n24 AS frequency_2024_common_rate_pct
    FROM comparison
)
SELECT paid_missing_policies_2021, g21 AS missing_amounts_2021, 100.0 * missing_payment_rate_2021 AS missing_payment_rate_2021_pct,
       frequency_2021_pct, g24 AS missing_amounts_2024,
       minimum_integer <= g24 AS achievable,
       CASE WHEN minimum_integer <= g24 THEN minimum_integer END AS min_paid_missing_policies_2024,
       CASE WHEN minimum_integer <= g24 THEN 100.0 * minimum_integer / nullif(g24, 0) END AS min_missing_payment_rate_2024_pct,
       frequency_2024_common_rate_pct,
       frequency_2024_common_rate_pct - frequency_2021_pct AS common_rate_change_pp
FROM thresholds;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_frequency_bounds.csv
SELECT year, policies, reported, positive_payments, explicit_zeros, missing_amounts, other_missing_amounts,
       round(reporting_pct, 4) AS reporting_pct, round(frequency_among_reported_pct, 4) AS frequency_among_reported_pct,
       round(portfolio_lower_bound_pct, 4) AS portfolio_lower_bound_pct,
       round(portfolio_upper_bound_pct, 4) AS portfolio_upper_bound_pct
FROM brasilseg_mg_frequency_bounds ORDER BY year;

.once results/brasilseg_mg_missing_payment_threshold_2021_2024.csv
SELECT paid_missing_policies_2021, missing_amounts_2021, round(missing_payment_rate_2021_pct, 4) AS missing_payment_rate_2021_pct,
       round(frequency_2021_pct, 4) AS frequency_2021_pct, missing_amounts_2024, achievable,
       min_paid_missing_policies_2024, round(min_missing_payment_rate_2024_pct, 4) AS min_missing_payment_rate_2024_pct,
       round(frequency_2024_common_rate_pct, 4) AS frequency_2024_common_rate_pct,
       round(common_rate_change_pp, 4) AS common_rate_change_pp
FROM brasilseg_mg_missing_payment_threshold_2021_2024 ORDER BY paid_missing_policies_2021;
