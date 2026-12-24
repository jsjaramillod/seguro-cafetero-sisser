# Does the 2024 coffee premium still cover a 5% margin?

**Brasilseg · Minas Gerais · 2,688 policies · BRL per policy for the coverage term**

**Yes under the original payment assumptions.** Giving priority to the latest reported amount raises the estimated pure premium from **BRL 7,921.52 to BRL 14,163.42**. The estimated margin on recorded premiums falls from 44.47% to **20.41%**. If 15% of the 760 unresolved policies paid the historical mean, this margin would fall to **0.64%**.

I would use the latest reported amount as a working estimate, keep the earlier amount when the new file is silent and monitor the higher-amount scenario until the insurer confirms reversals. Both the reconciliation rule and the remaining payments can change the decision. The two SISSER releases cannot establish the final underwriting result.

[All 15 scenarios](../results/reconciled_pricing_2024.csv) · [Payment limits](../results/reconciled_margin_limits_2024.csv) · [SQL](../sql/33_reconciled_pricing_2024.sql)

## Which amount should count?

The [release comparison](indemnity_reconciliation_2024.md) follows the original 2024 policies and excludes one later addition. A total of 1,928 policies have a number in at least one release. Of the 208 with two numbers, 97 differ. Each rule takes one amount per policy, accepts an explicit zero and uses the sole available amount when only one file has a number. The 760 with neither amount remain unresolved under every rule.

The following comparison holds the frequency and severity assumptions fixed. The 2023 frequency of 33/965 and the 2021–2023 mean positive payment of BRL 156,636.56 imply 25.99 expected additional payments costing BRL 4,070,927.29 across those 760 policies.

| Rule when both releases have an amount | Selected indemnities (BRL) | Pure premium (BRL) | Commercial premium needed for 5% (BRL) | Estimated margin |
|---|---:|---:|---:|---:|
| Original amount | 22,980,854.21 | 10,063.91 | 14,377.01 | 36.21% |
| **Latest amount** | **34,000,356.67** | **14,163.42** | **20,233.46** | **20.41%** |
| Higher amount on each policy | 36,497,502.64 | 15,092.42 | 21,560.60 | 16.83% |

**Why does the latest estimate rise?** The [original calculator](../results/pricing_reference_2024.csv) allowed BRL 562,430.74 for the 105 dashes that now have amounts. Their 38 positive payments and 67 zeros total BRL 6,321,178.87. Revising policies that already had numbers adds a further BRL 11,019,502.46, or BRL 4,099.52 per policy across the portfolio. These revisions explain most of the increase.

The new indemnity file alone covers 313 policies and totals BRL 20,141,310.43. The latest-first rule retains BRL 13,859,046.24 for 175 earlier positive payments absent from that file. It also accepts 16 explicit revisions to zero. The higher-amount rule retains the earlier values for those 16 and four downward revisions between positive amounts, adding BRL 2,497,145.97. This is a sensitivity test of recorded amounts. Future payments can still exceed either estimate.

## How much do the 760 unresolved policies matter?

Each cell shows **pure premium in BRL / estimated margin**. The first row assumes no further cost while preserving the missing status. The Gamma row sums the [archived policy predictions](gamma_quote_2024.md) for the 760 alone. The two stress tests use the pooled mean positive payment. The 15% test separates the rules and the 30% test repeats the calculator’s original stress frequency on the smaller unresolved group.

| Assumption for the 760 | Original amount | Latest amount | Higher amount |
|---|---:|---:|---:|
| No further payments | 8,549.42 / 42.05% | 12,648.94 / 26.25% | 13,577.94 / 22.67% |
| 3.42% with policy Gamma | 9,305.24 / 39.13% | 13,404.76 / 23.33% | 14,333.75 / 19.75% |
| 3.42% with pooled mean | 10,063.91 / 36.21% | **14,163.42 / 20.41%** | 15,092.42 / 16.83% |
| 15% or 114 payments | 15,192.49 / 16.44% | 19,292.01 / 0.64% | 20,221.01 / −2.94% |
| 30% or 228 payments | 21,835.56 / −9.16% | 25,935.08 / −24.96% | 26,864.08 / −28.54% |

The 38 newly documented payments already exceed the original expected count of 29.58 for **all 865** dashes. I retain 33/965 for comparability. The publication process may favor claims with payments, so applying 38/105 directly to the remaining group would require further evidence. These scenarios carry no assigned probabilities.

## Where does the 5% margin disappear?

The original portfolio recorded BRL 69,740,638.24 in net premiums, or BRL 25,945.18 per policy. Expenses account for 15% and commissions for 10% under the [calculator assumptions](../sql/24_pricing_calculator.sql). Reserving another 5% for margin leaves 70% for indemnities, equivalent to a pure premium of about **BRL 18,161.62 per policy**.

| Rule | Available for the 760 (BRL) | Last count meeting 5% | Margin at limit | First count below 5% | Margin after one more |
|---|---:|---:|---:|---:|---:|
| Original amount | 25,837,592.56 | 164 | 5.21% | 165 | 4.99% |
| **Latest amount** | **14,818,090.10** | **94** | **5.14%** | **95** | **4.91%** |
| Higher amount | 12,320,944.13 | 78 | 5.15% | 79 | 4.92% |

The counts cover **all** payments among the 760 at the historical mean. The 38 newly reported payments are already in selected indemnities. At that mean, all rules pass through 78 payments, only the original and latest rules pass from 79 to 94, only the original rule passes from 95 to 164, and all fail from 165 onward. For different payment sizes, compare the total additional cost with the available amount.

**What would change the decision?** I would request dated payment and reversal records for the 97 conflicting amounts, confirmation of the 175 earlier positive payments missing from the latest file, and claim closure status for the 760 unresolved policies. I would review the estimate as these arrive. The first warning level is BRL 12.32 million in additional payments, the amount available under the higher-amount rule.

[Next step · Simulate the probability of falling below 5% when both payment counts and amounts vary](margin_risk_2024.md)

## Reproduce the estimates

Use the [versioned inputs and Python environment](indemnity_reconciliation_2024.md#reproduce-the-reconciliation), including the frozen Gamma predictions. From the repository root run the following commands.

```sh
.venv/bin/python -m ml.reconciled_pricing_2024
.venv/bin/python -m unittest discover -s tests -p 'test_ml_reconciled_pricing.py' -v
```

The [runner](../ml/reconciled_pricing_2024.py) opens the historical database read-only, rebuilds the reconciliation in temporary tables and checks the calculator against the archived quote. The original calculator and its published outputs stay unchanged. Only the two aggregate CSVs linked above are written.

- Pure premium equals selected indemnities plus estimated unresolved cost, divided by 2,688. The required commercial premium equals the pure premium divided by 0.70.
- Estimated margin equals 75% minus total estimated indemnities as a share of recorded net premiums. Positive headroom measures the additional cost the scenario can absorb before falling below 5%.
- SQL compares the unrounded total with the BRL 48,818,446.768 budget. The maximum paid count is the whole number of mean payments that fit in the remaining budget, capped at the unresolved count. The frequency limit in the CSV allows fractional expected counts. Currency and percentages in the tables are rounded for presentation.
