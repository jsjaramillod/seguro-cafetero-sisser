-- Loaded by app/reinsurance_value.py from the public aggregate files.
-- Input amounts are integer centavos. Carry the price comparison in 1/100
-- of a centavo because the grid uses whole percentage points.
WITH hurdle(cost_of_capital_pct) AS (
    VALUES (0), (5), (10), (15), (20), (25)
),
base AS (
    SELECT o.*, h.cost_of_capital_pct,
           b.profit_before_cover + o.recovery - o.quote AS profit,
           b.capital - o.capital AS released,
           b.profit_before_cover AS base_profit,
           b.capital AS base_capital
    FROM options o
    JOIN options b USING (scenario, rule, confidence_pct)
    CROSS JOIN hurdle h
    WHERE b.cover = 'none'
),
values_at_quote AS (
    SELECT *, 100 * profit - cost_of_capital_pct * capital AS value,
           100 * base_profit - cost_of_capital_pct * base_capital AS base_value,
           100.0 * profit / nullif(capital, 0) AS raroc,
           retained_tvar + quote <= target_budget AS fits_target
    FROM base
),
compared AS (
    SELECT *,
           rank() OVER (book ORDER BY value DESC) AS value_rank,
           rank() OVER (book ORDER BY raroc DESC) AS return_rank,
           max(value) OVER (book ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
                            EXCLUDE CURRENT ROW) AS rival,
           max(value) FILTER (WHERE fits_target) OVER (
               book ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
               EXCLUDE CURRENT ROW) AS feasible_rival
    FROM values_at_quote
    WINDOW book AS (PARTITION BY scenario, rule, confidence_pct, cost_of_capital_pct)
),
ceilings AS (
    SELECT *, value + 100 * quote AS before_price,
           value + 100 * quote - max(0, rival) AS max_bid,
           min(100 * (target_budget - retained_tvar),
               value + 100 * quote - max(0, coalesce(feasible_rival, 0))) AS constrained_bid
    FROM compared
)
SELECT scenario, rule, confidence_pct, cost_of_capital_pct, cover,
       quote / 100.0 AS premium_brl, recovery / 100.0 AS expected_recovery_brl,
       profit / 100.0 AS expected_profit_brl, capital / 100.0 AS capital_brl,
       released / 100.0 AS capital_released_brl,
       round(cost_of_capital_pct * capital / 10000.0, 2) AS capital_charge_brl,
       round(value / 10000.0, 2) AS economic_profit_brl,
       round((value - base_value) / 10000.0, 2) AS gain_vs_no_cover_brl,
       round(raroc, 6) AS raroc_pct, value_rank,
       CASE WHEN raroc IS NOT NULL THEN return_rank END AS raroc_rank,
       value >= 0 AS nonnegative_value, fits_target AS meets_tvar_margin,
       value >= 0 AND fits_target AND (feasible_rival IS NULL OR value >= feasible_rival)
           AS best_with_margin_and_hurdle,
       -- Floor nonnegative ceilings to whole centavos. A blank means infeasible or not applicable.
       CASE WHEN cover <> 'none' AND before_price >= base_value
            THEN ((before_price - base_value) / 100) / 100.0 END AS ceiling_vs_no_cover_brl,
       CASE WHEN cover <> 'none' AND before_price >= rival
            THEN ((before_price - rival) / 100) / 100.0 END AS ceiling_vs_best_rival_brl,
       CASE WHEN cover <> 'none' AND before_price >= 0 AND capital > 0
            THEN (before_price / 100) / 100.0 END AS ceiling_for_raroc_hurdle_brl,
       CASE WHEN cover <> 'none' AND max_bid >= 0
            THEN (max_bid / 100) / 100.0 END AS max_bid_brl,
       CASE WHEN cover <> 'none' AND constrained_bid >= 0
            THEN (constrained_bid / 100) / 100.0 END AS max_bid_with_margin_brl,
       CASE WHEN released > 0 THEN round(100.0 * (quote - recovery) / released, 6)
            END AS switch_vs_no_cover_pct
FROM ceilings
ORDER BY scenario, rule, confidence_pct, cost_of_capital_pct, value DESC, quote, cover;
