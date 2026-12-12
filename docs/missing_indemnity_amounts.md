# How the calculator treats a dash in the indemnity field

**Methodology decision of November 30, 2026.** A policy with `VALOR_INDENIZAÇÃO = '-'` counts toward portfolio exposure. Its payment outcome is unknown. The import retains the original dash and represents both the numeric amount and the positive-payment indicator as SQL `NULL`. This rule applies to coffee policies written from 2016 through 2024 in the SISSER extract released on September 3, 2025. [Official release](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4)

**December 12, 2026 update.** The revised SISSER dictionary now explicitly defines a dash as information that was not provided. It also explains that a reported event can have a zero indemnity amount. This confirms the existing treatment of missing payment outcomes. For its newly documented two-table format, the Ministry gives `ID_PROPOSTA` as the link between policies and indemnities. An unmatched record still needs a documented outcome before assigning a zero. [Revised SISSER dictionary, pp. 2 and 4](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/5063dcf2-14ee-4619-983c-b2d64c5a97cb/download/dicionario_dados_sisser_atualizado.pdf#page=4) · [2025 source check](payment_frequency_2025.md)

## What the official sources establish

- The SISSER dictionary defines `VALOR_INDENIZAÇÃO` as the amount paid in the event of a loss and `EVENTO_PREPONDERANTE` as the predominant cause. The dictionary available for the November 30 review did not explain the export convention. [SISSER data dictionary, page 2](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf#page=2)
- Resolution CGSR 73/2020 sets out how insurers submit claim notifications and updates from January 2021. It distinguishes an open or updated notification (`A`), a claim closed with payment (`I`), and a claim closed without payment (`S`). The extract omits the status field. An explicit zero can coexist with a claim, and a dash leaves the status unresolved. [Diário Oficial da União, June 23, 2020, section 1, page 3](https://pesquisa.in.gov.br/imprensa/servlet/INPDFViewer?captchafield=firstAccess&data=23%2F06%2F2020&jornal=515&pagina=3#page=1)
- The 2022 Rural Insurance Atlas methodology describes separate collection and a separate cutoff for its indemnity dashboard. Its paid-policy measure excludes zero amounts. The Atlas methodology describes a different data product. [Source and cutoff, page 18](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/nota-metodologica-atlas-do-seguro-rural.docx/@@download/file/Nota%20Metodol%C3%B3gica%20-%20Atlas%20do%20Seguro%20Rural.pdf#page=18) · [Paid-policy measure, page 22](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/nota-metodologica-atlas-do-seguro-rural.docx/@@download/file/Nota%20Metodol%C3%B3gica%20-%20Atlas%20do%20Seguro%20Rural.pdf#page=22)

## Preparing the outcome variable

The observable outcome is whether a policy has a positive payment on record at the data cutoff. Establishing whether a loss occurred and its ultimate settlement would require additional claims information.

| SISSER amount | Coffee policies | Positive-payment indicator | Use in pricing |
|---|---:|---|---|
| Positive | 3,717 | `1` | Include in exposure, frequency among reported policies and mean positive payment. |
| Explicit zero | 5,090 | `0` | Include in exposure and frequency among reported policies. Exclude from mean positive payment. |
| Dash | 42,300 | `NULL` | Include in exposure, premium totals and portfolio mix. Model the unknown payments by scenario. |

All 42,300 policies with a dash also lacked a reported cause. The other 8,807 had both an amount and a cause. This pattern appears across all nine insurers. The local database stores the original marker separately from the amount in centavos. [Results by insurer and year](../results/missing_amounts_by_insurer_year.csv) · [Import SQL](../sql/00_load_coffee.sql)

## Pricing implications

Positive payments account for **3,717 / 8,807 = 42.21%** of policies with a reported amount and **3,717 / 51,107 = 7.27%** of all policies in the extract. The payment frequency among the remaining 42,300 is unknown. Every reported amount was positive in the 2016–2020 cohorts, so a frequency calibrated only on those rows would also reflect how insurers reported data. [Reporting coverage by year](../results/indemnity_data_quality_by_year.csv)

Report payment frequency alongside the proportion of policies with a known amount, by insurer and year. For a pricing scenario, specify both the frequency and the mean positive payment assumed for policies with unknown outcomes. A claim’s recorded cause and indemnity amount become available after policy inception.

## Implementation and review

SQLite’s comparison with a missing numeric amount gives a three-state indicator.

```sql
SELECT indemnity_cents > 0 AS has_positive_payment, count(*) AS policies
FROM coffee_policies
GROUP BY has_positive_payment;
```

Revisit the rule if the Ministry publishes a definitive outcome mapping or if the policies can be reconciled to claim notifications, closures and payments at a comparable cutoff. Distinguish policies with no notification, a pending notification and a claim closed without payment. Apply any revised classification only to the insurers, years and policies supported by that evidence.
