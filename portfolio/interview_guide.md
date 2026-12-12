# A five-minute insurance pricing demo

**Brasilseg coffee insurance · Minas Gerais, Brazil · 2024 underwriting cohort**

Would the recorded premium cover expected indemnities and leave a 5% margin? The answer depends on how many of the 865 policies with an unknown indemnity outcome actually received a payment. [One-page underwriting brief](underwriting_brief.pdf)

## Open the baseline quote

From the repository root, run `python3 app/pricing_calculator.py`. On macOS, double-click the launcher in Finder. The calculator opens with the baseline assumptions and uses the standard Python and SQLite libraries. [Mac launcher](../Open%20Pricing%20Calculator.command) · [Python application](../app/pricing_calculator.py)

The portfolio includes 2,688 policies and BRL 16,659,675.34 in known indemnities. The baseline assumes that the 865 policies with a dash in the indemnity field have the payment frequency observed in 2023, when 33 of 965 policies with recorded outcomes received a payment. It uses the average of all 533 positive payments recorded from 2021 to 2023. Expenses, commissions and margin are illustrative percentages of the commercial premium.

| Input or result | Baseline | Change only the payment frequency |
|---|---:|---:|
| Payment frequency among the 865 policies | 3.42% | 30.00% |
| Mean payment if paid | BRL 156,636.56 | BRL 156,636.56 |
| Expenses / commissions / target margin | 15% / 10% / 5% | 15% / 10% / 5% |
| Pure premium per policy | BRL 7,921.52 | BRL 21,319.52 |
| Required commercial premium per policy | BRL 11,316.45 | BRL 30,456.45 |
| Average recorded net premium per policy | BRL 25,945.18 | BRL 25,945.18 |
| Estimated margin at the recorded premium | 44.47% | −7.17% |
| Does the recorded premium meet the 5% target? | Yes | No |

## Change one assumption

Choose **1**, enter **30** and press Enter. The required commercial premium increases to BRL 30,456.45, leaving a shortfall of **BRL 4,511.27 per policy** against the recorded premium. The 30% illustrates a frequency close to the pooled historical estimate of 29.24%. Press **r** to restore the baseline or **q** to quit. Each of the five assumptions can be changed independently.

## Interview walkthrough

| Time | What to show | What to say |
|---|---|---|
| 0:00–1:00 | The underwriting question | “I wanted to know whether the recorded premium for Brasilseg’s 2024 coffee portfolio would have covered payments and left a 5% margin. I had to decide how to price 865 policies with an unknown payment outcome.” |
| 1:00–2:00 | The baseline quote | “I used the previous year’s frequency. It came closer to the reported number of paid policies in both cohorts where it differed from the pooled estimate. That gave me a pure premium of BRL 7,921.52 and a required commercial premium of BRL 11,316.45 per policy.” |
| 2:00–3:30 | Change the first assumption to **30** | “I chose 30% because the pooled historical frequency was 29.24%. The required premium now exceeds the recorded premium by BRL 4,511.27 per policy. The margin at the recorded premium falls from 44.47% to −7.17%.” |
| 3:30–5:00 | The intersection on the graph | “At the historical mean payment, the threshold is approximately 23.74%. With up to 205 paid policies among the 865, the recorded premium still supports the 5% target. A 206th payment would take it below target. I would request settlement records and open claim files to update the assumptions.” |

For a renewal, I would reconcile earned premiums and actual expenses, then update severity, exposure and coverage terms for the new policy period. This demonstration uses the 2024 cohort and nominal Brazilian reais per policy term.

## Run the calculation in SQL

The query returns one row for the five inputs. The pure premium spreads known indemnities and expected additional payments across all policies. The required commercial premium divides the pure premium by the share of the price available for indemnities. To calculate the estimated margin at the recorded premium, the query deducts expenses, commissions and expected indemnities. A positive price gap indicates how much more the portfolio would need per policy to meet the target. Comparisons use unrounded amounts. [Pricing SQL](../sql/24_pricing_calculator.sql)

Run this example from the repository root.

```sh
sqlite3 -line :memory: \
  ".read data/demo.sql" \
  ".parameter set :frequency_pct 30" \
  ".read sql/24_pricing_calculator.sql"
```

Omit the parameter line to reproduce the baseline. In a SQL editor, you can also edit the query’s single `VALUES` row. A `NULL` parameter retains its baseline assumption. An explicit zero uses zero. [Baseline results](../results/pricing_reference_2024.csv) · [Aggregate demo data](../data/demo.sql) · [Rationale and validation](pricing_case.md)
