-- Build the local feature table for the three-model payment-frequency comparison.
-- Run after sql/25_economic_coverage.sql from the project root.
.bail on
.mode csv
.separator ","
BEGIN;
CREATE TEMP TABLE ml_calendar (
    reference_year INTEGER PRIMARY KEY, published_on TEXT NOT NULL UNIQUE
) STRICT;
.import --skip 1 data/ibge/pam_release_dates.csv ml_calendar
CREATE TEMP TABLE ml_early_import (
    municipality_code TEXT, reference_year TEXT, harvested_area_ha TEXT,
    production_tonnes TEXT, production_value_thousand_brl TEXT
);
.import --skip 1 data/ibge/pam_coffee_mg_history.csv ml_early_import
CREATE TEMP TABLE ml_pam (
    municipality_code TEXT NOT NULL, reference_year INTEGER NOT NULL,
    harvested_area_ha INTEGER, production_tonnes INTEGER, production_value_thousand_brl INTEGER,
    PRIMARY KEY (municipality_code, reference_year)
) STRICT;
INSERT INTO ml_pam
SELECT municipality_code, reference_year, nullif(harvested_area_ha, ''), nullif(production_tonnes, ''),
       nullif(production_value_thousand_brl, '') FROM ml_early_import;
INSERT INTO ml_pam
SELECT municipality_code, reference_year, harvested_area_ha, production_tonnes, production_value_thousand_brl
FROM pam_coffee_mg;

-- Keep unreported outcomes in the feature table so the report can show the full coverage denominator.
DROP TABLE IF EXISTS ml_payment_features;
CREATE TABLE ml_payment_features AS
SELECT p.proposal_id, p.year AS policy_year, p.proposal_date, p.indemnity_cents > 0 AS paid,
       p.insured_area_ha,
       CASE WHEN p.insured_area_ha > 0 THEN (p.sum_insured_cents / 100.0) / p.insured_area_ha END AS sum_insured_per_ha_brl,
       c.reference_year AS pam_reference_year, c.published_on AS pam_published_on,
       CASE WHEN m.production_tonnes > 0 AND m.harvested_area_ha > 0
            THEN 1.0 * m.production_tonnes / m.harvested_area_ha END AS municipal_yield_tonnes_per_ha,
       CASE WHEN m.production_value_thousand_brl > 0 AND m.production_tonnes > 0
            THEN 1000.0 * m.production_value_thousand_brl / m.production_tonnes END AS municipal_unit_value_brl_per_tonne
FROM coffee_policies AS p
LEFT JOIN ml_calendar AS c ON c.published_on = (
    SELECT max(release.published_on) FROM ml_calendar AS release
    WHERE release.published_on < p.proposal_date
)
LEFT JOIN ml_pam AS m ON m.reference_year = c.reference_year AND m.municipality_code = p.municipality_code
WHERE p.year BETWEEN 2021 AND 2024 AND p.state_code = 'MG' AND p.insurer = 'BRASILSEG COMPANHIA DE SEGUROS';
CREATE UNIQUE INDEX ml_payment_features_proposal ON ml_payment_features(proposal_id);
DROP TABLE temp.ml_pam;
DROP TABLE temp.ml_early_import;
DROP TABLE temp.ml_calendar;
COMMIT;
