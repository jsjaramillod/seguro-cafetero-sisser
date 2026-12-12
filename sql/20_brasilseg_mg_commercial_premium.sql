-- Commercial premium per policy and term for Brasilseg coffee coverage in Minas Gerais, 2024.
-- In an editor, use (NULL, NULL) for risk and (15, 10, 5) for loads. Enter 15 for 15%. All three percentages
-- apply to the commercial premium.
WITH risk_inputs(frequency_pct, mean_payment_brl) AS (
    VALUES (:frequency_pct, :mean_payment_brl)
),
load_inputs(expenses_pct, commissions_pct, margin_pct) AS (
    VALUES (:expenses_pct, :commissions_pct, :margin_pct)
),
risk AS (
    -- Use the same exposure, known payments and historical reference inputs as the pure premium calculator.
    SELECT b.policies, b.missing_amounts, b.known_payments_brl,
           coalesce(e.frequency_pct, b.missing_payment_frequency_pct) AS frequency,
           coalesce(e.mean_payment_brl, b.common_mean_payment_brl) AS mean_payment
    FROM brasilseg_mg_premium_by_rule_2024 AS b CROSS JOIN risk_inputs AS e
    WHERE b.rule = 'last_year'
),
costs AS (
    SELECT *, CASE
               WHEN typeof(frequency) NOT IN ('integer','real') OR frequency NOT BETWEEN 0 AND 100
                   THEN 'Invalid frequency. Enter a percentage between 0 and 100.'
               WHEN typeof(mean_payment) NOT IN ('integer','real') OR mean_payment NOT BETWEEN 0 AND 1.7976931348623157e308
                   THEN 'Invalid mean payment. Enter a finite, nonnegative amount.'
               ELSE 'OK' END AS risk_status,
           known_payments_brl + (missing_amounts * (frequency / 100.0)) * mean_payment AS indemnities
    FROM risk
),
pure AS (
    SELECT *, CASE WHEN risk_status = 'OK' AND indemnities <= 1.7976931348623157e308
                   THEN indemnities / nullif(policies, 0) END AS pure_premium
    FROM costs
),
loads AS (
    -- These default loads are illustrative. Enter zero to remove a load.
    SELECT coalesce(expenses_pct, 15.0) AS g, coalesce(commissions_pct, 10.0) AS c, coalesce(margin_pct, 5.0) AS m
    FROM load_inputs
),
steps(sort_order, scenario, expenses, commissions, margin) AS (
    SELECT 1, 'no_loads',           0.0, 0.0, 0.0
    UNION ALL SELECT 2, 'expenses_only',         g, 0.0, 0.0 FROM loads
    UNION ALL SELECT 3, 'expenses_and_commissions', g,   c, 0.0 FROM loads
    UNION ALL SELECT 4, 'quote',          g,   c,   m FROM loads
),
validation AS (
    SELECT p.*, s.*, round(expenses + commissions + margin, 12) AS total_load_pct,
           CASE
               WHEN risk_status <> 'OK' THEN risk_status
               WHEN pure_premium IS NULL THEN 'Unable to calculate a finite pure premium.'
               WHEN typeof(expenses) NOT IN ('integer','real') OR expenses NOT BETWEEN 0 AND 100
                   THEN 'Invalid expenses. Enter a percentage between 0 and 100.'
               WHEN typeof(commissions) NOT IN ('integer','real') OR commissions NOT BETWEEN 0 AND 100
                   THEN 'Invalid commission percentage. Enter a number between 0 and 100.'
               WHEN typeof(margin) NOT IN ('integer','real') OR margin NOT BETWEEN 0 AND 100
                   THEN 'Invalid margin. Enter a percentage between 0 and 100.'
               WHEN round(expenses + commissions + margin, 12) >= 100
                   THEN 'Expenses, commissions and margin must add up to less than 100%.'
               ELSE 'OK'
           END AS base_status
    FROM pure AS p CROSS JOIN steps AS s
),
price AS (
    SELECT *, CASE WHEN base_status = 'OK' THEN pure_premium / ((100.0 - total_load_pct) / 100.0) END AS commercial
    FROM validation
),
output AS (
    SELECT *, CASE WHEN commercial > 1.7976931348623157e308 THEN 'The commercial premium exceeds the SQLite numeric range.'
                   ELSE base_status END AS status
    FROM price
)
SELECT scenario, status, round(pure_premium, 2) AS pure_premium_brl_per_policy,
       expenses AS expenses_pct, commissions AS commissions_pct, margin AS margin_pct,
       CASE WHEN status = 'OK' THEN round(commercial, 2) END AS commercial_premium_brl_per_policy,
       CASE WHEN status = 'OK' THEN round(commercial * (expenses / 100.0), 2) END AS expenses_brl_per_policy,
       CASE WHEN status = 'OK' THEN round(commercial * (commissions / 100.0), 2) END AS commissions_brl_per_policy,
       CASE WHEN status = 'OK' THEN round(commercial * (margin / 100.0), 2) END AS margin_brl_per_policy,
       CASE WHEN status = 'OK' THEN round(commercial - pure_premium, 2) END AS total_load_brl_per_policy,
       frequency AS missing_payment_frequency_pct, mean_payment AS mean_payment_if_paid_brl
FROM output
ORDER BY sort_order;
