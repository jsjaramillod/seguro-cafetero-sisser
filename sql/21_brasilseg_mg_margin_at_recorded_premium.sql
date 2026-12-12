-- Compare four scenarios with the average recorded net premium for Brasilseg's 2024 Minas Gerais coffee
-- portfolio.
-- Bind the load parameters or edit the VALUES row. NULL uses the corresponding default load.
WITH inputs(g, c, m) AS (
    VALUES (:expenses_pct, :commissions_pct, :margin_pct)
),
loads AS (
    SELECT coalesce(g, 15.0) AS expenses, coalesce(c, 10.0) AS commissions, coalesce(m, 5.0) AS target
    FROM inputs
),
control AS (
    SELECT *, round(expenses + commissions + target, 12) AS total_load_pct,
           CASE WHEN typeof(expenses) NOT IN ('real','integer') OR expenses NOT BETWEEN 0 AND 100
                  OR typeof(commissions) NOT IN ('real','integer') OR commissions NOT BETWEEN 0 AND 100
                  OR typeof(target) NOT IN ('real','integer') OR target NOT BETWEEN 0 AND 100
                    THEN 'Enter numeric percentages between 0 and 100.'
                WHEN round(expenses + commissions + target, 12) >= 100
                    THEN 'Expenses, commissions and target margin must add up to less than 100%.'
                ELSE 'OK' END AS status
    FROM loads
),
base AS (
    SELECT policies, missing_amounts, reported_payments_cents / 100.0 AS known, premium_cents / 100.0 AS recorded_premiums
    FROM brasilseg_mg_2024_pricing_inputs
),
-- Read scenario costs at full precision from the existing analytical views.
rules AS (
    SELECT rule, missing_payment_frequency_pct, common_mean_payment_brl, expected_indemnities_brl
    FROM brasilseg_mg_premium_by_rule_2024
),
scenarios(sort_order, scenario, frequency, mean_payment, indemnities) AS (
    SELECT 1, 'no_additional_payments', 0.0, r.common_mean_payment_brl, b.known
    FROM base AS b CROSS JOIN rules AS r WHERE r.rule = 'last_year'
    UNION ALL
    SELECT 2, 'reference_2023', missing_payment_frequency_pct, common_mean_payment_brl, expected_indemnities_brl
    FROM rules WHERE rule = 'last_year'
    UNION ALL
    SELECT 3, 'pooled_history', missing_payment_frequency_pct, common_mean_payment_brl, expected_indemnities_brl
    FROM rules WHERE rule = 'pooled_history'
    UNION ALL
    SELECT 4, 'stress_2021', historical_frequency_pct, historical_mean_positive_payment_brl, total_expected_indemnities_brl
    FROM brasilseg_mg_historical_benchmarks_2024 WHERE reference_year = 2021
),
portfolio AS (
    SELECT e.*, b.*, v.*, b.recorded_premiums / nullif(b.policies, 0) AS price,
           e.indemnities / nullif(b.policies, 0) AS pure,
           CASE WHEN status = 'OK' THEN (100.0 - total_load_pct) / 100.0 END AS available_claim_share,
           CASE WHEN status = 'OK' THEN b.recorded_premiums * (1 - (expenses + commissions) / 100.0) - e.indemnities
                END AS portfolio_margin
    FROM scenarios AS e CROSS JOIN base AS b CROSS JOIN control AS v
),
comparison AS (
    SELECT *, pure / nullif(available_claim_share, 0) AS required,
           recorded_premiums * available_claim_share AS max_payments
    FROM portfolio
),
thresholds AS (
    SELECT *, CASE WHEN max_payments >= known AND missing_amounts > 0 AND mean_payment > 0
                   THEN min(1.0 * missing_amounts, (max_payments - known) / mean_payment) END AS max_payments_for_missing
    FROM comparison
)
SELECT scenario, status, policies, missing_amounts, round(price, 2) AS recorded_net_premium_brl_per_policy,
       round(pure, 2) AS pure_premium_brl_per_policy, expenses AS expenses_pct, commissions AS commissions_pct,
       target AS target_margin_pct, round(required, 2) AS required_commercial_premium_brl_per_policy,
       round(required - price, 2) AS required_minus_recorded_brl_per_policy,
       round(portfolio_margin / nullif(policies, 0), 2) AS scenario_margin_brl_per_policy,
       round(100.0 * portfolio_margin / nullif(recorded_premiums, 0), 4) AS scenario_margin_pct,
       CASE WHEN status = 'OK' THEN indemnities <= max_payments END AS meets_target,
       round(max_payments / nullif(policies, 0), 2) AS max_pure_premium_for_target_brl_per_policy,
       round(max_payments - known, 2) AS budget_for_missing_payments_brl,
       round(frequency, 4) AS scenario_frequency_pct, round(mean_payment, 2) AS mean_payment_if_paid_brl,
       round(100.0 * max_payments_for_missing / nullif(missing_amounts, 0), 4) AS max_frequency_for_target_pct,
       cast(max_payments_for_missing AS integer) AS max_paid_policies_with_dash
FROM thresholds
ORDER BY sort_order;
