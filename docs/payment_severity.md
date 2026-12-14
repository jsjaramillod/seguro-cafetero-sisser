# How large is the indemnity when a Brasilseg coffee policy pays?

**The policy-only Gamma GLM was the better estimate of positive payment amounts across the 2022–2024 Minas Gerais cohorts.** Its mean absolute error per paid policy was BRL 79,014, a 12.8% reduction from BRL 90,571 using the previous year’s average payment. Its mean absolute error in the annual total fell by 52.8%, from BRL 2.13 million to BRL 1.01 million. The previous-year mean was closer to the 2024 total. [Summary scores](../results/payment_severity_summary.csv)

## What happened in each year

All figures in the last four columns are **millions of nominal BRL**. Each projection sums predicted indemnities for the same policies that ultimately recorded a positive payment. This isolates severity and holds the number and identity of paid policies fixed.

| Policy year | Positive policies used to train | Positive policies evaluated | Recorded total | Previous-year mean forecast | Policy Gamma forecast | Policy + IBGE Gamma forecast |
|---|---:|---:|---:|---:|---:|---:|
| 2022 | 414 | 86 | 10.20 | 14.67 | 11.61 | 12.69 |
| 2023 | 86 | 33 | 2.65 | 3.91 | 3.25 | 1.94 |
| 2024 | 33 | 199 | 16.66 | 16.00 | 15.64 | 34.07 |

The policy Gamma model came closer to the annual total in 2022 and 2023 than the previous-year mean. In 2024 the 33 payments used for training averaged BRL 80,398, close to the realized mean of BRL 83,717. The policy Gamma predicted an average of BRL 78,615. Both underestimated the total, by BRL 0.66 million for the benchmark and BRL 1.02 million for Gamma. Their 2024 errors per paid policy were nearly identical on the absolute-error measure (BRL 69,520 and BRL 69,479, respectively). [Observed and predicted means, totals and scores by year](../results/payment_severity_by_year.csv)

## Accuracy across the 318 paid policies

| Method | Mean absolute error per policy (BRL) | Root mean squared error per policy (BRL) | Mean Gamma deviance | Mean absolute annual total error (BRL) |
|---|---:|---:|---:|---:|
| Previous-year arithmetic mean | 90,571 | 150,127 | 1.577 | 2,130,683 |
| Gamma GLM, policy terms | **79,014** | **141,426** | **1.448** | **1,005,336** |
| Gamma GLM, policy terms and IBGE | 116,256 | 162,908 | 1.760 | 6,869,532 |

The first three scores give each paid policy equal weight. Absolute error measures the typical miss in BRL, squared error gives large misses more weight, and Gamma deviance evaluates the conditional mean on a scale relative to the size of the payment. The final column takes the absolute error of each year’s total before averaging the three years equally. Lower is better for each score. [Full-precision results](../results/payment_severity_summary.csv)

## What this changes for underwriting

I would use the policy Gamma as a **severity estimate conditional on a payment** and keep the prior-year mean as a benchmark. The IBGE variant roughly doubled the recorded 2024 total after training on just 33 positive outcomes. I would validate the policy model against another cohort with dated claim outcomes before applying it to unresolved policies. The calculator’s BRL 156,636.56 severity assumption pools positive payments across 2021–2023. This backtest compared the GLM with a one-year benchmark. Applying either method to a full quote also requires a payment probability and an assumption about how reported experience transfers to policies with a dash. [Pricing case](../portfolio/pricing_case.md) · [Treatment of missing amounts](missing_indemnity_amounts.md)

## How to reproduce the comparison

- **Outcome and split.** Use the positive, policy-level indemnity recorded in SISSER, converted from centavos to nominal BRL. The 318 test policies account for BRL 29,515,359.33. Explicit zeros and unknown amounts are excluded from training and evaluation. Train only on the immediately preceding policy-year cohort and verify that its last proposal predates the first test proposal. SISSER lacks dated settlement histories, so eventual training amounts may have become known later. [Severity sample SQL](../sql/30_positive_payment_severity.sql) · [Source and extract](../data/README.md)
- **Benchmark and model.** The benchmark assigns every test policy the arithmetic mean positive payment of the training cohort. The main Gamma GLM uses insured hectares and BRL insured per hectare. A log link gives a positive conditional mean. The sensitivity model adds municipal coffee yield and nominal production value per tonne from the latest PAM edition published before the proposal. Both specifications log positive predictor values, impute missing values with training medians and standardize on training data. The L2 penalty is fixed at 1 across all folds. For numerical stability, the fit expresses the payment in units of the training mean and converts predictions back to BRL. [Model implementation](../ml/payment_severity.py) · [Proposal-date economic inputs](payment_frequency_ml.md)
- **Amount checks.** The underlying SISSER extract reconciles to the counts and totals above to the cent. Three positive indemnities in 2023 and sixteen in 2024 exceed the recorded sum insured. All nineteen entered the evaluation at their reported amounts. The outcome measures the recorded indemnity per policy across its term. [SISSER field conversion](../sql/00_load_coffee.sql)

From the project root, use the rebuilt historical SQLite database and the pinned Python 3.12 ML environment. These commands regenerate the two aggregate result tables and run the synthetic tests for the backtest. [Database setup](../data/README.md) · [Python environment setup](payment_frequency_ml.md#reproduce-the-comparison)

```sh
.venv/bin/python -m ml.payment_severity
.venv/bin/python -m unittest discover -s tests -p 'test_ml_payment_severity.py'
```
