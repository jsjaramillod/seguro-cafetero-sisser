# How much additional funding could the 2024 coffee portfolio need?

**Brasilseg · Minas Gerais · 2,688 policies · 760 unresolved indemnities**

At the 2023 payment frequency with independent payments, recorded premiums cover **99% TVaR under all three reconciliation rules**, even after allowing for a 5% margin. Under the 15% frequency stress, the latest-first rule puts average claims in the worst 1% at **BRL 59.76 million**. That leaves **BRL 7.46 million** above the break-even budget and **BRL 10.94 million** above the budget for a 5% margin.

The two gaps overlap. The larger figure already includes the smaller one. They describe the funding exposure of this portfolio. An injection of capital can absorb a loss but does not raise the underwriting margin earned on the original premiums. The analysis does not estimate a regulatory requirement or the insurer's actual capital deficit. Existing reserves, capital, reinsurance and other portfolios are outside the model.

[All 24 comparisons in BRL](../results/tail_capital_2024.csv) · [Unresolved costs and simulation errors](../results/unresolved_tails_2024.csv) · [Simulation code](../ml/tail_capital_2024.py)

![Average cost in the worst 1% under four frequency assumptions and three reconciliation rules, with the gaps against break-even and the 5% margin shown separately.](../portfolio/tail_capital_2024.png)

## Total indemnities at risk

**VaR** is the simulated cost threshold at the stated percentile. **TVaR** is the average cost of the worst 5% or 1% of outcomes. Both include all selected amounts from the [policy reconciliation](reconciled_pricing_2024.md) plus the simulated cost of the 760 unresolved policies. Figures below are in **BRL millions**.

| Payment assumption | Amount used | VaR 95% | TVaR 95% | VaR 99% | TVaR 99% |
|---|---|---:|---:|---:|---:|
| 3.42%, independent | Original | 29.39 | 30.16 | 30.63 | 31.32 |
| 3.42%, independent | Latest | 40.41 | 41.18 | 41.65 | 42.34 |
| 3.42%, independent | Higher | 42.91 | 43.68 | 44.15 | 44.83 |
| 3.42%, 1% correlation | Original | 31.85 | 33.69 | 34.83 | 36.53 |
| 3.42%, 1% correlation | Latest | 42.87 | 44.71 | 45.85 | 47.55 |
| 3.42%, 1% correlation | Higher | 45.37 | 47.21 | 48.35 | 50.05 |
| 15%, independent | Original | 45.45 | 46.78 | 47.60 | 48.74 |
| 15%, independent | Latest | 56.47 | 57.80 | 58.62 | 59.76 |
| 15%, independent | Higher | 58.97 | 60.30 | 61.12 | 62.26 |
| 30%, independent | Original | 64.92 | 66.65 | 67.73 | 69.19 |
| 30%, independent | Latest | 75.94 | 77.67 | 78.75 | 80.21 |
| 30%, independent | Higher | 78.44 | 80.17 | 81.25 | 82.71 |

**When does TVaR change the decision?** With 1% payment correlation and the higher recorded amount, 99% VaR fits within the 5% margin budget. The mean of the worst 1% exceeds it by BRL 1.23 million. Payments in this tail would consume part of the margin on average.

## Three ways to measure the funding need

For a claim measure R, either VaR or TVaR, and total indemnities L, the following calculations use the same BRL 69,740,638.24 of recorded net premiums P. The [pricing assumptions](../sql/24_pricing_calculator.sql) allocate 15% of P to expenses and 10% to commissions.

| Question | Calculation | Interpretation |
|---|---|---|
| How much exceeds expected claims? | R − E[L] | Capital above the mean if only expected claims have been funded |
| How much exceeds the break-even budget? | max(R − 0.75 × P, 0) | Amount above BRL 52,305,478.68 after expenses and commissions |
| How much exceeds the 5% margin budget? | max(R − 0.70 × P, 0) | Amount above BRL 48,818,446.768 with the target margin set aside |

**Capital above expected claims in BRL millions** is the same for every rule within a scenario. Each rule changes the selected indemnities by a fixed amount. That shifts the expected cost and its tail by exactly the same amount. Funding gaps against fixed premium budgets can still differ substantially.

| Payment assumption | VaR 95% | TVaR 95% | VaR 99% | TVaR 99% |
|---|---:|---:|---:|---:|
| 3.42%, independent | 2.34 | 3.11 | 3.58 | 4.26 |
| 3.42%, 1% correlation | 4.80 | 6.64 | 7.78 | 9.48 |
| 15%, independent | 4.61 | 5.95 | 6.76 | 7.91 |
| 30%, independent | 6.23 | 7.96 | 9.04 | 10.50 |

**A zero gap can coexist with losses.** Under the 15% stress, original-first TVaR at 99% sits only BRL 75,611 below the 5% budget. Some paths still exhaust it. Counting excess costs on each of the 10,000 worst paths and setting unused budget to zero gives a mean shortfall of BRL 380,082. The CSV reports both calculations. Columns ending in `_gap_brl` apply the floor after computing the risk measure. The `tail_mean_*_shortfall_brl` columns apply it separately to each path before averaging. Ordinary simulations can miss very rare events. See the [weighted estimates of the probability of missing the margin](margin_risk_2024.md).

## Method and limitations

- **Exposure.** Each rule selects one amount per policy where available, including explicit zero. The simulation adds payments only for the 760 remaining unknowns. All rules share the same additional costs in every path.
- **Simulations.** Replay one million ordinary draws per scenario with seed `202405`. Check simulated means and breach counts against the [previous run](../results/margin_risk_checks_2024.csv). The importance samples from the probability analysis were drawn under different laws and are excluded from the empirical quantiles.
- **Tail convention.** Sort totals from lowest to highest. VaR uses observation 950,000 or 990,000, counting from one. TVaR averages exactly the highest 50,000 or 10,000 values, retaining the required number of ties at the cutoff. This implements the sample expected shortfall described by [Acerbi and Tasche](https://arxiv.org/abs/cond-mat/0105191). The earlier margin chart interpolates its percentiles, so a back-calculated cutoff can differ slightly.
- **Simulation precision.** The standard error of each risk estimate uses 50 separate batches of 20,000 paths. Divide the sample standard deviation of batch estimates by the square root of 50. For the 15% stress, 99% TVaR has a simulation standard error of about BRL 15,359. This describes sampling noise from the simulation alone.
- **Model risk.** Payment frequency is 33/965 in the reference case. The 1% correlation and higher frequencies are illustrative sensitivities with no assigned probabilities. Drawing amounts from the 533 positive observations in 2021–2023 caps each simulated payment at the historical maximum. The results depend on this assumption, the treatment of reporting gaps and the lack of dependence between payment size and frequency. Confirm disputed amounts and obtain dated settlement records before treating any scenario as a capital plan.

[Next step · Compare six aggregate reinsurance contracts and their effect on capital](reinsurance_2024.md)

## Reproduce

Use the [historical database](../data/README.md), the [Python environment](payment_frequency_ml.md#reproduce-the-comparison) and the included SQL reconciliation limits and simulation checks. From the repository root run the following commands.

```sh
.venv/bin/python -m ml.tail_capital_2024
.venv/bin/python -m unittest discover -s tests -p 'test_ml_tail_capital_2024.py' -v
```

The tests reconstruct the published funding gaps from the public aggregate files. To redraw the figure using those files alone, run `python portfolio/plot_tail_capital.py` with Matplotlib 3.9.2. No individual policies or simulated paths are published.
