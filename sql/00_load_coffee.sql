-- Official SISSER extract published September 3, 2025.
-- SHA-256 of the uncompressed CSV: 9948d9b9be80036142ca022c47409df89ad545557e7ff3615f91f720f5fb9095
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/00_load_coffee.sql
.bail on
.mode csv
.separator ";"
.import --schema temp "|gzip -dc data/raw/sisser_2016_2024.csv.gz | iconv -f ISO-8859-1 -t UTF-8" sisser

-- Select the coffee records and validate reported amounts. The full import, including producer fields, is
-- temporary.
CREATE TEMP TABLE coffee_source (
    proposal_id TEXT, insurer TEXT, policy_number TEXT, year INTEGER,
    state_code TEXT, premium_brl REAL NOT NULL, sum_insured_brl REAL NOT NULL CHECK (sum_insured_brl > 0),
    original_indemnity TEXT,
    payment_brl REAL CHECK (payment_brl >= 0), cause TEXT,
    municipality_code TEXT, municipality TEXT, raw_proposal_date TEXT,
    insured_area_ha REAL, federal_subsidy_brl REAL
) STRICT;

INSERT INTO coffee_source
SELECT trim(ID_PROPOSTA), trim(NM_RAZAO_SOCIAL), trim(NR_APOLICE), trim(ANO_APOLICE),
       trim(SG_UF_PROPRIEDADE), replace(trim(VL_PREMIO_LIQUIDO), ',', '.'),
       replace(trim(VL_LIMITE_GARANTIA), ',', '.'),
       trim("VALOR_INDENIZAÇÃO"),
       replace(nullif(nullif(trim("VALOR_INDENIZAÇÃO"), '-'), ''), ',', '.'),
       nullif(nullif(trim(replace(EVENTO_PREPONDERANTE, char(160), ' '), char(9,10,13,32)), '-'), ''),
       nullif(nullif(trim(CD_GEOCMU), '-'), ''), nullif(nullif(trim(NM_MUNICIPIO_PROPRIEDADE), '-'), ''),
       trim(DT_PROPOSTA),
       replace(nullif(nullif(trim(NR_AREA_TOTAL), '-'), ''), ',', '.'),
       replace(nullif(nullif(trim(VL_SUBVENCAO_FEDERAL), '-'), ''), ',', '.')
FROM temp.sisser
WHERE trim(NM_CULTURA_GLOBAL) = 'Café' AND trim(ANO_APOLICE) BETWEEN '2016' AND '2024';
DROP TABLE temp.sisser;

-- Keep the original indemnity field to identify dashes. For the cause field, dashes and blanks map to NULL.
-- Preserve the official DEMAIS CAUSAS category.
BEGIN;
-- Recreate the derived policy table from the source, including when upgrading an existing database.
DROP TABLE IF EXISTS coffee_policies;
CREATE TABLE coffee_policies (
    proposal_id TEXT PRIMARY KEY CHECK (proposal_id <> ''),
    insurer TEXT NOT NULL CHECK (insurer <> ''),
    policy_number TEXT NOT NULL CHECK (policy_number <> ''),
    year INTEGER NOT NULL, state_code TEXT NOT NULL CHECK (length(state_code) = 2),
    premium_cents_per_policy INTEGER NOT NULL, sum_insured_cents INTEGER NOT NULL CHECK (sum_insured_cents > 0),
    original_indemnity TEXT,
    indemnity_cents INTEGER, cause TEXT,
    municipality_code TEXT CHECK (length(municipality_code) = 7 AND municipality_code NOT GLOB '*[^0-9]*'),
    municipality TEXT,
    proposal_date TEXT CHECK (proposal_date IS NULL OR
        (date(proposal_date, '+0 days') IS NOT NULL AND date(proposal_date, '+0 days') = proposal_date)),
    insured_area_ha REAL, federal_subsidy_cents INTEGER,
    UNIQUE (year, insurer, policy_number)
) STRICT;
-- DT_PROPOSTA is a calendar date (DD/MM/YYYY). A missing or invalid date stays unknown.
WITH parsed AS (
    SELECT *, CASE WHEN raw_proposal_date GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]'
              THEN substr(raw_proposal_date, 7, 4) || '-' || substr(raw_proposal_date, 4, 2)
                   || '-' || substr(raw_proposal_date, 1, 2) END AS iso_date
    FROM coffee_source
)
INSERT INTO coffee_policies
SELECT proposal_id, insurer, policy_number, year, state_code,
       CAST(round(premium_brl * 100) AS INTEGER),
       CAST(round(sum_insured_brl * 100) AS INTEGER), original_indemnity,
       CAST(round(payment_brl * 100) AS INTEGER), cause, municipality_code, municipality,
       CASE WHEN date(iso_date, '+0 days') = iso_date THEN iso_date END,
       insured_area_ha, CAST(round(federal_subsidy_brl * 100) AS INTEGER)
FROM parsed;
COMMIT;
DROP TABLE temp.coffee_source;
