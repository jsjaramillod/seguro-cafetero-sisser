# How did the 2024 coffee insurance estimates compare with later SISSER payments?

**Brasilseg · Minas Gerais · 2024 underwriting year**

SISSER’s December 2026 release reports **BRL 6,321,178.87 on 38 policies** that originally had a dash. Those payments alone exceeded the calculator’s forecast for all 865 dashes by **BRL 1,687,820.83 (36.43%)** and the policy Gamma forecast by **BRL 4,011,681.03 (173.70%)**. The release records 67 more of the dashes at zero. The other 760 have no indemnity row. [Official indemnity data](https://dados.agricultura.gov.br/dataset/sisser3/resource/23306c84-5f54-49b5-bd70-16ab261f2ba6) · [Forecast comparison](../results/dash_forecast_comparison_2024.csv)

## What the original estimates missed

The original quotes applied the same payment probability to every dash, using 33 positive payments among 965 reported policies in 2023. This implied 29.58 paid policies across the 865. The 38 identified payments already represent 4.39% of that group, above the 3.42% assumption. Their mean amount was BRL 166,346.81. [Original quote and assumptions](gamma_quote_2024.md)

| Original severity assumption | Forecast for all 865 (BRL) | Published subtotal above that forecast (BRL) | Forecast for the 105 with a new amount (BRL) | Predicted mean if paid on the 38 positives (BRL) |
|---|---:|---:|---:|---:|
| Calculator, pooled 2021–2023 mean | 4,633,358.04 | 1,687,820.83 | 562,430.74 | 156,636.56 |
| 2023 mean | 2,378,189.10 | 3,942,989.77 | 288,681.91 | 80,397.70 |
| Policy Gamma fitted on 2023 | 2,309,497.84 | 4,011,681.03 | 277,870.68 | 76,559.76 |

**Two comparisons answer different questions.** The full-group comparison shows how much the amount already published exceeds each original budget. The matched comparison sums the forecasts for the exact 105 proposals with a new numeric amount, including all 67 zeros. Their original expected count was 3.59. The Gamma comparison uses each proposal’s saved prediction. The two flat-severity estimates use the exact fraction 33/965 and each original conditional mean. [Archived scenario totals](../results/gamma_quote_2024.csv)

Only 12.14% of the dashes have a published outcome. The 105 matched policies form a selected subset. Applying their 36.19% positive share to the remaining 760 would require evidence about how outcomes entered the file. The calculator came closest to the documented subtotal, and the Gamma underestimated the average among the 38 identified payments by more than half. The remaining unknown outcomes and possible revisions limit conclusions about final losses or future model performance.

## What changed across the entire portfolio?

The December policy file retains all 2,688 original proposals and adds one with no matching indemnity. The table below follows the original cohort. The extra policy appears separately as `added` in the downloadable reconciliation. [Policy release](https://dados.agricultura.gov.br/dataset/sisser3/resource/685be178-e946-4956-820e-27c10e40305d) · [Reconciliation by status](../results/indemnity_reconciliation_2024.csv)

| Original status | Original policies | New positive | New explicit zero | No new row | New published subtotal (BRL) |
|---|---:|---:|---:|---:|---:|
| Dash | 865 | 38 | 67 | 760 | 6,321,178.87 |
| Explicit zero | 1,624 | 73 | 111 | 1,440 | 12,795,074.02 |
| Positive | 199 | 8 | 16 | 175 | 1,025,057.54 |
| **Total** | **2,688** | **119** | **194** | **2,375** | **20,141,310.43** |

**The new file revises earlier information.** On the 208 policies with numeric amounts in both releases, the subtotal changed from BRL 2,800,629.10 to BRL 13,820,131.56, an increase of BRL 11,019,502.46. Of the eight positive amounts appearing as positive in both files, four rose and four fell. Another 16 moved from a positive amount to zero. The 175 earlier positive records absent from the new indemnity file accounted for BRL 13,859,046.24 in the original extract.

For underwriting, I would retain the original quote as a historical benchmark and request dated payment, reversal and closure records before updating the portfolio’s pure premium or margin. Adding the new payments to the old portfolio total would mix two releases with conflicting amounts. The BRL 20.14 million figure is the subtotal published on the 313 matched policies. The differences between releases do not establish the timing or reason for a payment change.

[Next step · Recalculate the pure premium and test the 5% margin under three reconciliation rules](reconciled_pricing_2024.md)

## Data controls

- Start from the September 3, 2025 SISSER extract and the forecasts archived in [the original Gamma quote commit](https://github.com/jsjaramillod/seguro-cafetero-sisser/commit/5fdf5797e773c316a99f29835969e057faa6a317). The local comparison reads the saved probabilities and conditional amounts. It uses the published forecast totals as a cross-check. The later file contains no settlement timeline, so this is a comparison between data releases.
- Select 2024 coffee policies for Brasilseg in Minas Gerais. Match `ID_PROPOSTA` and independently require agreement on insurer, underwriting year and `NR_APOLICE`, preserving leading zeros. All original keys reconcile. Both the CSV and spreadsheet versions of the new indemnity file produced the same matched IDs, transition counts and amount totals. [SISSER catalogue](https://dados.agricultura.gov.br/dataset/sisser3) · [Spreadsheet release](https://dados.agricultura.gov.br/dataset/sisser3/resource/dddcc7cd-d677-4cf2-9e76-3726f987a924)
- SISSER aggregates multiple postings to one policy record. Use integer centavos and reject duplicate keys. A zero can indicate a reported event with zero indemnity. Keep each absent record unknown for the new release. The original amount stays available for audit. Blank monetary cells in the reconciliation indicate that no numeric amount was available for that calculation. [Official dictionary, pp. 2 and 4](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/5063dcf2-14ee-4619-983c-b2d64c5a97cb/download/dicionario_dados_sisser_atualizado.pdf#page=4)

## Reproduce the reconciliation

Use the original [historical database](../data/README.md) and the [Python environment and archived quote inputs](gamma_quote_2024.md#reproduce). The two new files below are UTF-8. Save them under `data/raw/` using the indicated names. The December 2026 policy CSV contains 657,711 data rows and the indemnity CSV contains 360,994. Later releases can change the figures. Check the SHA-256 values before reproducing this comparison.

| Input | SHA-256 of the uncompressed CSV |
|---|---|
| [sisser_policies_2021_2025.csv](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/685be178-e946-4956-820e-27c10e40305d/download/sisser_apolices_2021_2025.csv) | `35f632f8a9cc49503e1d568539b7ef85e5ab30d1916c0fa1419384e814b52793` |
| [sisser_indemnities_2006_2025.csv](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/23306c84-5f54-49b5-bd70-16ab261f2ba6/download/base_indenizadas_2006-2025.csv) | `915bba636f9d74cfeed992fc18743302436128d4bd94bdf936e1de4a8262af50` |

Run from the repository root. The first command reconstructs the policy forecasts only on a fresh checkout where the local forecast file is missing.

```sh
test -f data/derived/gamma_quote_2024_dash_predictions.csv || .venv/bin/python -m ml.gamma_quote_2024
.venv/bin/python -m ml.claims_reconciliation
.venv/bin/python -m unittest discover -s tests -p 'test_ml_claims_reconciliation.py'
```

The [Python loader](../ml/claims_reconciliation.py) opens the historical database read-only and stages the new inputs in temporary tables. The [SQL reconciliation](../sql/32_reconcile_indemnities_2024.sql) produces the status and forecast tables above. The local file `data/derived/indemnity_reconciliation_2024_detail.csv` contains both release amounts and the original Gamma forecasts by policy. Only aggregates are published.
