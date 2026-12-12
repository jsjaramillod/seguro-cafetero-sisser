# Pricing Brasilseg’s coffee insurance portfolio in Minas Gerais

**Retrospective pure premium estimate for policies written in 2024**

## Pricing decision

I would use **BRL 7,921.52 per policy for the policy term** as the baseline pure premium. SISSER records 199 policies with positive payments totaling BRL 16,659,675.34 and 1,624 policies with an explicit zero. The remaining **865 of 2,688 policies (32.18%)** have a dash in the indemnity field, leaving the payment outcome unknown.

For those 865 policies, I would use the 2023 payment frequency of 3.42% and the 2021–2023 mean payment of BRL 156,636.56 among policies with a positive payment. This adds BRL 4,633,358.04 to known payments, bringing expected indemnities to BRL 21,293,033.38. Dividing that total by all 2,688 policies gives the baseline pure premium. Expenses, commissions and target margin enter at the commercial pricing stage. [One-page underwriting brief](underwriting_brief.pdf)

## How payment uncertainty affects the price

| Scenario for policies with an unknown outcome | Payment frequency | Mean positive payment (BRL) | Pure premium per policy (BRL) | Expected indemnities / recorded net premium |
|---|---:|---:|---:|---:|
| Observed floor | 0.00% | — | 6,197.80 | 23.89% |
| Baseline using the latest prior year | 3.42% | 156,636.56 | 7,921.52 | 30.53% |
| Pooled 2021–2023 experience | 29.24% | 156,636.56 | 20,935.18 | 80.69% |
| Stress using 2021 experience | 58.64% | 170,607.73 | 38,392.26 | 147.97% |

My working range is **BRL 7,921.52 to BRL 20,935.18 per policy**. The two endpoints show the effect of changing payment frequency at the same mean positive payment. The floor assumes zero additional payments. The stress scenario applies the observed 2021 frequency and mean payment together. It projects BRL 103.20 million in indemnities against BRL 69.74 million in recorded net premiums. The scenarios illustrate sensitivity and carry no probability weights.

At the common historical mean, at least **339 of the 865 policies** with unknown outcomes would need a positive payment for total indemnities to equal or exceed recorded net premiums. This represents 39.19% of that group. The underwriting brief uses a lower threshold of 205 payments because that decision also reserves amounts for expenses, commissions and a 5% margin.

## Why I use the latest prior year

I tested the latest-year payment frequency against the pooled historical frequency on three later cohorts, using only earlier years to estimate each frequency. In 2022, both rules used 2021 alone. The latest-year rule had the smaller absolute error in both years when the estimates differed, 2023 and 2024. In 2024, 199 of 1,823 policies with reported outcomes received a payment. The latest-year rule projected 62.34 paid policies and the pooled rule projected 533. The baseline underestimated payments in 2024, which is why I would show the pooled scenario alongside it.

## Evidence that would change the decision

1. **Payment and closure records for the 865 policies.** I would request dated claim notices, payments and closures at a common valuation date. I would include reconciled payments, record confirmed zero-payment closures and estimate the remaining open outcomes. Additional confirmed payments above **BRL 4,633,358.04** would exhaust the baseline provision. Above **BRL 39,614,098.32**, they would exceed the working range’s upper provision.
2. **Experience at comparable claim development ages.** I would compare paid, zero-payment and unresolved policies at the same elapsed time after inception, by municipality and coverage. A representative set of newly resolved outcomes could change the selected payment frequency. Changes in the average amount among positive payments would affect severity separately. At the current mean, a one-percentage-point increase in frequency among the 865 policies adds **BRL 504.06 to the pure premium per policy** across the portfolio.
3. **Exposure and terms for a renewal.** I would obtain the proposed municipal mix, sums insured, coverage terms, deductibles and policy periods. I would reweight exposures if the mix had changed and adjust claim amounts to the renewal price level. The 2024 estimate includes payments already recorded for that cohort.

## Data and reproducibility

This case uses the 2016–2024 SISSER extract published on September 3, 2025. The cohort is defined by the year the policy was written. Amounts are nominal Brazilian reais. The calculation uses full precision before displaying rounded results. [Official SISSER data record](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4)

The public demo reproduces the pricing decision from four aggregate annual records. With the full data prepared, run `sqlite3 data/derived/coffee.sqlite < sql/rebuild.sql` from the project root to reproduce the historical analyses. [Data preparation](../data/README.md) · [Frequency backtest results](../results/brasilseg_mg_frequency_rules_2022_2024.csv) · [Premium by frequency rule](../results/brasilseg_mg_premium_by_rule_2024.csv) · [Frequency and severity scenarios](../results/brasilseg_mg_frequency_severity_grid_2024.csv) · [Pricing query](../sql/24_pricing_calculator.sql)
