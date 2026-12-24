-- Run through ml.claims_reconciliation. All three input tables are temporary.
-- The loader enforces both proposal and policy-number agreement before this join.
CREATE TEMP VIEW reconciled AS
SELECT p.proposal_id, p.policy_number,
       CASE WHEN o.proposal_id IS NULL THEN 'added'
            WHEN o.original_indemnity = '-' THEN 'dash'
            WHEN o.indemnity_cents = 0 THEN 'zero'
            ELSE 'positive' END AS original_status,
       CASE WHEN c.proposal_id IS NULL THEN 'absent'
            WHEN c.amount_cents IS NULL THEN 'unreported'
            WHEN c.amount_cents = 0 THEN 'zero'
            ELSE 'positive' END AS new_status,
       o.indemnity_cents AS original_cents, c.amount_cents AS new_cents,
       c.amount_cents - o.indemnity_cents AS change_cents,
       g.conditional_brl AS gamma_conditional_brl, g.expected_brl AS gamma_expected_brl
FROM new_policies AS p
LEFT JOIN original_cohort AS o USING (proposal_id, policy_number)
LEFT JOIN new_indemnities AS c USING (proposal_id, policy_number)
LEFT JOIN frozen_gamma AS g USING (proposal_id);

-- Keep sums NULL for cells in which that release supplies no numeric amount.
CREATE TEMP VIEW transitions AS
SELECT original_status, new_status, count(*) AS policies,
       sum(original_cents) / 100.0 AS original_amount_brl,
       sum(new_cents) / 100.0 AS new_amount_brl,
       sum(change_cents) / 100.0 AS comparable_change_brl,
       count(*) FILTER (WHERE change_cents > 0) AS increases,
       count(*) FILTER (WHERE change_cents < 0) AS decreases,
       count(*) FILTER (WHERE change_cents = 0) AS unchanged
FROM reconciled
GROUP BY original_status, new_status;

-- The same published subtotal appears twice. The forecast population changes.
CREATE TEMP VIEW dash_comparison AS
WITH populations(scope) AS (VALUES ('all_dashes'), ('matched_dashes')),
scored AS (
    SELECT scope, scenario, new_cents, payment_probability,
           CASE WHEN scenario = 'policy_gamma' THEN gamma_expected_brl
                ELSE payment_probability * mean_positive_brl END AS forecast_brl,
           CASE WHEN scenario = 'policy_gamma' THEN gamma_conditional_brl
                ELSE mean_positive_brl END AS conditional_brl
    FROM reconciled CROSS JOIN populations CROSS JOIN original_quotes
    WHERE original_status = 'dash'
      AND (scope = 'all_dashes' OR new_cents IS NOT NULL)
)
SELECT scope, scenario, count(*) AS forecast_policies, count(new_cents) AS published_outcomes,
       count(*) - count(new_cents) AS missing_outcomes,
       count(*) FILTER (WHERE new_cents = 0) AS published_zeros,
       count(*) FILTER (WHERE new_cents > 0) AS published_positive,
       count(*) * payment_probability AS expected_positive,
       sum(new_cents) / 100.0 AS published_indemnities_brl,
       round(sum(forecast_brl), 2) AS expected_indemnities_brl,
       round(sum(new_cents) / 100.0 - sum(forecast_brl), 2) AS published_minus_expected_brl,
       round(100.0 * (sum(new_cents) / 100.0 / nullif(sum(forecast_brl), 0) - 1), 4) AS excess_pct,
       round(avg(new_cents) FILTER (WHERE new_cents > 0) / 100.0, 2) AS published_mean_on_positives_brl,
       round(avg(conditional_brl) FILTER (WHERE new_cents > 0), 2) AS predicted_mean_on_same_positives_brl
FROM scored
GROUP BY scope, scenario, payment_probability;
