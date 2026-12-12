-- Each run prices one scenario for Brasilseg coffee policies written in Minas Gerais in 2024.
-- Example: VALUES (30, NULL, 15, 10, 5) uses a 30% payment frequency for missing outcomes.
-- Input order is payment frequency (%), mean amount if paid (BRL), expenses (%), commissions (%) and target
-- margin (%).
-- NULL retains the reference value for an input. All three commercial loads are shares of the final premium.
WITH inputs(f, s, g, c, m) AS (
    VALUES (:frequency_pct, :mean_payment_brl, :expenses_pct, :commissions_pct, :margin_pct)
),
base AS (
    SELECT b.policies, b.missing_amounts, b.known_payments_brl AS known, b.net_premiums_brl AS recorded_premiums,
           coalesce(e.f,b.missing_payment_frequency_pct) AS frequency, coalesce(e.s,b.common_mean_payment_brl) AS mean_payment,
           coalesce(e.g,15.0) AS expenses, coalesce(e.c,10.0) AS commissions, coalesce(e.m,5.0) AS target
    FROM brasilseg_mg_premium_by_rule_2024 AS b CROSS JOIN inputs AS e WHERE b.rule='last_year'
),
control AS (
    SELECT *, round(expenses+commissions+target,12) AS total_load_pct,
           CASE WHEN typeof(frequency) NOT IN ('integer','real') OR frequency NOT BETWEEN 0 AND 100
                    THEN 'Frequency must be a number between 0 and 100.'
                WHEN typeof(mean_payment) NOT IN ('integer','real') OR mean_payment NOT BETWEEN 0 AND 1.7976931348623157e308
                    THEN 'Mean payment must be a finite, nonnegative amount.'
                WHEN typeof(expenses) NOT IN ('integer','real') OR expenses NOT BETWEEN 0 AND 100
                    THEN 'Expenses must be a percentage between 0 and 100.'
                WHEN typeof(commissions) NOT IN ('integer','real') OR commissions NOT BETWEEN 0 AND 100
                    THEN 'Commission must be a percentage between 0 and 100.'
                WHEN typeof(target) NOT IN ('integer','real') OR target NOT BETWEEN 0 AND 100
                    THEN 'Target margin must be a percentage between 0 and 100.'
                WHEN round(expenses+commissions+target,12)>=100
                    THEN 'Expenses, commissions and margin must add up to less than 100%.'
                WHEN policies<=0 OR recorded_premiums<=0 THEN 'Positive exposure and recorded premium are required.'
                ELSE 'OK' END AS input_validation
    FROM base
),
costs AS (
    SELECT *, CASE WHEN input_validation='OK' THEN known+missing_amounts*(frequency/100.0)*mean_payment END AS indemnities
    FROM control
),
measures AS (
    SELECT *, indemnities / policies AS pure, recorded_premiums / policies AS recorded_price,
           (100.0-total_load_pct)/100.0 AS available_claim_share,
           100.0-expenses-commissions-(indemnities/recorded_premiums)*100.0 AS estimated_margin
    FROM costs
),
quote AS (
    SELECT *, pure/nullif(available_claim_share,0) AS commercial
    FROM measures
),
output AS (
    SELECT *, CASE WHEN input_validation<>'OK' THEN input_validation
                   WHEN commercial IS NULL OR commercial>1.7976931348623157e308 OR indemnities>1.7976931348623157e308
                     THEN 'The amount exceeds the numeric range.'
                   ELSE 'OK' END AS status
    FROM quote
)
SELECT status,
       CASE WHEN status='OK' THEN round(pure,2) END AS pure_premium_brl,
       CASE WHEN status='OK' THEN round(commercial,2) END AS commercial_premium_brl,
       round(recorded_price,2) AS recorded_premium_brl,
       CASE WHEN status='OK' THEN round(commercial-recorded_price,2) END AS price_gap_brl,
       CASE WHEN status='OK' THEN round(estimated_margin,4) END AS margin_at_recorded_premium_pct,
       CASE WHEN status='OK' THEN indemnities<=recorded_premiums*available_claim_share END AS meets_target,
       frequency AS missing_payment_frequency_pct, mean_payment AS mean_payment_brl,
       expenses AS expenses_pct, commissions AS commissions_pct, target AS target_margin_pct,
       policies, missing_amounts, known AS known_payments_brl,
       CASE WHEN status='OK' THEN round(indemnities,2) END AS expected_indemnities_brl
FROM output;
