# Does a pruned tree or a state-relative coffee value improve payment forecasts?

**I would keep the previous-year reported frequency as the pricing reference.** Across the 2022–2024 Brasilseg coffee cohorts in Minas Gerais, the best pruned tree missed the annual number of paid policies by 218.1 on average. The previous-year rule missed by 217.6. The existing logistic regression with the nominal IBGE unit value had the smallest error (43.3), but its largest advantage came in a year when 963 of 964 known unit values were outside its training range. These results support keeping that logistic model for comparison and testing it against a later cohort with verified outcomes. [Historical price sensitivity](payment_frequency_price_stability.md)

## Backtest on the same 2,940 reported policies

The count error below is the mean of the three absolute annual errors, with equal weight for each year. The Brier score is the mean squared probability error across individual policies. Lower values are better on both measures. “Policy” uses insured hectares and sum insured per hectare. The IBGE models add municipal yield and the indicated unit value.

| Method | Mean absolute annual count error (paid policies) | Pooled Brier score |
|---|---:|---:|
| Previous-year reported frequency | 217.6 | 0.1801 |
| Logistic, policy only | 223.0 | 0.1823 |
| Logistic, policy + IBGE nominal | **43.3** | **0.0891** |
| Logistic, policy + IBGE nominal capped at training bounds | 214.7 | 0.1753 |
| Logistic, policy + IBGE relative | 257.9 | 0.2244 |
| Pruned tree, policy only | 218.1 | 0.1873 |
| Pruned tree, policy + IBGE nominal | 238.0 | 0.2023 |
| Pruned tree, policy + IBGE relative | 233.7 | 0.2003 |

[Aggregate scores at full precision](../results/relative_price_tree_summary.csv)

## Where the relative value helped

| Policy year | Policies with reported outcomes | Observed paid | Logistic, nominal | Logistic, relative | Tree, nominal | Tree, relative |
|---|---:|---:|---:|---:|---:|---:|
| 2022 | 152 | 86 | 44.8 | 60.4 | 44.4 | 57.5 |
| 2023 | 965 | 33 | 54.8 | 644.3 | 568.9 | 568.9 |
| 2024 | 1,823 | 199 | 132.2 | 62.2 | 62.3 | 62.3 |

For the tree, the entire reduction in annual count error from using the relative value came from 2022. In 2024, all three pruned trees reduced to one leaf. Each assigned the previous cohort’s reported frequency, 33/965, to every policy and projected 62.3 paid policies. [Annual forecasts, tree sizes and first splits](../results/relative_price_tree_by_year.csv)

**The relative value reduced the shift in the predictor, but that did not make the payment forecast more accurate overall.** For the 2023 test, all 152 training policies drew on the same PAM edition, so dividing training prices by the state unit value simply rescaled them. The next cohort mostly drew on a new edition. Using the state denominator reduced the number of test values outside the training range from 963 to 35 out of 964. The relative-value logistic model then predicted 644.3 paid policies, compared with 33 observed and 54.8 under the nominal model. A more familiar range for the predictor gave little protection against the sharp change in reported payment frequency. [Training bounds and test coverage](../results/relative_price_tree_price_ranges.csv)

## Economic input and validation design

- **Economic measure.** Divide the municipal gross production value per tonne by the Minas Gerais gross production value per tonne for the same PAM reference year. The state denominator uses IBGE’s published total value (thousand BRL × 1,000) divided by total production (tonnes). A ratio of 1.10 means the municipal unit value is 10% above the statewide unit value. The measure reflects crop mix and production valuation as well as local prices. [Official state series and pinned inputs](../data/ibge/README.md)
- **Proposal-date information.** Select the latest survey published strictly before the proposal day, then use that same survey for both parts of the ratio. The pinned figures can include later IBGE revisions. SISSER supplies eventual indemnity amounts without dated settlement histories, so this is a retrospective comparison. [Proposal-date feature SQL](../sql/payment_frequency_feature_rows.sql)
- **Like-for-like comparison.** Fit each model on the preceding policy year and evaluate on the next. Keep all reported outcomes, including policies with missing economic values. Start with the same policy variables, retain municipal yield and change only the unit-value definition within each model family. Log positive inputs and impute missing values using the training median. The logistic models retain the existing scaling and L2 penalty. The capped nominal model repeats the previous sensitivity check. [Model code](../ml/relative_price_tree.py)
- **Pruning.** The classification tree splits on Gini impurity, requires at least 20 training policies per leaf and uses cost-complexity pruning with a fixed penalty of 0.005. These settings were fixed before fitting the tree variants and applied to every fold. Each policy receives its leaf’s observed proportion paid. Summing these probabilities gives the expected count. The feature choice was motivated by the earlier 2023 result, so a new cohort is needed to confirm any advantage.

## How to use the 2025 forecast

The pinned partial 2025 extract contains 756 policies, all with an unknown indemnity amount. Fitted to 2024, the pruned trees each forecast 82.5 paid policies. The nominal and relative IBGE logistic models forecast 55.9 and 81.4, respectively. These counts assume the relationship learned from reported policies transfers to this cohort. The accuracy fields stay empty until outcomes can be matched at a comparable development age. The calculator continues to treat payment frequency among dashes as a scenario assumption. [2025 forecasts](../results/relative_price_tree_2025_forecasts.csv) · [Source and outcome audit](payment_frequency_2025.md)

## Reproduce

Use the local SISSER database and Python environment described in the historical comparison. A full database rebuild now loads the state series. To update an existing feature database and reproduce the historical tables, run the following commands from the project root. [Setup and dependencies](payment_frequency_ml.md)

```sh
sqlite3 -bail data/derived/coffee.sqlite < sql/29_minas_gerais_coffee_values.sql
.venv/bin/python -m ml.relative_price_tree
```

To include the 2025 projection, first build its optional feature table as described in the source audit, then run the command below. It also saves the eight probabilities by proposal in the local data/derived directory for later outcome matching. The public tables contain only aggregates.

```sh
.venv/bin/python -m ml.relative_price_tree --include-2025
.venv/bin/python -m unittest discover -s tests -p 'test_ml_*.py'
```
