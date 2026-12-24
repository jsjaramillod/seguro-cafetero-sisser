# How does Gamma severity change the 2024 pure premium?

**The estimated pure premium falls from BRL 7,921.52 to BRL 7,056.98 per policy, a 10.91% reduction.** The comparison covers all 2,688 Brasilseg coffee policies written in Minas Gerais in 2024. Both quotes include the BRL 16,659,675.34 already recorded and assign the same payment probability to the 865 policies with a dash. The change in expected portfolio indemnities is BRL 2,323,860.20. [Scenario results](../results/gamma_quote_2024.csv)

| Severity applied to policies with a dash | Average amount if paid (BRL) | Expected indemnities on dashes (BRL) | Expected portfolio indemnities (BRL) | Pure premium per policy (BRL) |
|---|---:|---:|---:|---:|
| Current calculator · pooled 2021–2023 mean | 156,636.56 | 4,633,358.04 | 21,293,033.38 | 7,921.52 |
| 2023 positive payment mean | 80,397.70 | 2,378,189.10 | 19,037,864.44 | 7,082.54 |
| 2023 policy Gamma applied to 2024 dashes | 78,075.51 | 2,309,497.84 | 18,969,173.18 | **7,056.98** |

**Why the quote moves.** Replacing the pooled severity with the simple 2023 mean accounts for BRL 838.98 per portfolio policy, about 97% of the decrease. Moving from that mean to Gamma accounts for a further BRL 25.55. Both steps use the same frequency. Differences use unrounded amounts, giving BRL 864.53 per policy overall. [Current pricing case](../portfolio/pricing_case.md) · [Gamma severity backtest](payment_severity.md)

The December 2026 release supplies amounts for 105 of the original dashes. It also revises some previously recorded amounts. [Compare the archived quotes with the later release](indemnity_reconciliation_2024.md)

## From one policy to the portfolio

1. In 2023, 33 of the 965 policies with a reported indemnity had a positive payment. Applying the exact fraction **33/965** to each of the 865 dashes implies **29.58 expected paid policies**. This is a fractional expectation across the cohort.
2. Fit the backtested policy-only Gamma GLM to the **33 positive 2023 indemnities**. Its two inputs are insured hectares and sum insured per hectare. Score each dash using its own policy terms. The individual conditional amounts average BRL 78,075.51 on these 865 policies. [Cohort SQL](../sql/31_gamma_quote_2024.sql) · [Gamma implementation](../ml/payment_severity.py)
3. Multiply each conditional estimate by 33/965 and sum the 865 expected costs. Add the BRL 16,659,675.34 recorded on 199 paid policies. The other 1,624 reported policies have explicit zeros. Divide the resulting BRL 18,969,173.18 by all 2,688 policies to obtain the pure premium for the coverage term. Because the probability is common to all dashes, entering their mean Gamma severity in the existing calculator reproduces the policy-level calculation. [Pricing SQL](../sql/24_pricing_calculator.sql) · [Quote calculation](../ml/gamma_quote_2024.py)

## Underwriting interpretation

BRL 7,056.98 is a retrospective scenario. It assumes the 2023 reported frequency transfers to the unresolved 2024 policies and that 2023 positive payments describe severity conditional on their terms. SISSER supplies the recorded amounts without settlement dates for reconstructing exactly what was known at quotation. Resolving the dashes at a common development age would allow an accuracy check. [Meaning of missing amounts](missing_indemnity_amounts.md)

All 865 dashes had both model inputs. For **51** policies, at least one input fell outside the range of the 33 positive training policies. For **49**, the predicted amount conditional on payment exceeded the recorded sum insured. The calculation uses the uncapped Gamma specification from the backtest. I would review the recorded limits and settlement terms for those policies before adopting the scenario as a pricing assumption. [Coverage diagnostics](../results/gamma_quote_2024_diagnostics.csv) · [Historical amount checks](payment_severity.md)

## Reproduce

To reproduce the quote using the public demo, run `python3 app/pricing_calculator.py` from the project root, select **2** (mean payment if a policy pays), and enter `78075.50948933`. The initial screen shows the reference. The updated quote uses its existing full-precision frequency of 33/965.

To refit the GLM, use the rebuilt historical SQLite database and the pinned Python 3.12 ML environment. The command writes the two aggregate CSVs linked above and a local audit file, `data/derived/gamma_quote_2024_dash_predictions.csv`, with one row per proposal, its payment probability, conditional payment and expected cost. [Data setup](../data/README.md) · [Python environment](payment_frequency_ml.md#reproduce-the-comparison)

```sh
.venv/bin/python -m ml.gamma_quote_2024
.venv/bin/python -m unittest discover -s tests -p 'test_ml_gamma_quote_2024.py'
```
