-- Pure premium per policy and term for Brasilseg coffee coverage in Minas Gerais, 2024.
-- Bind the two parameters or edit the VALUES row. VALUES (10, 100000) assumes that 10% of missing policies pay
-- BRL 100,000 each on average. NULL keeps the historical reference for that input. For commercial pricing use
-- sql/20_brasilseg_mg_commercial_premium.sql.
WITH inputs(frequency_pct, mean_payment_brl) AS (
    VALUES (:frequency_pct, :mean_payment_brl)
),
rules AS (
    SELECT rule, missing_payment_frequency_pct, common_mean_payment_brl, pure_premium_brl_per_policy
    FROM brasilseg_mg_premium_by_rule_2024
),
reference_case AS (
    SELECT * FROM rules WHERE rule = 'last_year'
),
scenarios(sort_order, scenario, frequency, mean_payment) AS (
    SELECT 1, 'custom', coalesce(e.frequency_pct, r.missing_payment_frequency_pct),
           coalesce(e.mean_payment_brl, r.common_mean_payment_brl)
    FROM inputs AS e CROSS JOIN reference_case AS r
    UNION ALL
    SELECT 2, 'reference_2023', missing_payment_frequency_pct, common_mean_payment_brl FROM reference_case
    UNION ALL
    SELECT 3, 'no_additional_payments', 0.0, common_mean_payment_brl FROM reference_case
    UNION ALL
    SELECT 4, 'pooled_history', missing_payment_frequency_pct, common_mean_payment_brl
    FROM rules WHERE rule = 'pooled_history'
    UNION ALL
    SELECT 5, 'stress_2021', historical_frequency_pct, historical_mean_positive_payment_brl
    FROM brasilseg_mg_historical_benchmarks_2024 WHERE reference_year = 2021
),
base AS (
    SELECT e.*, b.policies, b.missing_amounts, b.reported_payments_cents / 100.0 AS known,
           r.pure_premium_brl_per_policy AS reference_premium,
           CASE
               WHEN typeof(frequency) NOT IN ('integer', 'real') OR frequency NOT BETWEEN 0 AND 100
                   THEN 'Invalid frequency. Enter a number between 0 and 100.'
               WHEN typeof(mean_payment) NOT IN ('integer', 'real') OR mean_payment NOT BETWEEN 0 AND 1.7976931348623157e308
                   THEN 'Invalid mean payment. Enter a finite, nonnegative amount.'
               ELSE 'OK'
           END AS validation
    FROM scenarios AS e CROSS JOIN brasilseg_mg_2024_pricing_inputs AS b CROSS JOIN reference_case AS r
),
costs AS (
    SELECT *, CASE WHEN validation = 'OK' THEN missing_amounts * (frequency / 100.0) END AS expected_payments
    FROM base
),
totals AS (
    SELECT *, expected_payments * mean_payment AS cost_of_missing_amounts,
           known + expected_payments * mean_payment AS total_cost
    FROM costs
),
quote AS (
    SELECT *, CASE WHEN total_cost > 1.7976931348623157e308 THEN 'The amount exceeds the SQLite numeric range.'
                   ELSE validation END AS status,
           total_cost / nullif(policies, 0) AS premium
    FROM totals
)
-- Keep the historical precision through the calculation, including the expected number of payments.
SELECT scenario, status, frequency AS missing_payment_frequency_pct, mean_payment AS mean_payment_if_paid_brl,
       policies, missing_amounts, known AS known_payments_brl,
       CASE WHEN status = 'OK' THEN round(expected_payments, 4) END AS expected_paid_missing_policies,
       CASE WHEN status = 'OK' THEN round(cost_of_missing_amounts, 2) END AS estimated_missing_payments_brl,
       CASE WHEN status = 'OK' THEN round(total_cost, 2) END AS expected_indemnities_brl,
       CASE WHEN status = 'OK' THEN round(premium, 2) END AS pure_premium_brl_per_policy,
       CASE WHEN status = 'OK' THEN round(premium - reference_premium, 2) END AS change_vs_reference_brl_per_policy
FROM quote
ORDER BY sort_order;
