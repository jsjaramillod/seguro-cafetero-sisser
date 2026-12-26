# What is a reinsurance contract worth to Brasilseg?

**Minas Gerais coffee · 2024 underwriting year · 2,688 policies**

**At the illustrative prices, keeping the risk produces the highest economic profit in the independent reference case.** The BRL 10 million layer above BRL 40 million costs BRL 500,000 and is worth up to **BRL 291,950.75**. Buying it would raise modeled RAROC from 334% to 692% while reducing economic profit by **BRL 208,049**.

The decision changes if payments cluster. With the same mean frequency and a 1% correlation between payment indicators, that contract adds BRL 605,416 of economic profit. I would seek quotes for both limits above BRL 40 million and validate the dependence assumption before making a purchasing decision.

[Download the offline comparison](https://github.com/jsjaramillod/seguro-cafetero-sisser/raw/refs/heads/main/portfolio/reinsurance_2024.html) · [144 decisions](../results/reinsurance_decisions_2024.csv) · [1,008 contract valuations](../results/reinsurance_value_2024.csv)

## What to bid for each layer

The starting case uses the latest available indemnity, 99% TVaR, a 10% cost of capital for the period and a quote of 5% of each limit. These are illustrative terms. The four frequency scenarios for the 760 unresolved policies carry no probability weights. The 1% correlation is a sensitivity assumption. [Payment model](margin_risk_2024.md) · [Reinsurance terms](reinsurance_2024.md)

Each row changes **one quote at a time**. The maximum bid is the highest price that matches or beats all other quotes, including no cover, while earning the capital charge. A dash means even a free contract could not do both. The optional 5% tail-margin constraint is off in this table. Limits and attachments are BRL millions. Prices and bids are **BRL**, rounded to whole reais here.

| Limit above attachment | Starting quote | Max bid, 3.42% independent | Max bid, 3.42% correlated | Max bid, 15% stress | Max bid, 30% stress |
|---|---:|---:|---:|---:|---:|
| 10 above 40 | 500,000 | 291,951 | 985,078 | — | — |
| 20 above 40 | 1,000,000 | 291,951 | 514,922 | 3,436,634 | 1,127,257 |
| 10 above 45 | 500,000 | 304 | — | — | — |
| 20 above 45 | 1,000,000 | 304 | — | — | 872,743 |
| 10 above 50 | 500,000 | 0 | — | — | — |
| 20 above 50 | 1,000,000 | 0 | — | — | — |

In the independent reference case only 54 of the million ordinary paths crossed BRL 45 million and none crossed BRL 50 million. Treat the small or zero bids as resolution limits of the empirical model. The two limits above 40 have the same reference ceiling because the BRL 10 million layer never exhausted in this sample.

**Why competing offers matter.** In the 15% stress, 20 above 40 is worth up to BRL 12.62 million if the only alternative is no cover. The competing 10 above 40 quote reduces the negotiating ceiling to **BRL 3.44 million**. If every acceptable contract must also preserve the 5% margin at 99% TVaR, that rival drops out. The best eligible alternative becomes 20 above 45, and the ceiling rises to **BRL 5.96 million**. These are conditional buyer limits. A reinsurer pricing the same adverse scenario could charge substantially more.

## What changes the decision?

| Payment assumption | Best economic result at 10% | Economic profit, BRL m | Highest RAROC | Best choice with 5% tail margin and capital hurdle |
|---|---|---:|---|---|
| 3.42%, independent | No cover | 13.81 | 10 above 40 | No cover |
| 3.42%, 1% correlation | 10 above 40 | 13.89 | 20 above 40 | 10 above 40 |
| 15%, independent | 20 above 40 | 11.28 | 20 above 45 | 20 above 40 |
| 30%, independent | 20 above 40 | 0.54 | 20 above 40 | Infeasible |

- **Cost of capital.** At the starting quotes, 10 above 40 overtakes no cover at a charge of 19.16% in the independent reference case and 1.37% with shared exposure. Using 95% TVaR shifts these thresholds to 39.04% and 2.24%. At 30% payment frequency and 99% TVaR, even the best value turns negative once the charge exceeds 15.16%.
- **Reconciliation.** At 10% and 99% TVaR, the independent reference favors no cover under original-first and latest-first. It favors 10 above 40 under the higher-amount rule. At 15% frequency, original-first favors 10 above 40 while the other two rules favor 20 above 40. The full CSV identifies any best result that is still negative.
- **Return versus value.** Fixed quotes give the same RAROC ranking at every hurdle. At 15% frequency, 20 above 45 has only BRL 9,251 of modeled capital. Dividing expected profit by that small residual yields a ratio above 68,000%. The denominator is highly sensitive to simulated recoveries. I use economic profit in BRL to rank mutually exclusive alternatives and RAROC to test the hurdle.

## Calculation

For one coverage period, let B be expected underwriting profit with no cover, R mean recovery, Q the ceded premium, K remaining economic capital and h the cost of capital. Original premiums are BRL 69.74 million. Expenses and commissions consume 25%. K equals retained TVaR above expected retained claims, as in the [capital study](tail_capital_2024.md). A fixed ceded premium changes the mean and TVaR equally.

| Measure | Calculation |
|---|---|
| Expected underwriting profit | B + R − Q |
| Pre-tax underwriting RAROC | (B + R − Q) ÷ K, undefined for zero K |
| Economic profit | B + R − Q − h × K |
| Ceiling versus no cover | R + h × (uninsured capital − K) |
| Ceiling versus the best rival | B + R − h × K − highest economic profit among other options |
| Maximum bid | Lower of the rival ceiling and B + R − h × K, provided the result is nonnegative |

For example, the reference case's 10 above 40 cover has BRL 64,889.80 in expected recoveries. It frees BRL 2,270,609.51 of modeled capital. At 10%, those savings contribute BRL 227,060.95 and bring the ceiling to BRL 291,950.75. A premium below that ceiling strictly improves on no cover.

The optional constraint requires retained TVaR plus the quote to fit within 70% of recorded premiums. It filters rivals at their quoted prices, then caps each bid by the remaining tail budget. If all alternatives breach the budget or fall below the hurdle, the constrained decision is infeasible. The 5% tail test concerns the average cost in the worst 1% or 5% of paths. Individual paths can still miss the margin.

**Scope.** This simplified underwriting RAROC excludes tax, investment income and discounting. The calculation assumes capital savings are immediately usable. Fixed or trapped capital would reduce their value. These estimates address a single portfolio, without a regulatory capital calculation, a market quote or an observed cost of capital for Brasilseg. See the [Society of Actuaries study on RAROC conventions](https://www.soa.org/globalassets/assets/files/research/projects/research-risk-app-link-report.pdf#page=29) and [Mango et al. on limits of valuing reinsurance through capital release](https://variancejournal.org/article/77953-capital-tranching-a-raroc-approach-to-assessing-reinsurance-cost-effectiveness).

## Reproduce or try a quote

Open the downloaded HTML in a browser. Change a layer's price as a percentage of its limit, set the capital cost and switch between **Value & RAROC** and **Tail protection**. The no-cover ceiling stays independent of rival prices. The maximum bid changes with competing quotes. Editing prices in the browser leaves the published files unchanged.

The [SQLite valuation](../sql/35_reinsurance_value_2024.sql) runs through a [standard-library Python driver](../app/reinsurance_value.py) on the published [gross capital](../results/tail_capital_2024.csv) and [contract results](../results/reinsurance_2024.csv). No raw policies are required. From the repository root run the following commands with Python 3 and SQLite 3.30 or later.

```sh
python3 -B -m app.reinsurance_value
python3 -B portfolio/refresh_reinsurance.py
python3 -B -m unittest discover -s tests -p 'test_economic_reinsurance_value.py' -v
```

The grid covers four payment assumptions, three reconciliation rules, two confidence levels and capital costs from 0% to 25% in five-point steps. The SQL ranks seven alternatives per case, retains ties and floors nonnegative bids to whole centavos. Blank ceilings indicate infeasibility or a field that does not apply. The calculations start from published amounts rounded to centavos. Capital released is the difference between the two published capital balances. This can differ by one centavo from a separately rounded release.
