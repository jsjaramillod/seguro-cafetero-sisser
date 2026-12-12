# Did IBGE improve the 2025 payment forecast?

**The available 2025 SISSER file supports three forecasts for 756 Brasilseg coffee policies in Minas Gerais, but no accuracy ranking.** Every indemnity field in this cohort contains a dash. The version of the SISSER dictionary published in December 2026 defines a dash as information that was not provided. All 756 policies were still within their coverage terms when the file was updated on September 3, 2025. [Official 2025 CSV resource](https://dados.agricultura.gov.br/dataset/sisser3/resource/ac7e4351-974f-4958-9294-627c5cbf289a) · [Revised dictionary, p. 4](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/5063dcf2-14ee-4619-983c-b2d64c5a97cb/download/dicionario_dados_sisser_atualizado.pdf#page=4)

| Unchanged model specification | Expected policies with a positive payment | Predicted payment frequency |
|---|---:|---:|
| Previous-year frequency | 82.53 | 10.92% |
| Logistic regression with policy data | 84.95 | 11.24% |
| Logistic regression with policy and IBGE data | 55.89 | 7.39% |

The IBGE model projects **26.64 fewer paid policies** than the previous-year rule. That difference says how much the forecast changes. Observed payment frequency, absolute count error and Brier score remain undefined. The results CSV leaves the unavailable metrics empty. [Aggregate model output](../results/payment_frequency_2025_holdout.csv)

## Which 2025 policies could be checked?

I checked the Ministry’s SISSER catalogue on December 12, 2026. Its 2025 CSV and companion XLSX were both last modified on September 3, 2025. Each contained 46,137 national policies and a dash for every indemnity amount. The newest policy issue date in the CSV was August 21, 2025. This is a partial-year extract. The 756 policies in scope cover 166 municipalities. Their proposals ran from December 30, 2024 to July 29, 2025, issue dates from January 7 to July 31, 2025, and coverage end dates from December 30, 2025 to July 29, 2026. The file modification date identifies the snapshot. SISSER does not supply a separate payment valuation date for these policies. [Cohort audit](../results/payment_frequency_2025_source_audit.csv) · [Ministry catalogue and resource timestamps](https://dados.agricultura.gov.br/api/3/action/package_show?id=sisser3)

The catalogue update on December 11, 2026 changed the **data dictionary**. The dictionary describes a separate 2006–2025 indemnities workbook, `BASE_INDENIZADAS_2006-2025`, joined by `ID_PROPOSTA`, and says 2025 figures from the first insurer submission may be revised. The public Ministry catalogue still linked the earlier policy files at the time of this check. I could not verify a downloadable policy-level copy of that separate workbook. The Ministry also distinguishes the Atlas underwriting dashboard from the separately collected indemnity data. [Revised dictionary, p. 2](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/5063dcf2-14ee-4619-983c-b2d64c5a97cb/download/dicionario_dados_sisser_atualizado.pdf#page=2) · [SISSER catalogue](https://dados.agricultura.gov.br/dataset/sisser3) · [Atlas methodology, section 10](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/nota-metodologica-atlas-do-seguro-rural.docx/@@download/file/Nota%20Metodol%C3%B3gica%20-%20Atlas%20do%20Seguro%20Rural.pdf#page=18)

## How the three forecasts were produced

All three methods follow the previously published one-year training rule. I fitted them on the same **1,823 reported 2024 policies**, of which **199** had a positive payment, and applied them to the same 756 policies without retuning. The policy model uses insured hectares and sum insured per hectare. The economic model adds municipal coffee yield and nominal production value per tonne. The eligible PAM survey was **2023 for all 756 proposals**. IBGE published the 2024 survey on September 11, 2025, after the last proposal in the extract. Two policies lacked the economic indicators and used the same training-median imputation as in the historical comparison. [Historical model and validation](payment_frequency_ml.md) · [IBGE publication calendar](https://www.ibge.gov.br/en/statistics/economic/agriculture-forestry-and-fishing/16773-municipal-agricultural-production-temporary-and-permanent-crops.html?edicao=41332&t=destaques)

Each expected count sums the 756 individual model probabilities. For example, the baseline is 756 × 199 / 1,823 = 82.53. This projection assumes that a frequency learned from policies with reported outcomes transfers to the unreported 2025 cohort. The calculation is retrospective. The file used to train the 2024 cohort was released after the 2025 proposals in this extract, and claim settlement timestamps are unavailable.

## How to resolve the comparison

When dated outcomes become available, match them to the saved forecasts by `ID_PROPOSTA`. Record the claims cutoff and payment status, scoring all three methods on identical policies at comparable development ages. A missing match stays unknown unless the source confirms closure without payment. Calculate the count error and Brier score on policies with verified outcomes. Use the entire 756-policy forecast only if every outcome is known.

With all outcomes verified, the comparison by **absolute count error** has a concrete threshold. If at most **69** policies received payment, the IBGE forecast is closest. From **70 through 83** the previous-year frequency is closest, and from **84** the policy-only model is closest. These thresholds are the midpoints of the unrounded forecasts. Brier scoring also requires knowing which individual policies received a payment.

## Reproduce the snapshot

Start from the previous milestone’s rebuilt SQLite database and Python environment. Download the official semicolon-delimited, ISO-8859-1 CSV and place it under `data/raw/`. The published SHA-256 below pins the exact snapshot used in this project. The comparison uses the existing IBGE inputs and the same SQL feature definitions as the historical evaluation. [Setup and model dependencies](payment_frequency_ml.md) · [Holdout SQL](../sql/28_payment_frequency_2025.sql) · [Forecast and scoring code](../ml/holdout_2025.py)

```sh
curl --fail --location --retry 3 --tls-max 1.2 --user-agent 'Mozilla/5.0' \
  -H 'Accept: text/csv,*/*' \
  'https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/ac7e4351-974f-4958-9294-627c5cbf289a/download/dados_abertos_psr_2025csv.csv' \
  --output data/raw/sisser_2025.csv
echo 'bf7c7f97415463bec4f46d3767844e8074c4a84c53c475f9630b482df0ea2c1f  data/raw/sisser_2025.csv' | shasum -a 256 -c - &&
  gzip -nc data/raw/sisser_2025.csv > data/raw/sisser_2025.csv.gz &&
  sqlite3 -bail data/derived/coffee.sqlite < sql/28_payment_frequency_2025.sql &&
  .venv/bin/python -m ml.holdout_2025
```

The public outputs contain only aggregates. The forecast file in `data/derived/payment_frequency_2025_predictions.csv` stays local and contains the proposal key and the three probabilities for later matching.
