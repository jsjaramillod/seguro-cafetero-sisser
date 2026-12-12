-- What share of each underwriting cohort has a reported indemnity amount?
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/02_indemnity_data_quality.sql
.bail on
-- COUNT(indemnity_cents) includes explicit zeros. The denominator is the whole cohort.
.headers on
.mode csv
.once results/indemnity_data_quality_by_year.csv
SELECT year,
       count(*) AS policies,
       count(*) FILTER (WHERE indemnity_cents > 0) AS with_positive_payment,
       count(*) FILTER (WHERE indemnity_cents = 0) AS with_explicit_zero,
       count(*) FILTER (WHERE indemnity_cents IS NULL) AS missing,
       round(100.0 * count(indemnity_cents) / count(*), 2) AS reported_share_pct
FROM coffee_policies
GROUP BY year
ORDER BY year;
