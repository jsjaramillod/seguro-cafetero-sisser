-- Run after SQL 32 via ml.reconciled_pricing_2024. The original quote supplies
-- the expense, commission and margin assumptions. Keep the original premium base.
CREATE TEMP TABLE reconciled_costs AS
WITH rules(rule) AS (
    VALUES ('original_first'), ('latest_first'), ('higher_amount')
),
selected AS (
    SELECT rule, gamma_expected_brl,
           CASE WHEN original_cents IS NULL THEN new_cents
                WHEN new_cents IS NULL THEN original_cents
                WHEN rule = 'original_first' THEN original_cents
                WHEN rule = 'latest_first' THEN new_cents
                ELSE max(original_cents, new_cents) END AS amount_cents
    FROM reconciled CROSS JOIN rules
    WHERE original_status <> 'added'
),
totals AS (
    SELECT rule, count(*) AS policies, count(*) FILTER (WHERE amount_cents > 0) AS positive_policies,
           count(*) FILTER (WHERE amount_cents = 0) AS zero_policies,
           count(*) FILTER (WHERE amount_cents IS NULL) AS unresolved,
           coalesce(sum(amount_cents), 0) / 100.0 AS selected_brl,
           sum(CASE WHEN amount_cents IS NULL THEN gamma_expected_brl ELSE 0 END) AS gamma_extra_brl
    FROM selected GROUP BY rule
)
SELECT t.*, b.net_premiums_brl, b.expected_indemnities_brl AS original_estimate_brl,
       q.expenses_pct, q.commissions_pct, q.target_margin_pct,
       q.missing_payment_frequency_pct / 100.0 AS frequency, q.mean_payment_brl AS pooled_mean_brl,
       (100.0 - q.expenses_pct - q.commissions_pct - q.target_margin_pct) AS claims_budget_pct,
       -- Whole-cent premiums times a whole percentage give four exact decimal places.
       round(b.net_premiums_brl * (100.0 - q.expenses_pct - q.commissions_pct - q.target_margin_pct) / 100.0, 4)
           AS claims_budget_brl
FROM totals AS t CROSS JOIN original_price AS q CROSS JOIN brasilseg_mg_premium_by_rule_2024 AS b
WHERE b.rule = 'last_year';

-- The threshold counts all further payments on unresolved policies, before any imputation.
CREATE TEMP VIEW reconciled_margin_limits AS
WITH capacity AS (
    SELECT *, round(claims_budget_brl - selected_brl, 4) AS remaining_brl
    FROM reconciled_costs
),
limits AS (
    SELECT *, CASE WHEN remaining_brl >= 0
                   THEN min(unresolved, cast(remaining_brl / pooled_mean_brl AS INTEGER)) END AS max_paid
    FROM capacity
),
boundaries AS (
    SELECT *, CASE WHEN max_paid IS NULL THEN 0 WHEN max_paid < unresolved THEN max_paid + 1 END AS first_below
    FROM limits
)
SELECT rule, policies, positive_policies, zero_policies, unresolved, selected_brl,
       net_premiums_brl, expenses_pct, commissions_pct, target_margin_pct, claims_budget_brl,
       round(claims_budget_brl / policies, 2) AS pure_ceiling_brl_per_policy,
       remaining_brl AS available_for_unresolved_brl, pooled_mean_brl,
       max_paid AS max_paid_at_target,
       round(100 - expenses_pct - commissions_pct - 100 * (selected_brl + max_paid * pooled_mean_brl)
             / net_premiums_brl, 4) AS margin_at_max_pct,
       first_below AS first_below_target,
       round(100 - expenses_pct - commissions_pct - 100 * (selected_brl + first_below * pooled_mean_brl)
             / net_premiums_brl, 4) AS first_below_margin_pct,
       CASE WHEN remaining_brl >= 0 THEN min(100.0, 100.0 * remaining_brl / pooled_mean_brl / nullif(unresolved, 0)) END
           AS max_expected_frequency_pct
FROM boundaries;

CREATE TEMP VIEW reconciled_prices AS
WITH assumptions(scenario, stress_frequency) AS (
    VALUES ('no_further_payments', 0.0), ('pooled_mean', NULL), ('policy_gamma', NULL),
           ('stress_15pct', 0.15), ('stress_30pct', 0.30)
),
scenarios AS (
    SELECT c.*, scenario, coalesce(stress_frequency, frequency) AS probability
    FROM reconciled_costs AS c CROSS JOIN assumptions
),
estimates AS (
    SELECT *, CASE WHEN scenario = 'policy_gamma' THEN gamma_extra_brl
                   ELSE unresolved * probability * pooled_mean_brl END AS additional_brl
    FROM scenarios
),
cost AS (
    SELECT *, selected_brl + additional_brl AS total_brl FROM estimates
)
SELECT rule, scenario, policies, unresolved, selected_brl, 100.0 * probability AS unresolved_frequency_pct,
       unresolved * probability AS expected_additional_paid, round(additional_brl, 2) AS expected_additional_brl,
       round(total_brl, 2) AS expected_indemnities_brl, round(total_brl / policies, 2) AS pure_brl_per_policy,
       round((total_brl - original_estimate_brl) / policies, 2) AS change_vs_original_brl_per_policy,
       round(total_brl * 100.0 / claims_budget_pct / policies, 2) AS required_commercial_brl_per_policy,
       round(net_premiums_brl / policies, 2) AS recorded_brl_per_policy,
       100.0 - expenses_pct - commissions_pct - 100.0 * total_brl / net_premiums_brl AS estimated_margin_pct,
       target_margin_pct, round(claims_budget_brl - total_brl, 2) AS headroom_brl,
       total_brl <= claims_budget_brl AS meets_target
FROM cost;
