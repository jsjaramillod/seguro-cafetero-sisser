-- Cross three historical frequencies with three historical mean payments.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/14_brasilseg_mg_frequency_severity_grid.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_frequency_severity_grid_2024;
CREATE VIEW brasilseg_mg_frequency_severity_grid_2024 AS
WITH combinations AS (
    -- Each row of f fixes a payment rate among reported outcomes. Each row of m fixes severity among positive
    -- payments. The three years yield nine pairs.
    SELECT f.reference_year AS frequency_year, m.reference_year AS mean_payment_year,
           f.historical_frequency_pct, m.historical_mean_positive_payment_brl,
           f.missing_amounts_2024, f.expected_paid_missing_policies, m.required_paid_at_mean,
           f.reported_indemnities_2024_brl, f.net_premiums_2024_brl,
           f.expected_paid_missing_policies * m.historical_mean_positive_payment_brl AS expected_missing_payments_brl
    FROM brasilseg_mg_historical_benchmarks_2024 AS f
    CROSS JOIN brasilseg_mg_historical_benchmarks_2024 AS m
), totals AS (
    -- Add the known 2024 payments once per scenario.
    SELECT combinations.*, reported_indemnities_2024_brl + expected_missing_payments_brl
                      AS total_expected_indemnities_brl
    FROM combinations
)
SELECT totals.*,
       total_expected_indemnities_brl - net_premiums_2024_brl AS indemnities_minus_premiums_brl,
       100.0 * total_expected_indemnities_brl / nullif(net_premiums_2024_brl, 0)
           AS indemnities_to_premiums_pct,
       total_expected_indemnities_brl >= net_premiums_2024_brl AS covers_premiums
FROM totals;
COMMIT;

.headers on
.mode csv
.once results/brasilseg_mg_frequency_severity_grid_2024.csv
SELECT frequency_year, mean_payment_year,
       round(historical_frequency_pct, 4) AS historical_frequency_pct,
       round(historical_mean_positive_payment_brl, 2) AS historical_mean_positive_payment_brl,
       missing_amounts_2024, round(expected_paid_missing_policies, 4) AS expected_paid_missing_policies,
       required_paid_at_mean, reported_indemnities_2024_brl,
       round(expected_missing_payments_brl, 2) AS expected_missing_payments_brl,
       round(total_expected_indemnities_brl, 2) AS total_expected_indemnities_brl,
       net_premiums_2024_brl, round(indemnities_minus_premiums_brl, 2) AS indemnities_minus_premiums_brl,
       round(indemnities_to_premiums_pct, 4) AS indemnities_to_premiums_pct, covers_premiums
FROM brasilseg_mg_frequency_severity_grid_2024
ORDER BY frequency_year, mean_payment_year;
