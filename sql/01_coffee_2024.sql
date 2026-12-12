-- Coffee policies written in 2024 by property state. The shared import distinguishes missing values from zeros
-- and stores BRL amounts in cents.
-- Run from the project root: sqlite3 data/derived/coffee.sqlite < sql/01_coffee_2024.sql
.bail on

-- Select policies from the 2024 underwriting cohort.
BEGIN;
DROP TABLE IF EXISTS coffee_by_state_2024;
DROP TABLE IF EXISTS coffee_policies_2024;
CREATE TABLE coffee_policies_2024 (
    proposal_id TEXT NOT NULL PRIMARY KEY CHECK (proposal_id <> ''),
    insurer TEXT NOT NULL CHECK (insurer <> ''),
    policy_number TEXT NOT NULL CHECK (policy_number <> ''),
    state_code TEXT NOT NULL CHECK (length(state_code) = 2),
    premium_cents_per_policy INTEGER NOT NULL,
    indemnity_cents INTEGER,
    UNIQUE (insurer, policy_number)
);

INSERT INTO coffee_policies_2024
SELECT proposal_id, insurer, policy_number, state_code, premium_cents_per_policy, indemnity_cents
FROM coffee_policies WHERE year = 2024;

-- SUM ignores NULL amounts and returns NULL when every amount in a state is missing. COUNT(*) includes every
-- issued policy.
CREATE TABLE coffee_by_state_2024 AS
SELECT state_code,
       count(*) AS policies,
       sum(premium_cents_per_policy) / 100.0 AS premiums_brl,
       sum(indemnity_cents) / 100.0 AS reported_indemnities_brl,
       count(*) - count(indemnity_cents) AS policies_missing_indemnity
FROM coffee_policies_2024
GROUP BY state_code;
COMMIT;

-- Export the state totals in BRL rounded to two decimal places.
.headers on
.mode csv
.once results/coffee_by_state_2024.csv
SELECT state_code, policies,
       printf('%.2f', premiums_brl) AS premiums_brl,
       CASE WHEN reported_indemnities_brl IS NOT NULL
            THEN printf('%.2f', reported_indemnities_brl)
       END AS reported_indemnities_brl,
       policies_missing_indemnity
FROM coffee_by_state_2024
ORDER BY policies DESC, state_code;

-- Reconcile against the cohort records. The extract contains 9,527 policies, BRL 179,836,083.98 in premiums,
-- BRL 52,396,647.30 in reported payments and 6,144 missing amounts. The PSR report dated January 5, 2025
-- recorded 9,625 policies and BRL 180,607,919 in premiums.
.mode column
SELECT count(*) AS policies,
       sum(premium_cents_per_policy) / 100.0 AS premiums_brl,
       sum(indemnity_cents) / 100.0 AS reported_indemnities_brl,
       count(*) - count(indemnity_cents) AS missing
FROM coffee_policies_2024;
