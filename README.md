# Pricing coffee crop insurance in Brazil

**Would the premium Brasilseg recorded in Minas Gerais in 2024 have covered indemnity payments and a 5% target margin?** Of the 2,688 coffee policies in the portfolio, 865 had a dash in the indemnity field. I built a pricing calculator in SQLite and Python to show how the answer changes with the assumed frequency and size of payments on those policies. [One-page underwriting brief (PDF)](portfolio/underwriting_brief.pdf)

**December 2026 follow-up.** SISSER now reports BRL 6.32 million on 38 of the 865 original dashes, exceeding the calculator’s BRL 4.63 million forecast for the entire group. Another 67 have explicit zeros and 760 still lack a recorded outcome. [Reconciliation and forecast comparison](docs/indemnity_reconciliation_2024.md)

**Revised estimate.** Using the latest reported amount where available and the original payment assumptions for the remaining 760 gives a pure premium of **BRL 14,163.42** and a **20.41%** estimated margin. At the historical mean payment, 94 of the 760 can pay before the margin falls below 5%. [Compare three reconciliation rules and five payment scenarios](docs/reconciled_pricing_2024.md)

**Monte Carlo risk.** With a 15% payment probability on the 760 unresolved policies, the estimated chance of falling below the 5% margin is 0.35% using earlier amounts, 87.60% using the latest amounts and 98.85% using the higher amount on each policy. [Compare payment assumptions and margin distributions](docs/margin_risk_2024.md)

**Capital under stress.** Under the same 15% stress with the latest available amounts, claims average BRL 59.76 million in the worst 1% of simulations. That is BRL 7.46 million above break-even and BRL 10.94 million above the 5% margin budget. [VaR, TVaR and funding gaps at 95% and 99%](docs/tail_capital_2024.md)

**Reinsurance decision.** In the independent reference case, paying BRL 500,000 for a BRL 10 million limit above BRL 40 million raises modeled RAROC but reduces economic profit by BRL 208,049 at a 10% capital cost. [Compare the six covers](docs/reinsurance_2024.md) · [See the maximum bids and winners](docs/reinsurance_value_2024.md) · [Download the offline price and RAROC calculator](https://github.com/jsjaramillod/seguro-cafetero-sisser/raw/refs/heads/main/portfolio/reinsurance_2024.html)

## Original calculator scenarios

| Per-policy result | Reference frequency of 3.42% | Scenario frequency of 30% |
|---|---:|---:|
| Pure premium (expected indemnity cost) | BRL 7,921.52 | BRL 21,319.52 |
| Commercial premium required for a 5% margin | BRL 11,316.45 | BRL 30,456.45 |
| Average recorded net premium | BRL 25,945.18 | BRL 25,945.18 |
| Estimated margin at the recorded premium | 44.47% | −7.17% |

At the reference frequency, the recorded premium covers the target. If 30% of policies with an unknown outcome had received a payment, the required premium would exceed the recorded average by **BRL 4,511.27 per policy**. Both scenarios use an average positive payment of BRL 156,636.56. The illustrative pricing assumptions allocate 15% of the commercial premium to expenses, 10% to commissions and 5% to the target margin. This retrospective analysis uses nominal Brazilian reais (BRL) per policy for its coverage term. [Pricing assumptions, historical validation and underwriting decision](portfolio/pricing_case.md)

## Run the calculator

From the repository root, run the following command with Python 3. The demo uses the standard library and four annual portfolio aggregates included with the project.

```sh
python3 app/pricing_calculator.py
```

The calculator opens on the reference case. Select `1`, enter `30` and press Enter to reproduce the second scenario. You can also change the average payment, expenses, commissions and target margin. Enter `r` to restore the reference or `q` to quit. On macOS, the launcher also opens from Finder. [Five-minute interview guide](portfolio/interview_guide.md) · [Mac launcher](Open%20Pricing%20Calculator.command)

## Explore the evidence

| Question | Where to look |
|---|---|
| How do the policy records become a price? | [Data preparation](sql/00_load_coffee.sql) · [Pricing SQL](sql/24_pricing_calculator.sql) |
| How are unknown payment outcomes handled? | [Missing indemnity amounts](docs/missing_indemnity_amounts.md) · [Historical validation of frequency estimates](results/brasilseg_mg_frequency_rules_2022_2024.csv) |
| Where did the data come from? | [Source, extract version and full rebuild](data/README.md) · [Annual aggregates used by the demo](data/demo.sql) |
| Which municipal coffee indicators were available when policies were proposed? | [Campos Gerais and Minas Gerais coverage](docs/economic_coverage_2024.md) · [SQL by municipality and release date](sql/25_economic_coverage.sql) |
| How large is the premium after federal support relative to coffee output? | [Economic analysis of Campos Gerais and Minas Gerais](docs/coffee_premium_burden_2024.md) · [Aggregate results](results/coffee_premium_burden_2024.csv) |
| How much does Gamma severity change the pure premium on the 2024 portfolio? | [2024 quote comparison](docs/gamma_quote_2024.md) · [Scenario results](results/gamma_quote_2024.csv) |
| How accurately can we estimate the amount paid on a coffee policy with a positive indemnity? | [Gamma severity model and underwriting implications](docs/payment_severity.md) · [Annual indemnity amounts and errors](results/payment_severity_by_year.csv) |
| Does a random forest improve annual payment forecasts? | [Random forest comparison](docs/payment_forest.md) · [Annual counts and probability scores](results/payment_forest_by_year.csv) |
| Do pruned trees or a municipal-to-state coffee value improve payment estimates? | [Model comparison and underwriting decision](docs/relative_price_tree.md) · [Backtest scores](results/relative_price_tree_summary.csv) |
| How sensitive is the model to coffee values beyond its training range? | [Price sensitivity and underwriting decision](docs/payment_frequency_price_stability.md) |
| Did the IBGE model still improve forecasts in 2025? | [2025 forecasts and outcome availability](docs/payment_frequency_2025.md) |
| Does logistic regression improve payment-frequency estimates? | [Time-based model comparison](docs/payment_frequency_ml.md) · [Annual predictions and scores](results/payment_frequency_ml_by_year.csv) |
| When does the underwriting decision change? | [Margins by scenario](results/brasilseg_mg_margin_at_recorded_premium_2024.csv) · [Demo tests](tests/test_public_demo.py) |

The demo runs the pricing query against an in-memory SQLite database. When a full local database is available at `data/derived/coffee.sqlite`, the launcher opens it read-only. Run the command below to verify both pricing decisions. GitHub Actions runs these checks on pushes and pull requests. [Verification workflow](.github/workflows/verify.yml)

```sh
python3 -B -m unittest discover -s tests -p 'test_public_demo.py'
```
