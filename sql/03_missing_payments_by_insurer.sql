-- Identify dashes in indemnity and claim-cause fields, by insurer and underwriting year.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/03_missing_payments_by_insurer.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS missing_amounts_by_insurer_year;
CREATE VIEW missing_amounts_by_insurer_year AS
SELECT insurer,
       year,
       count(*) AS policies,
       count(*) FILTER (WHERE original_indemnity = '-') AS with_dash,
       count(*) FILTER (WHERE original_indemnity = '-' AND cause IS NOT NULL) AS dash_with_cause,
       count(*) FILTER (WHERE original_indemnity = '-' AND cause IS NULL) AS dash_without_cause
FROM coffee_policies
GROUP BY insurer, year;
COMMIT;

-- Each insurer-year denominator includes all its coffee policies. A reported zero is a known amount.
.headers on
.mode csv
.once results/missing_amounts_by_insurer_year.csv
SELECT * FROM missing_amounts_by_insurer_year
ORDER BY insurer, year;

-- Show a summary on screen. The CSV preserves the annual detail.
.mode column
SELECT insurer, sum(with_dash) AS with_dash,
       sum(dash_with_cause) AS with_cause, sum(dash_without_cause) AS without_cause
FROM missing_amounts_by_insurer_year
WHERE with_dash > 0
GROUP BY insurer
ORDER BY with_dash DESC, insurer;
