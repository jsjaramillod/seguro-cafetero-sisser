# How much of the forecast improvement depends on coffee prices outside the training range?

**I would keep the IBGE model as a challenger when selecting a payment frequency for the quote.** In the 2022–2024 comparison it missed the annual count by 43.3 paid policies on average. Restricting just one predictor, municipal coffee value per tonne, to the range observed in each training cohort raised that error to 214.7. The previous-year frequency missed by 217.6. On these three cohorts, the economic model’s advantage over that simple rule fell from **174.3 to 2.9 policies per year**. [Summary metrics](../results/payment_frequency_price_stability_summary.csv)

| Test cohort | Observed paid policies | Previous-year frequency | Original IBGE model | Same model with bounded unit value | Above training maximum / policies with a known unit value |
|---|---:|---:|---:|---:|---:|
| 2022 | 86 | 89.1 | 44.8 | 44.8 | 2 / 152 |
| 2023 | 33 | 546.0 | 54.8 | 517.5 | 963 / 964 |
| 2024 | 199 | 62.3 | 132.2 | 80.7 | 1,226 / 1,822 |
| 2025 partial extract | Unknown | 82.5 | 55.9 | 55.9 | 0 / 754 |

The first three rows cover 2,940 policies with reported outcomes. The 2025 row covers all 756 policies in the available extract. That row contributes forecasts only. Two 2025 policies had missing unit values and used the training median in both predictions. [Annual results and training bounds](../results/payment_frequency_price_stability.csv) · [2025 outcome availability](payment_frequency_2025.md)

## Why the 2023 result changes

The 152 reported policies used to fit the 2023 forecast had municipal coffee values between **BRL 7,550 and BRL 8,774 per tonne**. In the next cohort, all but one of the 964 policies with a known value exceeded that maximum. The original regression extended its fitted relationship past BRL 8,774. Assigning the upper bound to those 963 policies raised the expected count from **54.8 to 517.5**, against 33 observed. In 2024, applying the same rule moved the forecast in the opposite direction, from 132.2 to 80.7 against 199 observed. Each year uses coefficients fitted on its own preceding cohort.

| Method | Mean absolute annual count error, 2022–2024 | Pooled Brier score |
|---|---:|---:|
| Previous-year frequency | 217.6 | 0.1801 |
| Logistic regression with policy data | 223.0 | 0.1823 |
| Logistic regression with policy and IBGE data | 43.3 | 0.0891 |
| Same IBGE regression with bounded unit value | 214.7 | 0.1753 |

Lower values indicate smaller errors. Count error weights each year equally. The Brier score weights each reported policy equally and measures the accuracy of its payment probability. The bounded version retains a small historical edge over the previous-year rule on both measures. [Definitions and historical model design](payment_frequency_ml.md)

## How the sensitivity was constructed

For each test year, fit the original regression on the preceding year’s reported payments and explicit zeros. Establish the minimum and maximum positive, finite municipal unit values in that training sample. At prediction time, replace any value outside the interval with its nearest endpoint. Score the original and modified inputs with the same fitted model. The municipal yield, policy features, imputation, scaling, coefficients and test policies are identical in the two predictions. All out-of-range values in these cohorts were above the maximum. The IBGE variable is nominal municipal production value divided by tonnes produced, using the survey edition eligible at the proposal date. [Python implementation](../ml/price_stability.py) · [IBGE source and units](../data/ibge/README.md)

This is a retrospective sensitivity check motivated by the earlier 2023 result. It measures dependence on extrapolation. It cannot establish a causal effect of coffee prices on payments or validate either treatment for deployment. In 2025 every observed unit value fell inside the training range, so the two IBGE forecasts coincide by construction. The 756 unknown indemnity amounts still prevent an accuracy comparison. I would retain the previous-year frequency as the pricing reference and revisit the choice when dated claim outcomes can be matched to a later cohort. [Official SISSER catalogue](https://dados.agricultura.gov.br/dataset/sisser3) · [2025 forecasts](payment_frequency_2025.md)

## Reproduce

From the project root, use the environment in the historical ML report and the feature tables built for the [historical evaluation](payment_frequency_ml.md) and [2025 extract](payment_frequency_2025.md).

```sh
.venv/bin/python -m ml.price_stability
.venv/bin/python -m unittest discover -s tests -p 'test_ml_price_stability.py'
```

The script writes the annual comparison and the historical summary as aggregate CSVs under `results/`.
