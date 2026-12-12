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
CREATE TEMP VIEW ml_policies AS
SELECT * FROM coffee_policies
WHERE year BETWEEN 2021 AND 2024 AND state_code = 'MG' AND insurer = 'BRASILSEG COMPANHIA DE SEGUROS';
.read sql/payment_frequency_feature_rows.sql
CREATE TABLE ml_payment_features AS SELECT * FROM temp.ml_feature_rows;
DROP VIEW temp.ml_feature_rows;
DROP VIEW temp.ml_policies;
CREATE UNIQUE INDEX ml_payment_features_proposal ON ml_payment_features(proposal_id);
DROP TABLE temp.ml_pam;
DROP TABLE temp.ml_early_import;
DROP TABLE temp.ml_calendar;
COMMIT;
