# Can municipal coffee data improve payment-frequency estimates?

**The logistic regression with IBGE data came closest to the annual number of paid policies in two of three test years.** Across 2,940 Brasilseg coffee policies in Minas Gerais with reported outcomes, its mean absolute annual count error was **43.3 policies**, compared with **217.6** for the previous-year frequency. In 2024 it predicted 132.2 paid policies against 199 observed. I would use it as a challenger to the current pricing assumption and verify it on a later cohort with dated claim records before changing the calculator. [Annual predictions](../results/payment_frequency_ml_by_year.csv) · [Model comparison](../results/payment_frequency_ml_summary.csv)

A subsequent sensitivity test measures how much of this advantage depends on out-of-range coffee unit values. [Price stability analysis](payment_frequency_price_stability.md)

The 2025 follow-up applies these same specifications to the next available SISSER cohort. [2025 forecasts and outcome availability](payment_frequency_2025.md)

## Predictions on held-out cohorts

Each prediction is the sum of policy payment probabilities, so expected counts can be fractional. The target is a policy with a positive indemnity during its term. Each policy counts at most once.

| Policy year | Policies with a reported outcome | Observed paid | Previous-year frequency | Logistic using policy data | Logistic using policy and IBGE data |
|---|---:|---:|---:|---:|---:|
| 2022 | 152 | 86 | **89.1** | 63.0 | 44.8 |
| 2023 | 965 | 33 | 546.0 | 541.5 | **54.8** |
| 2024 | 1,823 | 199 | 62.3 | 61.5 | **132.2** |

| Method | Mean absolute annual count error | Pooled Brier score |
|---|---:|---:|
| Previous-year frequency | 217.6 | 0.1801 |
| Logistic using policy data | 223.0 | 0.1823 |
| Logistic using policy and IBGE data | **43.3** | **0.0891** |

The primary metric gives each test year equal weight and takes the absolute count error before averaging. An overestimate in one year cannot cancel an underestimate in another. The Brier score averages the squared difference between each policy’s predicted probability and its observed 0/1 outcome. It gives each reported policy equal weight. Lower is better on both measures. [Metric and model code](../ml/payment_frequency.py)

## What the models could use

- **Previous-year frequency.** For each test policy, use the share of known outcomes with a positive payment in the immediately preceding underwriting cohort. An explicit zero counts as a known outcome. A dash remains unknown.
- **Policy-only logistic regression.** Use insured hectares and sum insured in BRL per insured hectare as underwriting characteristics. These inputs come from issued records, which serve as proxies for the terms proposed.
- **Policy and IBGE logistic regression.** Add municipal coffee yield (tonnes per harvested hectare) and implied unit value (nominal BRL per tonne). Select the latest PAM release published strictly before the policy’s proposal date, using the seven-digit property municipality code. Only two of the 2,940 evaluation policies lacked a complete pair of economic values. They remained in the comparison. [SQL feature preparation](../sql/27_payment_frequency_features.sql) · [IBGE inputs and release calendar](../data/ibge/README.md)

All three methods use **only the immediately preceding cohort** for training. The first fit uses 2021, the first cohort with both positive payments and reported zeros. Both regressions apply a natural log to positive inputs, impute missing log values with training medians, standardize using training data and fit an L2-penalized logistic regression with fixed regularization (`C=1`). A feature completely missing in training is constant after imputation and contributes no learned effect. Each policy has equal weight. We use probabilities directly, with no classification threshold or tuning on the test years. The outcome and cause of loss, premiums and final subsidies are excluded from the predictors. [Logistic regression implementation](https://scikit-learn.org/1.5/modules/generated/sklearn.linear_model.LogisticRegression.html)

## What the result means for pricing

**Most of the improvement came in 2023.** The 2022 training sample contained only 152 reported policies, of which 86 had a payment. Its municipal unit values ranged from BRL 7,550 to BRL 8,774 per tonne. Of the 964 test policies with a unit value in 2023, **963 fell outside that training range**. The economic model’s expected count was much closer, but it achieved that result while extrapolating. In 2024, 1,226 of 1,822 observed unit values were outside the previous range, and the model underestimated paid policies by 66.8. These results warrant monitoring both the level of coffee prices and the composition of the reported portfolio. [Cohort coverage and price ranges](../results/payment_frequency_ml_cohorts.csv)

**The evaluation is conditional on a reported indemnity amount.** Reporting coverage was 19.38% in 2021, 9.66% in 2022, 68.44% in 2023 and 67.82% in 2024. Performance among policies with unknown payments remains unmeasured, including the 865 dashes in 2024. The pricing calculator continues to expose that frequency as a scenario assumption. [Treatment of missing amounts](missing_indemnity_amounts.md)

**This is a retrospective check.** All scored proposals postdate the training proposals in their fold. SISSER provides the eventual amount in the extract and lacks dated payment or closure histories, so some training outcomes could still have been open when the next proposals arrived. IBGE publication dates establish the eligible survey year, while subsequent revisions may have changed the municipal figures. A prospective test would freeze both inputs and claim status at each valuation date, then compare the predictions with outcomes at a common development age.

## Reproduce the comparison

The public repository contains the three aggregate result tables, normalized IBGE data and synthetic tests. Building the local feature table requires the historical SISSER extract. From the project root, use Python 3.12 for the optional model dependencies. The pricing demo still runs with the standard library. [SISSER download and database rebuild](../data/README.md)

```sh
sqlite3 data/derived/coffee.sqlite < sql/rebuild.sql
python3.12 -m venv .venv
.venv/bin/python -m pip install -r ml/requirements.txt
.venv/bin/python -m ml.payment_frequency
.venv/bin/python -m unittest discover -s tests -p 'test_ml_*.py'
```

If the database already contains the insured-area fields and PAM tables from the economic analysis, running `sqlite3 data/derived/coffee.sqlite < sql/27_payment_frequency_features.sql` refreshes just the ML feature table. Rerunning the Python command produces the same annual predictions and aggregate scores. The exports contain only aggregate results.
