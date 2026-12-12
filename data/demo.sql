-- Annual aggregates for Brasilseg coffee policies in Minas Gerais. The source query in data/README.md
-- reproduces the counts and integer-cent sums.
CREATE TEMP TABLE annual_demo_cohorts (
    year INTEGER PRIMARY KEY,
    policies INTEGER, reported INTEGER, positive_payments INTEGER, missing_amounts INTEGER,
    premium_cents INTEGER, payment_cents INTEGER
);
INSERT INTO annual_demo_cohorts VALUES
    (2021, 3642, 706, 414, 2936, 4490772134, 7063160067),
    (2022, 1574, 152, 86, 1422, 3354271427, 1020255973),
    (2023, 1410, 965, 33, 445, 4039936278, 265312426),
    (2024, 2688, 1823, 199, 865, 6974063824, 1665967534);

-- Expose the same historical reference fields used by the full pricing query.
CREATE TEMP VIEW brasilseg_mg_premium_by_rule_2024 AS
SELECT 'last_year' AS rule, current_cohort.policies, current_cohort.missing_amounts,
       current_cohort.payment_cents / 100.0 AS known_payments_brl,
       current_cohort.premium_cents / 100.0 AS net_premiums_brl,
       100.0 * (1.0 * prior_year.positive_payments / prior_year.reported) AS missing_payment_frequency_pct,
       (SELECT sum(payment_cents) / (100.0 * sum(positive_payments))
        FROM annual_demo_cohorts WHERE year BETWEEN 2021 AND 2023) AS common_mean_payment_brl
FROM annual_demo_cohorts AS current_cohort CROSS JOIN annual_demo_cohorts AS prior_year
WHERE current_cohort.year = 2024 AND prior_year.year = 2023;
