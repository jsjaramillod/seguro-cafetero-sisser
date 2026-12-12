-- Optional 2025 snapshot. Run after sql/rebuild.sql on the local coffee database.
.bail on
.mode csv
.separator ";"
.import --schema temp "|gzip -dc data/raw/sisser_2025.csv.gz | iconv -f ISO-8859-1 -t UTF-8" annual_source
BEGIN;
-- Keep the complete annual import in temporary storage and publish only grouped results.
CREATE TEMP TABLE annual_coffee (
    proposal_id TEXT NOT NULL PRIMARY KEY, policy_number TEXT NOT NULL UNIQUE,
    proposal_day TEXT NOT NULL, issue_day TEXT NOT NULL, end_day TEXT NOT NULL,
    municipality_code TEXT, area REAL, sum_insured_brl REAL NOT NULL CHECK (sum_insured_brl > 0),
    raw_amount TEXT, payment_brl REAL CHECK (payment_brl >= 0)
) STRICT;
INSERT INTO annual_coffee
SELECT trim(ID_PROPOSTA), trim(NR_APOLICE), trim(DT_PROPOSTA), trim(DT_APOLICE), trim(DT_FIM_VIGENCIA),
       nullif(nullif(trim(CD_GEOCMU), '-'), ''), replace(nullif(nullif(trim(NR_AREA_TOTAL), '-'), ''), ',', '.'),
       replace(trim(VL_LIMITE_GARANTIA), ',', '.'), trim("VALOR_INDENIZAÇÃO"),
       replace(nullif(nullif(trim("VALOR_INDENIZAÇÃO"), '-'), ''), ',', '.')
FROM annual_source WHERE trim(ANO_APOLICE) = '2025' AND trim(NM_CULTURA_GLOBAL) = 'Café'
  AND trim(SG_UF_PROPRIEDADE) = 'MG' AND trim(NM_RAZAO_SOCIAL) = 'BRASILSEG COMPANHIA DE SEGUROS';

CREATE TEMP TABLE ml_policies (
    proposal_id TEXT PRIMARY KEY, year INTEGER NOT NULL,
    proposal_date TEXT NOT NULL CHECK(date(proposal_date, '+0 days') IS proposal_date),
    municipality_code TEXT, insured_area_ha REAL, sum_insured_cents INTEGER NOT NULL, indemnity_cents INTEGER
) STRICT;
INSERT INTO ml_policies
SELECT proposal_id, 2025,
       substr(proposal_day, 7, 4) || '-' || substr(proposal_day, 4, 2) || '-' || substr(proposal_day, 1, 2),
       municipality_code, area, cast(round(sum_insured_brl * 100) AS INTEGER), cast(round(payment_brl * 100) AS INTEGER)
FROM annual_coffee;

-- The pinned file ends before the 2024 PAM release on 2025-09-11. Stop on a later vintage
-- until its calendar and municipal inputs are explicitly supplied.
CREATE TEMP TABLE snapshot_window (within_window INTEGER NOT NULL CHECK (within_window = 1));
INSERT INTO snapshot_window SELECT count(*) > 0 AND min(proposal_date) > '2023-09-14'
    AND max(proposal_date) <= '2025-09-11' FROM ml_policies;
CREATE TEMP VIEW ml_calendar AS SELECT * FROM pam_release_calendar;
CREATE TEMP VIEW ml_pam AS SELECT * FROM pam_coffee_mg;
.read sql/payment_frequency_feature_rows.sql
DROP TABLE IF EXISTS ml_payment_features_2025;
CREATE TABLE ml_payment_features_2025 AS SELECT * FROM temp.ml_feature_rows;
CREATE UNIQUE INDEX ml_payment_features_2025_proposal ON ml_payment_features_2025(proposal_id);
DROP TABLE IF EXISTS ml_2025_source_audit;
CREATE TABLE ml_2025_source_audit AS
SELECT (SELECT count(*) FROM annual_source) AS national_file_rows,
       (SELECT count(*) FROM annual_source WHERE trim("VALOR_INDENIZAÇÃO") = '-') AS national_dash_rows,
       count(*) AS cohort_policies, count(*) FILTER (WHERE raw_amount = '-') AS cohort_dash_rows,
       count(*) FILTER (WHERE payment_brl = 0) AS reported_zero_amounts,
       count(*) FILTER (WHERE payment_brl > 0) AS reported_positive_amounts,
       count(DISTINCT municipality_code) AS municipalities,
       (SELECT min(proposal_date) FROM ml_policies) AS first_proposal,
       (SELECT max(proposal_date) FROM ml_policies) AS last_proposal,
       min(substr(issue_day,7,4)||'-'||substr(issue_day,4,2)||'-'||substr(issue_day,1,2)) AS first_policy_issued,
       max(substr(issue_day,7,4)||'-'||substr(issue_day,4,2)||'-'||substr(issue_day,1,2)) AS last_policy_issued,
       min(substr(end_day,7,4)||'-'||substr(end_day,4,2)||'-'||substr(end_day,1,2)) AS first_coverage_end,
       max(substr(end_day,7,4)||'-'||substr(end_day,4,2)||'-'||substr(end_day,1,2)) AS last_coverage_end
FROM annual_coffee;
DROP VIEW temp.ml_feature_rows;
DROP VIEW temp.ml_pam;
DROP VIEW temp.ml_calendar;
DROP TABLE temp.snapshot_window;
DROP TABLE temp.ml_policies;
DROP TABLE temp.annual_coffee;
DROP TABLE temp.annual_source;
COMMIT;

.headers on
.mode csv
.once results/payment_frequency_2025_source_audit.csv
SELECT * FROM ml_2025_source_audit;
