-- From the project root: sqlite3 data/derived/coffee.sqlite < sql/26_coffee_premium_burden.sql
-- Compare issued premiums with municipal output value on the insured policy-hectares.
.bail on
BEGIN;
DROP VIEW IF EXISTS coffee_premium_burden_2024;
CREATE VIEW coffee_premium_burden_2024 AS
WITH policies AS (
    SELECT e.policy_year, e.municipality_code, e.municipality, e.reference_year,
           p.insured_area_ha, p.premium_cents_per_policy, p.federal_subsidy_cents,
           e.production_value_thousand_brl * 1000.0 / nullif(e.harvested_area_ha, 0) AS output_brl_per_ha,
           CASE WHEN e.covered = 1 AND p.insured_area_ha > 0
                     AND p.federal_subsidy_cents BETWEEN 0 AND p.premium_cents_per_policy
                THEN 1 ELSE 0 END AS comparable
    FROM economic_coverage_policy_2024 AS e
    JOIN coffee_policies AS p USING (proposal_id)
), scopes(scope) AS (
    VALUES ('state'), ('municipality'), ('release')
), portfolio AS (
    SELECT s.scope, p.policy_year,
           CASE WHEN s.scope <> 'state' THEN p.municipality_code END AS municipality_code,
           CASE WHEN s.scope = 'state' THEN 'Minas Gerais' ELSE p.municipality END AS location,
           CASE WHEN s.scope = 'release' THEN p.reference_year END AS reference_year,
           p.insured_area_ha, p.premium_cents_per_policy, p.federal_subsidy_cents, p.comparable,
           p.insured_area_ha * p.output_brl_per_ha AS reference_output_brl
    FROM policies AS p CROSS JOIN scopes AS s
    WHERE s.scope <> 'release' OR p.municipality_code = '3111606'
), totals AS (
    SELECT scope, policy_year, municipality_code, max(location) AS location, reference_year,
           count(*) AS total_policies, sum(comparable) AS comparable_policies,
           sum(CASE WHEN insured_area_ha > 0 THEN insured_area_ha ELSE 0 END) AS total_known_area_ha,
           sum(CASE WHEN comparable = 1 THEN insured_area_ha ELSE 0 END) AS comparable_area_ha,
           sum(CASE WHEN comparable = 1 THEN premium_cents_per_policy ELSE 0 END) AS premium_cents,
           sum(CASE WHEN comparable = 1 THEN federal_subsidy_cents ELSE 0 END) AS subsidy_cents,
           sum(CASE WHEN comparable = 1 THEN reference_output_brl ELSE 0 END) AS reference_output_brl
    FROM portfolio
    GROUP BY scope, policy_year, municipality_code, reference_year
)
SELECT scope, policy_year, municipality_code, location, reference_year, total_policies, comparable_policies,
       total_known_area_ha, comparable_area_ha, premium_cents / 100.0 AS premium_before_subsidy_brl,
       subsidy_cents / 100.0 AS federal_subsidy_brl,
       (premium_cents - subsidy_cents) / 100.0 AS premium_after_subsidy_brl, reference_output_brl,
       (premium_cents / 100.0) / nullif(comparable_area_ha, 0) AS premium_before_subsidy_per_ha_brl,
       ((premium_cents - subsidy_cents) / 100.0) / nullif(comparable_area_ha, 0) AS after_subsidy_premium_per_ha_brl,
       reference_output_brl / nullif(comparable_area_ha, 0) AS reference_output_per_ha_brl,
       (premium_cents / 100.0) * 100 / nullif(reference_output_brl, 0) AS before_subsidy_share_of_output_pct,
       ((premium_cents - subsidy_cents) / 100.0) * 100 / nullif(reference_output_brl, 0) AS after_subsidy_share_of_output_pct
FROM totals;
COMMIT;

-- Round for display only. Local municipal output includes all municipalities, even those with no benchmark.
CREATE TEMP VIEW burden_export AS
SELECT scope, policy_year, municipality_code, location, reference_year, total_policies, comparable_policies,
       round(total_known_area_ha, 2) AS total_known_area_ha, round(comparable_area_ha, 2) AS comparable_area_ha,
       premium_before_subsidy_brl, federal_subsidy_brl, premium_after_subsidy_brl,
       round(reference_output_brl, 2) AS reference_output_brl,
       round(premium_before_subsidy_per_ha_brl, 2) AS premium_before_subsidy_per_ha_brl,
       round(after_subsidy_premium_per_ha_brl, 2) AS after_subsidy_premium_per_ha_brl,
       round(reference_output_per_ha_brl, 2) AS reference_output_per_ha_brl,
       round(before_subsidy_share_of_output_pct, 4) AS before_subsidy_share_of_output_pct,
       round(after_subsidy_share_of_output_pct, 4) AS after_subsidy_share_of_output_pct
FROM coffee_premium_burden_2024;
.headers on
.mode csv
.once results/coffee_premium_burden_2024.csv
SELECT * FROM burden_export WHERE municipality_code = '3111606' OR scope = 'state'
ORDER BY CASE scope WHEN 'municipality' THEN 1 WHEN 'state' THEN 2 ELSE 3 END, reference_year;
.once results/coffee_premium_burden_by_municipality_2024.csv
SELECT * FROM burden_export WHERE scope = 'municipality' ORDER BY municipality_code;
DROP VIEW temp.burden_export;
