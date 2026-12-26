# What is the probability of missing the 5% margin?

**Brasilseg · Minas Gerais coffee · 2024 underwriting year**

At the 2023 payment frequency, all three reconciliation rules put the probability below **0.001%** if payments are independent. At a 15% payment frequency, the estimate ranges from **0.35% to 98.85%**. The working rule, which uses the latest reported amount whenever available, gives **87.60%** in that stress test.

The evidence supports a comparison of assumptions. The 760 unresolved policies have no recorded outcome in either release, so the data cannot determine a single probability for the actual 2024 portfolio. Falling below 5% includes outcomes with a positive margin.

## Probability that the margin falls below 5%

| Assumption for the 760 unresolved policies | Original amount first | Latest amount first | Higher amount per policy |
|---|---:|---:|---:|
| 3.42% frequency, independent | <0.00000001% | 0.0000028% | 0.00040% |
| 3.42% frequency, 1% correlation | 0.00010% | 0.17% | 0.75% |
| 15% frequency, independent | 0.35% | **87.60%** | 98.85% |
| 30% frequency, independent | 99.84% | >99.99% | >99.99% |

[Probability estimates and margin percentiles](../results/margin_risk_2024.csv) · [Simulation checks and trial counts](../results/margin_risk_checks_2024.csv)

![Simulated 5th, 50th and 95th margin percentiles under four payment assumptions. At a 15% frequency, only the original-first rule has its entire central 90% above the 5% target.](../portfolio/margin_risk_2024.png)

**What changes the decision?** Under the latest-first rule, both 3.42% scenarios have a 20.41% expected margin. Allowing payments to cluster lowers the fifth percentile from 17.05% to 13.53%. At 15% frequency the expected margin is only 0.64% and the central 90% spans −5.97% to 6.61%. I would prioritize confirming the 97 conflicting amounts and obtaining settlement records for the 760 unresolved policies before relying on the low reference probability.

## From the SQL budgets to a simulated margin

The [reconciliation](reconciled_pricing_2024.md) fixes the same 2,688 policies and BRL 69,740,638.24 of recorded net premiums in every run. A numeric zero counts as observed. Each rule keeps the sole reported amount when only one file has a number, and chooses one amount when both files do. The 38 newly documented positive payments and 67 explicit zeros are already included. Only the other 760 of the original 865 dashes enter the simulation.

Expenses and commissions take 15% and 10% of premiums. The 5% target leaves 70% for indemnities. Each path draws the number of paid policies and a separate positive amount for each payment. For total simulated additional cost S, selected indemnities C and recorded premium P, the margin is `0.75 − (C + S) / P`. A path misses the target when `S > 0.70 × P − C`. Equality passes. The [SQL budgets](../results/reconciled_margin_limits_2024.csv) are tested in centavos before display rounding.

| Rule | Selected indemnities (BRL) | Available for the 760 (BRL) |
|---|---:|---:|
| Original first | 22,980,854.21 | 25,837,592.56 |
| Latest first | 34,000,356.67 | 14,818,090.10 |
| Higher amount | 36,497,502.64 | 12,320,944.13 |

The earlier limit of 94 payments under the latest-first rule assumed every payment equaled the pooled mean. Variable amounts can exhaust the budget with fewer payments or leave room for more.

### Payment assumptions and limits

- **Frequency.** For independent payments, the count is binomial with 760 trials and a fixed probability of 33/965, 15% or 30%. The first comes from 2023 policies with numeric outcomes. The others repeat the earlier stresses. They have no assigned scenario weights. The 38 payments among 105 newly reported outcomes are a selected group, so extrapolating their frequency would require evidence about reporting.
- **Shared exposure.** The sensitivity case draws one common payment probability per path from a beta distribution with parameters `99p` and `99(1−p)`, where `p = 33/965`. Conditional on that rate the count is binomial. This keeps the mean and gives each pair of payment indicators a 1% correlation. The 1% is illustrative. Weather exposure motivates the test, but SISSER does not identify that parameter here.
- **Payment size.** The [SQL sample](../sql/34_margin_risk_inputs_2024.sql) contains 533 positive amounts from 2021–2023. Draws use replacement, preserving the pooled mean of BRL 156,636.56. Of those payments, 414 come from 2021. This aggregate model treats sizes as independent of frequency and of each other, uses nominal BRL and applies no individual policy limit. It cannot generate a payment above the historical maximum of BRL 1,714,412.70. Tail estimates are sensitive to these assumptions.

## How the estimates were checked

The [Python simulation](../ml/margin_risk_2024.py) uses seed `202405` and one million ordinary draws per scenario. Each draw uses the same additional cost for all three rules. These draws provide margin percentiles and an independent check on the probability estimates. The mean margin in each case agrees with the corresponding deterministic SQL calculation in expectation.

At the reference frequency the ordinary simulation found **0, 0 and 3** breaches in the order shown above. To estimate rare events, the probability table uses **importance sampling**. It generates more paths near or beyond the threshold and weights each path by its likelihood under the original model relative to the sampling model.

- For independent payments, 250,000 additional draws per rule shift the probabilities of both zero and positive payments. For a single scaled policy cost X, the sampling weight on each outcome is proportional to `exp(tX)`. The parameter t centers aggregate cost at the budget. With `M(t) = E[exp(tX)]` the path likelihood ratio is `M(t)^760 × exp(−t × sum(X))`. When the budget is below the mean, the estimator measures the chance of meeting the target and takes its complement.
- For the shared rate, one million additional paths use a Beta(2, 10) proposal to sample more high-frequency years. The likelihood ratio uses the target and proposal beta-binomial probabilities of the observed count. All rules share these paths.
- The summary reports percentages. The checks CSV stores the sampled tail and standard error as **proportions**. Approximate 95% Monte Carlo intervals use the weighted sample standard error. For example, 87.60% has a simulation interval of 87.54%–87.66%. These intervals measure simulation noise only. Uncertainty about reporting, frequency, dependence and severity is outside them.

[Next step · Calculate VaR, TVaR and the funding gaps at 95% and 99%](tail_capital_2024.md)

## Reproduce

Use the [historical SQLite database](../data/README.md), the [pinned Python environment](payment_frequency_ml.md#reproduce-the-comparison) and the included [reconciliation limits](../results/reconciled_margin_limits_2024.csv). The runner verifies the historical sample against the [annual totals](../data/demo.sql), opens the database read-only and exports only aggregates. The [tests](../tests/test_ml_margin_risk_2024.py) also run without the private database.

```sh
.venv/bin/python -m ml.margin_risk_2024
.venv/bin/python -m unittest discover -s tests -p 'test_ml_margin_risk_2024.py' -v
```

To redraw the figure from the public CSV alone, use Python with Matplotlib 3.9.2 and run `python portfolio/plot_margin_risk.py` from the repository root.
