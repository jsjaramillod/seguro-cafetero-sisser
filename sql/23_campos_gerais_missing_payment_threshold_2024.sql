-- Brasilseg coffee policies written in 2024 in Campos Gerais (3111606).
-- Bind :mean_payment_brl for a custom scenario or set :show_limits to 1 for the maximum severity at each
-- payment count.
WITH RECURSIVE portfolio AS (
    SELECT year, municipality_code, premium_cents_per_policy, indemnity_cents, original_indemnity
    FROM coffee_policies WHERE insurer='BRASILSEG COMPANHIA DE SEGUROS'
      AND state_code='MG' AND year BETWEEN 2021 AND 2024
),
base AS (
    SELECT count(*) AS policies, count(indemnity_cents) AS reported,
           count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
           count(*) FILTER (WHERE original_indemnity='-') AS missing_amounts,
           sum(premium_cents_per_policy) AS premium_cents, sum(indemnity_cents) AS known_cents
    FROM portfolio WHERE year=2024 AND municipality_code='3111606'
),
budget AS (
    -- Expenses of 15%, commissions of 10% and a 5% target margin leave 70% for indemnities. The internal budget
    -- is in tenths of a cent and can therefore have three decimal places in BRL.
    SELECT *, 7*premium_cents - 10*known_cents AS budget_tenths_of_cent FROM base
),
counts(k) AS (
    VALUES (0) UNION ALL SELECT k+1 FROM counts WHERE k < (SELECT missing_amounts FROM base)
),
positives AS (
    SELECT 'campos_gerais' AS area, year, indemnity_cents AS amount_cents
    FROM portfolio WHERE municipality_code='3111606' AND indemnity_cents > 0
    UNION ALL
    SELECT 'minas_gerais', year, indemnity_cents
    FROM portfolio WHERE year < 2024 AND indemnity_cents > 0
),
-- Round the displayed means only. Use each source's total cents and positive payment count for threshold tests.
means(area, period, source_n, amount_sum_cents, divisor, target_k, custom_mean) AS (
    SELECT area, cast(year AS TEXT), count(*), sum(amount_cents), count(*), NULL, NULL
    FROM positives WHERE coalesce(:show_limits,0)=0 GROUP BY area, year
    UNION ALL
    SELECT area, '2021-2023', count(*), sum(amount_cents), count(*), NULL, NULL
    FROM positives WHERE year<2024 AND coalesce(:show_limits,0)=0 GROUP BY area
    UNION ALL
    SELECT 'custom', 'assumption', NULL, NULL, NULL, NULL, :mean_payment_brl
    WHERE :mean_payment_brl IS NOT NULL AND coalesce(:show_limits,0)=0
    UNION ALL
    -- Integer division gives the largest whole-cent mean consistent with at least k payments and the target
    -- margin.
    SELECT 'limit_by_count', '2024', NULL, budget_tenths_of_cent / (10*k), 1, k, NULL
    FROM budget CROSS JOIN counts WHERE :show_limits=1 AND k>0 AND budget_tenths_of_cent>=0
),
scenarios AS (
    SELECT b.*, m.*, CASE WHEN area='custom' THEN custom_mean ELSE amount_sum_cents / (100.0*divisor) END AS mean_brl,
           CASE WHEN area='custom' AND (typeof(custom_mean) NOT IN ('integer','real')
                       OR custom_mean<=0 OR custom_mean>1.7976931348623157e308)
                THEN 'Enter a finite, positive mean payment in Brazilian reais.'
                WHEN budget_tenths_of_cent<0 THEN 'Known payments already exceed the claims budget for the target margin.'
                ELSE 'OK' END AS status
    FROM budget b CROSS JOIN means m
),
thresholds AS (
    SELECT e.*, (SELECT max(k) FROM counts
         WHERE e.status='OK' AND (k=0
           OR (e.area='custom' AND e.mean_brl <= e.budget_tenths_of_cent / (1000.0*nullif(k,0)))
           OR (e.area<>'custom' AND 10*k*e.amount_sum_cents <= e.budget_tenths_of_cent*e.divisor))
    ) AS k_max
    FROM scenarios e
),
result AS (
    SELECT *, CASE WHEN k_max<missing_amounts THEN k_max+1 END AS next_k FROM thresholds
)
SELECT area, period, source_n AS source_positive_payments, target_k AS count_evaluated,
       status, policies, reported, positive_payments, missing_amounts, premium_cents/100.0 AS net_premium_brl,
       known_cents/100.0 AS known_payments_brl, budget_tenths_of_cent/1000.0 AS missing_claims_budget_brl,
       CASE WHEN status='OK' AND area='custom' THEN mean_brl
            WHEN status='OK' THEN round(mean_brl,2) END AS mean_payment_brl,
       k_max AS max_paid_missing_policies, round(100.0*k_max/nullif(missing_amounts,0),2) AS paid_share_of_missing_pct,
       round(75.0-((known_cents/100.0+k_max*mean_brl)/(premium_cents/100.0))*100,4) AS margin_at_max_count_pct,
       next_k AS first_count_below_target,
       round(75.0-((known_cents/100.0+next_k*mean_brl)/(premium_cents/100.0))*100,4) AS margin_with_one_more_pct
FROM result
ORDER BY CASE area WHEN 'custom' THEN 1 WHEN 'campos_gerais' THEN 2 WHEN 'minas_gerais' THEN 3 ELSE 4 END,
         target_k, CASE WHEN period='2021-2023' THEN 0 ELSE 1 END, period;
