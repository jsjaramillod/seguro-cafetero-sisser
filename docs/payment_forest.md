# Should Brasilseg use a random forest to forecast coffee insurance payments in Minas Gerais?

**I would keep the previous-year reported payment frequency as the pricing reference.** On 2,940 policies with known outcomes from 2022 through 2024, none of the three forests beat that rule on either the annual count error or the policy-level probability score. With municipal yield and nominal coffee value, the forest did improve on the pruned tree in every test year. It still missed the annual number of paid policies by 223.7 on average, compared with 217.6 for the previous-year rule and 43.3 for logistic regression with the same nominal inputs. [Scores for all specifications](../results/payment_forest_summary.csv)

## How the models compared

Each cell gives the **mean absolute annual count error / pooled Brier score**. The count error gives each of the three years equal weight. The Brier score averages the squared difference between payment probability and the observed 0/1 outcome across individual policies. Lower values are better on both measures.

| Inputs available to each model | Pruned tree | Random forest | Logistic regression |
|---|---:|---:|---:|
| Policy terms only | 218.1 / 0.1873 | 220.8 / 0.1822 | 223.0 / 0.1823 |
| Policy terms, municipal yield and nominal unit value | 238.0 / 0.2023 | 223.7 / 0.1806 | **43.3 / 0.0891** |
| Policy terms, municipal yield and state-relative unit value | 233.7 / 0.2003 | 226.8 / 0.1890 | 257.9 / 0.2244 |

The previous-year rule scored **217.6 / 0.1801**. Among forests, policy terms alone gave the smallest count error, while adding yield and nominal value gave the lowest Brier score. With the relative value, the forest beat both matched models, but its 226.8 count error remained above the simple rule. [Full results, including the earlier capped-price logistic sensitivity](../results/payment_forest_summary.csv)

## Why 2023 matters

The three models below used identical policy terms, municipal yield and nominal BRL per tonne. Forecasts are sums of policy payment probabilities.

| Test year | Policies with known outcomes | Observed paid | Previous-year rule | Pruned tree | Random forest | Logistic regression |
|---|---:|---:|---:|---:|---:|---:|
| 2022 | 152 | 86 | 89.1 | 44.4 | 50.0 | 44.8 |
| 2023 | 965 | 33 | 546.0 | 568.9 | 535.5 | 54.8 |
| 2024 | 1,823 | 199 | 62.3 | 62.3 | 66.5 | 132.2 |

For the 2023 forecast, the training year had 86 payments among 152 reported policies (56.6%). The test year had 33 among 965 (3.4%). The share of all policies with a reported outcome also changed, from 9.7% to 68.4%. Averaging 500 trees cut the nominal pruned tree’s overestimate by 33.4 policies, leaving an error of 502.5. With this change in reporting coverage, the data cannot separate a change in underlying payment risk from a change in which outcomes were reported. [Annual counts and scores](../results/payment_forest_by_year.csv) · [Reporting coverage](../results/payment_frequency_ml_cohorts.csv)

The nominal logistic model came much closer in 2023, but 963 of the 964 available coffee values in that cohort fell outside the training range. Capping the value at the training limits moved its forecast from 54.8 to 517.5. I would retain that model for comparison and reconsider the pricing reference after checking a later cohort with dated payment or closure records at a common development age. [Price stability analysis](payment_frequency_price_stability.md)

## Design and reproduction

- **Target and timing.** A policy counts once if it has a positive indemnity. An explicit zero is a known negative. A dash is unknown and excluded from fitting and scoring. Train on the immediately preceding cohort, then score every model on the same reported policies in the next cohort. The training samples contain 706, 152 and 965 reported policies, respectively. The scores describe the reported subset. Payment frequency among policies with dashes remains a scenario input for pricing. [Outcome definitions](missing_indemnity_amounts.md)
- **Predictors.** Policy terms are insured hectares and sum insured per hectare. The IBGE variants add municipal coffee yield and either municipal production value per tonne or its ratio to the Minas Gerais value per tonne. Both sides of the ratio use the same PAM edition published before the proposal date. Positive predictors are log-transformed and missing inputs take their training median. Historical IBGE values may reflect revisions, and SISSER lacks settlement dates for reconstructing claim status on each proposal day. [Economic inputs and historical validation](relative_price_tree.md)
- **Forest specification.** Fit 500 Gini classification trees on bootstrap samples of the training cohort. At each split the forest samples candidate predictors using the square-root rule. Each tree requires at least 20 training observations per leaf, with no cost-complexity pruning. The comparison tree uses the same minimum leaf size and its existing pruning penalty of 0.005. Each forest probability averages the 500 leaf payment proportions. All years and feature sets use the same settings and seed (42), chosen before fitting this comparison. [Forest implementation](../ml/payment_forest.py)

From the repository root, use Python 3.12 with the pinned ML requirements and the rebuilt historical SQLite database, including the Minas Gerais PAM state totals. The command writes the annual and summary CSVs. [Database and environment setup](relative_price_tree.md#reproduce)

```sh
.venv/bin/python -m ml.payment_forest
.venv/bin/python -m unittest discover -s tests -p 'test_ml_payment_forest.py'
```
