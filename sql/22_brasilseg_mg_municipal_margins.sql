-- Allocate the 2024 portfolio's pricing headroom by property municipality, including a state reconciliation
-- row.
-- Keep each municipality's premiums and observed payments, and impute amounts only on policies with a dash.
WITH inputs(g, c, m) AS (VALUES (:expenses_pct, :commissions_pct, :margin_pct)),
loads AS (
    SELECT coalesce(g,15.0) AS expenses, coalesce(c,10.0) AS commissions, coalesce(m,5.0) AS target FROM inputs
),
control AS (
    SELECT *, CASE
        WHEN typeof(expenses) NOT IN ('real','integer') OR expenses NOT BETWEEN 0 AND 100
          OR typeof(commissions) NOT IN ('real','integer') OR commissions NOT BETWEEN 0 AND 100
          OR typeof(target) NOT IN ('real','integer') OR target NOT BETWEEN 0 AND 100
            THEN 'Enter numeric percentages between 0 and 100.'
        WHEN round(expenses+commissions+target,12) >= 100 THEN 'Combined loads must be below 100%.'
        ELSE 'OK' END AS validation
    FROM loads
),
locality AS (
    SELECT CASE WHEN municipality_code IS NULL THEN 'missing_code' ELSE 'municipality' END AS level,
           municipality_code, coalesce(group_concat(DISTINCT municipality), 'Unnamed') AS name,
           count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts,
           sum(premium_cents_per_policy) AS premium_cents, coalesce(sum(indemnity_cents),0) AS known_payments_cents
    FROM coffee_policies
    WHERE year = 2024 AND state_code = 'MG' AND insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
    GROUP BY municipality_code
),
geographies AS (
    SELECT * FROM locality
    UNION ALL
    SELECT 'state', NULL, 'MINAS GERAIS TOTAL', sum(policies), sum(reported), sum(positive_payments),
           sum(missing_amounts), sum(premium_cents), sum(known_payments_cents) FROM locality
),
rules AS (
    SELECT max(CASE WHEN rule='last_year' THEN missing_payment_frequency_pct END) AS reference_frequency,
           max(CASE WHEN rule='pooled_history' THEN missing_payment_frequency_pct END) AS pooled_frequency,
           max(CASE WHEN rule='last_year' THEN common_mean_payment_brl END) AS common_mean_payment
    FROM brasilseg_mg_premium_by_rule_2024
),
costs AS (
    SELECT a.*, v.*, r.*,
           premium_cents/100.0 AS premiums, known_payments_cents/100.0 AS known,
           missing_amounts * (reference_frequency/100.0) * common_mean_payment AS reference_imputed,
           missing_amounts * (pooled_frequency/100.0) * common_mean_payment AS pooled_imputed
    FROM geographies AS a CROSS JOIN control AS v CROSS JOIN rules AS r
),
balance AS (
    SELECT *, CASE WHEN validation='OK'
               THEN premiums*((100.0-round(expenses+commissions+target,12))/100.0) - known END AS before_imputation,
           CASE WHEN validation='OK' THEN 100.0-expenses-commissions END AS pct_after_expenses
    FROM costs
),
output AS (
    SELECT *, before_imputation - reference_imputed AS reference_headroom, before_imputation - pooled_imputed AS pooled_headroom
    FROM balance
)
SELECT level, municipality_code, name, validation, policies, reported, positive_payments, missing_amounts,
       round(100.0*missing_amounts/policies,2) AS missing_amount_pct, premiums AS recorded_net_premium_brl,
       known AS known_payments_brl, expenses AS expenses_pct, commissions AS commissions_pct, target AS target_margin_pct,
       round(reference_frequency,4) AS reference_frequency_pct, round(pooled_frequency,4) AS pooled_frequency_pct,
       round(common_mean_payment,2) AS common_mean_payment_brl, round(before_imputation,2) AS headroom_before_imputation_brl,
       round(reference_imputed,2) AS reference_imputed_brl, round(pooled_imputed,2) AS pooled_imputed_brl,
       round(reference_headroom,2) AS reference_headroom_brl, round(pooled_headroom,2) AS pooled_headroom_brl,
       round(pooled_imputed-reference_imputed,2) AS reduction_in_headroom_brl,
       round(pct_after_expenses-100.0*(known+reference_imputed)/nullif(premiums,0),4) AS reference_margin_pct,
       round(pct_after_expenses-100.0*(known+pooled_imputed)/nullif(premiums,0),4) AS pooled_margin_pct,
       CASE WHEN validation='OK' THEN reference_headroom >= 0 END AS meets_target_reference,
       CASE WHEN validation='OK' THEN pooled_headroom >= 0 END AS meets_target_pooled
FROM output
-- An optional municipality filter preserves the statewide comparison and its full exposure.
WHERE :municipality_code IS NULL OR level='state' OR municipality_code=cast(:municipality_code AS TEXT)
ORDER BY (level='state') DESC, pooled_headroom, municipality_code;
