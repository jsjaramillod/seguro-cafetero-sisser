-- 2024 Brasilseg coffee policies in Minas Gerais. Run from the repository root.
-- The latest PAM release strictly before each proposal day is eligible.
.bail on
.mode csv
.separator ","
BEGIN;
DROP VIEW IF EXISTS economic_coverage_2024;
DROP VIEW IF EXISTS economic_coverage_policy_2024;
DROP TABLE IF EXISTS pam_coffee_mg;
DROP TABLE IF EXISTS pam_release_calendar;

CREATE TABLE pam_release_calendar (
    reference_year INTEGER PRIMARY KEY,
    published_on TEXT NOT NULL UNIQUE
) STRICT;
-- The earliest proposal in this cohort is 2023-12-29, after the PAM 2022 release.
INSERT INTO pam_release_calendar VALUES (2022, '2023-09-14'), (2023, '2024-09-12');

CREATE TEMP TABLE pam_import (
    municipality_code TEXT, reference_year TEXT, harvested_area_ha TEXT,
    production_tonnes TEXT, production_value_thousand_brl TEXT
);
.import --skip 1 data/ibge/pam_coffee_mg.csv pam_import
CREATE TABLE pam_coffee_mg (
    municipality_code TEXT NOT NULL CHECK (municipality_code GLOB '31[0-9][0-9][0-9][0-9][0-9]'),
    reference_year INTEGER NOT NULL CHECK (reference_year IN (2022, 2023)),
    harvested_area_ha INTEGER CHECK (harvested_area_ha >= 0),
    production_tonnes INTEGER CHECK (production_tonnes >= 0),
    production_value_thousand_brl INTEGER CHECK (production_value_thousand_brl >= 0),
    PRIMARY KEY (municipality_code, reference_year)
) STRICT;
INSERT INTO pam_coffee_mg
SELECT municipality_code, reference_year, nullif(harvested_area_ha, ''),
       nullif(production_tonnes, ''), nullif(production_value_thousand_brl, '')
FROM pam_import;
DROP TABLE temp.pam_import;

-- Select the release before checking the municipal values. A missing or unusable observation
-- therefore stays visible and cannot silently be replaced with an older one.
CREATE VIEW economic_coverage_policy_2024 AS
WITH matched AS (
    SELECT p.proposal_id, p.year AS policy_year, p.proposal_date, p.municipality_code, p.municipality,
           p.sum_insured_cents, r.reference_year, r.published_on,
           e.municipality_code AS matched_code, e.harvested_area_ha,
           e.production_tonnes, e.production_value_thousand_brl
    FROM coffee_policies AS p
    LEFT JOIN pam_release_calendar AS r ON r.published_on = (
        SELECT max(pc.published_on) FROM pam_release_calendar AS pc
        WHERE pc.published_on < p.proposal_date
    )
    LEFT JOIN pam_coffee_mg AS e ON e.municipality_code = p.municipality_code
                                AND e.reference_year = r.reference_year
    WHERE p.year = 2024 AND p.state_code = 'MG' AND p.insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
), classified AS (
    SELECT *, CASE
        WHEN proposal_date IS NULL THEN 'Missing proposal date'
        WHEN municipality_code IS NULL THEN 'Missing municipality code'
        WHEN reference_year IS NULL THEN 'No eligible release'
        WHEN matched_code IS NULL THEN 'No municipal observation'
        WHEN harvested_area_ha IS NULL OR production_tonnes IS NULL OR production_value_thousand_brl IS NULL
            THEN 'Incomplete indicators'
        WHEN harvested_area_ha = 0 OR production_tonnes = 0 OR production_value_thousand_brl = 0
            THEN 'Reported zero'
        ELSE 'Usable indicators' END AS coverage_status
    FROM matched
)
SELECT *, coverage_status IN ('Usable indicators', 'Reported zero') AS has_reported_data,
       coverage_status = 'Usable indicators' AS covered
FROM classified;

-- Both percentages use all policies in the selected scope. Keep amounts in cents while aggregating.
CREATE VIEW economic_coverage_2024 AS
WITH grouped AS (
    SELECT 'municipality' AS scope, policy_year, municipality_code, max(municipality) AS location,
           count(*) AS total_policies, sum(has_reported_data) AS reported_policies, sum(covered) AS covered_policies,
           sum(sum_insured_cents) AS total_sum_insured_cents,
           sum(has_reported_data * sum_insured_cents) AS reported_sum_insured_cents,
           sum(covered * sum_insured_cents) AS covered_sum_insured_cents
    FROM economic_coverage_policy_2024 GROUP BY policy_year, municipality_code
), combined AS (
    SELECT * FROM grouped
    UNION ALL
    SELECT 'state', policy_year, NULL, 'Minas Gerais',
           sum(total_policies), sum(reported_policies), sum(covered_policies),
           sum(total_sum_insured_cents), sum(reported_sum_insured_cents), sum(covered_sum_insured_cents)
    FROM grouped GROUP BY policy_year
)
SELECT *,
       100.0 * reported_policies / total_policies AS reported_policy_pct,
       100.0 * reported_sum_insured_cents / total_sum_insured_cents AS reported_insured_value_pct,
       100.0 * covered_policies / total_policies AS policy_coverage_pct,
       100.0 * covered_sum_insured_cents / total_sum_insured_cents AS insured_value_coverage_pct
FROM combined;
COMMIT;

CREATE TEMP VIEW coverage_export AS
SELECT scope, policy_year, municipality_code, location, total_policies, reported_policies,
       covered_policies AS usable_policies,
       round(total_sum_insured_cents / 100.0, 2) AS total_sum_insured_brl,
       round(reported_sum_insured_cents / 100.0, 2) AS reported_sum_insured_brl,
       round(covered_sum_insured_cents / 100.0, 2) AS usable_sum_insured_brl,
       round(reported_policy_pct, 4) AS reported_policy_pct,
       round(reported_insured_value_pct, 4) AS reported_insured_value_pct,
       round(policy_coverage_pct, 4) AS usable_policy_pct,
       round(insured_value_coverage_pct, 4) AS usable_insured_value_pct
FROM economic_coverage_2024;
.headers on
.once results/economic_coverage_2024.csv
SELECT * FROM coverage_export WHERE municipality_code = '3111606' OR scope = 'state' ORDER BY scope;
.once results/economic_coverage_by_municipality_2024.csv
SELECT * FROM coverage_export WHERE scope = 'municipality' ORDER BY municipality_code;
DROP VIEW temp.coverage_export;

-- A municipal observation applies to multiple policies. Show it once per release for Campos Gerais.
.once results/campos_gerais_pam_by_release_2024.csv
SELECT policy_year, municipality_code, reference_year, published_on, coverage_status,
       harvested_area_ha, production_tonnes, production_value_thousand_brl,
       count(*) AS policies, round(sum(sum_insured_cents) / 100.0, 2) AS sum_insured_brl,
       round(100.0 * count(*) / sum(count(*)) OVER (), 4) AS share_of_local_policies_pct,
       round(100.0 * sum(sum_insured_cents) / sum(sum(sum_insured_cents)) OVER (), 4) AS share_of_local_insured_value_pct
FROM economic_coverage_policy_2024
WHERE municipality_code = '3111606'
GROUP BY policy_year, municipality_code, reference_year, published_on, coverage_status,
         harvested_area_ha, production_tonnes, production_value_thousand_brl
ORDER BY reference_year;
