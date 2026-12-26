# Which aggregate reinsurance cover protects the coffee portfolio?

**Brasilseg · Minas Gerais · 2024 underwriting year · 2,688 policies**

At a 15% payment frequency among the 760 unresolved policies, two of six covers bring the average cost of the worst 1% of outcomes within the 5% margin budget under all three reconciliation rules. Both have a BRL 20 million limit. One starts paying at BRL 40 million of aggregate claims, the other at BRL 45 million. **None of the six meets that test at a 30% frequency.**

[Download the interactive comparison](https://github.com/jsjaramillod/seguro-cafetero-sisser/raw/refs/heads/main/portfolio/reinsurance_2024.html) · [All 168 results](../results/reinsurance_2024.csv) · [Model](../ml/reinsurance_2024.py)

Open the downloaded HTML file in a browser and select **Tail protection** to see the funding gaps. It works offline. Change the payment assumption, reconciliation rule or confidence level, then enter a separate price for each contract as a percentage of its limit. The default **5% of the limit** is an illustrative price. The separate **5% of recorded premiums** is the portfolio's margin target.

## What the six contracts would have changed

Each contract applies once to total indemnities on the original cohort. A contract with a limit of 20 above 40 pays the portion of aggregate claims between BRL 40 million and BRL 60 million. At BRL 65 million in claims, the reinsurer pays BRL 20 million. Brasilseg retains BRL 45 million and spends BRL 1 million on the illustrative premium. This aggregate design needs no reconstruction of individual storms. [Reinsurance Association of America definitions of aggregate excess of loss and rate on line](https://reinsurance.org/RAA/RAA/About-the-RAA/Glossary/Glossary%20of%20Reinsurance%20Terms.aspx)

The table uses the **latest available amount**, a **15% payment frequency** and independent payments. Amounts are **BRL millions**. TVaR averages the highest costs after recoveries and the reinsurance premium. The last two columns use 99% TVaR.

| Limit above attachment | Price | Mean recovery | TVaR 95% | TVaR 99% | Gap to 5% target | Capital released |
|---|---:|---:|---:|---:|---:|---:|
| No cover | 0.00 | 0.00 | 57.80 | 59.76 | 10.94 | 0.00 |
| 10 above 40 | 0.50 | 9.65 | 48.30 | 50.26 | 1.44 | 0.35 |
| **20 above 40** | **1.00** | **11.86** | **41.07** | **41.33** | **0.00** | **7.58** |
| 10 above 45 | 0.50 | 6.68 | 48.30 | 50.26 | 1.44 | 3.32 |
| **20 above 45** | **1.00** | **6.86** | **46.00** | **46.00** | **0.00** | **7.90** |
| 10 above 50 | 0.50 | 2.21 | 50.57 | 50.83 | 2.01 | 7.22 |
| 20 above 50 | 1.00 | 2.22 | 51.00 | 51.00 | 2.18 | 7.54 |

**The choice depends on the objective.** At equal prices, the 20 above 40 contract gives the lowest 99% tail cost. The 20 above 45 contract releases slightly more capital measured above expected cost. The lower attachment reimburses more claims in typical paths too, reducing the mean against which we measure capital. The BRL 50 million attachment starts after the BRL 48.82 million margin budget is already exhausted.

## How much could the portfolio pay?

For the 20 above 40 contract, holding the 15% stress and latest-first rule fixed, retained 99% TVaR is BRL 40.33 million. The price ceiling for staying within the target budget is **BRL 8.49 million**. Using the higher amount on each policy reduces that ceiling to **BRL 6.56 million**. In the comparison, set the price of 20 above 40 to 50% of the limit. A BRL 10 million premium leaves a BRL 1.51 million gap under the latest-first rule.

The simulated mean recovery under that stress is BRL 11.86 million. Even a contract priced at this conditional mean would exceed the BRL 8.49 million ceiling. The low illustrative price makes the stress result favorable. In the independent 3.42% reference case, the same contract recovers only BRL 64,890 on average, reducing expected underwriting profit by **BRL 935,110** at the assumed price. Actual quotes and a credible frequency model would be needed to choose a contract.

| Payment assumption, latest first | Gross TVaR 99% | TVaR 99% with 20 above 40 | Gap to break-even | Gap to 5% target |
|---|---:|---:|---:|---:|
| 3.42%, independent | 42.34 | 41.00 | 0.00 | 0.00 |
| 3.42%, 1% correlation | 47.55 | 41.00 | 0.00 | 0.00 |
| 15%, independent | 59.76 | 41.33 | 0.00 | 0.00 |
| 30%, independent | 80.21 | 61.21 | 8.90 | 12.39 |

At 30%, the 20 above 40 limit is exhausted in 99.82% of paths. It cuts 99% TVaR by BRL 19 million but releases only about BRL 1,586 of capital above expected cost. Nearly the same reimbursement occurs in ordinary and extreme paths.

## Calculation and scope

- Replay the [previous Monte Carlo model](margin_risk_2024.md) with one million ordinary draws per scenario. Use the same draws for each rule and contract. Verify gross VaR, TVaR and capital against the [pre-reinsurance study](tail_capital_2024.md). The 15% and 30% frequencies and the 1% correlation are sensitivities with no assigned weights.
- For aggregate indemnities L, attachment A, limit U and fixed premium Q, recoveries are `R = min(max(L − A, 0), U)`. Each alternative covers 100% of this layer, with no reinstatement, counterparty default, fees or timing adjustments. The cost to Brasilseg is `L − R + Q`. It is nondecreasing in L, so the same ranked paths define the worst 50,000 and 10,000 observations at 95% and 99%, even with ties.
- Retain the analytical gross mean from the earlier study and subtract simulated mean recoveries before adding Q. The change in expected profit is `E[R] − Q`. The margin denominator stays at BRL 69,740,638.24. The break-even and target budgets remain 75% and 70% of those premiums. A zero TVaR gap still allows individual paths to exceed the budget.
- Capital is TVaR less expected cost. Capital released equals the average recovery in the tail less the average recovery across all paths. A fixed premium cancels from this difference. It still affects profit, tail cost and both funding gaps. The results describe the portfolio under hypothetical terms agreed before losses, without assuming actual cover or regulatory capital relief.
- In the CSV, `tvar_neutral_premium_brl` is the price at which buying the cover leaves TVaR unchanged. `max_premium_at_target_brl` is blank for no cover or when even a free contract fails the target. Trigger, exhaustion and below-target counts use ordinary simulations. Zero counts have limited resolution for rare events. The [earlier probability estimates](margin_risk_2024.md) use additional weighted simulations.

[Next step · Compare economic profit, RAROC and maximum reinsurance bids](reinsurance_value_2024.md)

## Reproduce

Use the [historical SQLite database](../data/README.md) and [pinned Python environment](payment_frequency_ml.md#reproduce-the-comparison). The model also reads the published reconciliation limits, margin simulation checks and gross capital table. From the repository root run the following commands.

```sh
.venv/bin/python -m ml.reinsurance_2024
.venv/bin/python portfolio/refresh_reinsurance.py
.venv/bin/python -m unittest discover -s tests -p 'test_ml_reinsurance_2024.py' -v
```

The second command refreshes the [offline comparison](../portfolio/reinsurance_2024.html) from public aggregates only. Changing prices in the browser recalculates the displayed measures locally and leaves the CSV unchanged.
