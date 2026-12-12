# How much coffee output did the 2024 insurance premium represent?

For Brasilseg’s 50 coffee policies in **Campos Gerais**, the premium after the recorded federal subsidy averaged **BRL 823.52 per insured hectare**. Using the municipal survey editions published before the proposal dates, that amounted to **BRL 2.86 per BRL 100 of gross coffee output**. Before federal support, it was BRL 4.76 per BRL 100. The comparable Minas Gerais portfolio averaged BRL 4.11 after support. [Aggregate results](../results/coffee_premium_burden_2024.csv)

| 2024 portfolio | Comparable policies | Insured hectares in comparison | Premium before federal support (BRL/ha) | Premium after federal support (BRL/ha) | Reference output (BRL/ha) | After-support premium / reference output |
|---|---:|---:|---:|---:|---:|---:|
| Campos Gerais | 50 / 50 | 566 | 1,372.53 | 823.52 | 28,828.13 | 2.86% |
| Minas Gerais, including Campos Gerais | 2,687 / 2,688 | 38,565 | 1,806.59 | 1,097.01 | 26,661.37 | 4.11% |

## Why a lower price per hectare can take a larger share of output

Within Campos Gerais, the 37 policies linked to the 2022 agricultural survey averaged **BRL 848.56/ha** after support, or **2.69%** of reference output. The 13 linked to the 2023 survey averaged only **BRL 756.54/ha**, yet the share was **3.49%**. The newer survey valued coffee production at BRL 21,691.18/ha, compared with BRL 31,495.82/ha in the previous survey. These are two groups of policies written in 2024. Their municipal benchmarks and insured exposures differ. [Municipal indicators by release](../results/campos_gerais_pam_by_release_2024.csv)

## Calculation

1. For each policy, subtract the recorded federal subsidy (`VL_SUBVENCAO_FEDERAL`) from SISSER’s premium (`VL_PREMIO_LIQUIDO`). In Campos Gerais this gives BRL 776,852.98 less BRL 310,740.98, or **BRL 466,112.00**. The PSR applies the subsidy as a discount on the premium. Additional state or local support, other charges and actual cash payments would be needed to establish the producer’s final outlay. [SISSER field dictionary, p. 2](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf#page=2) · [Official PSR report, p. 10](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/relatorios/relatorio-geral-psr-2024.pdf#page=10)
2. Take the latest eligible municipal PAM release for that proposal. Divide its coffee production value in BRL by harvested hectares. Multiply this municipal reference by the policy’s insured area (`NR_AREA_TOTAL`). Each policy contributes its own area and reference year. The reference output across the 50 policies is **BRL 16,316,719.34**. [Release-date rules and revision limits](economic_coverage_2024.md) · [PAM variables and units](../data/ibge/README.md)
3. Divide the sum of premiums after federal support by the sum of reference output on the same eligible policies. For the cost per hectare, divide that same premium total by the sum of insured hectares. Reported premiums and subsidies are summed in integer centavos. Insured hectares count exposure across policies and may include the same land under more than one contract. [SQL calculation](../sql/26_coffee_premium_burden.sql)

All 2,688 policies have positive insured area and a recorded subsidy within the premium. One policy covering 40 hectares in Pains has a municipal benchmark of zero harvested hectares and zero output. Its policy and area count toward the portfolio totals. The matched monetary amounts and ratios use the other 2,687 policies. Explicit zero subsidies are valid. Missing subsidies stay unknown.

**Interpretation.** This is a retrospective comparison of issued premiums and subsidies with nominal, reference-year municipal output. The municipal survey provides a gross production benchmark. Farm receipts, production costs and other household income would be needed to measure affordability for an individual producer. The proposal date approximates the quote date, and historical IBGE observations may have been revised since publication. For predictive work, final issued premiums and approved subsidies would also need a separate check of when they became known.

## Reproduce the results

From the project root, run the full rebuild once to load the insured area and subsidy fields. The pinned IBGE input is included. On subsequent runs the last command alone refreshes the economic comparison. The full municipal export is written locally to `results/coffee_premium_burden_by_municipality_2024.csv`. [SISSER rebuild prerequisites](../data/README.md)

```sh
sqlite3 data/derived/coffee.sqlite < sql/rebuild.sql
sqlite3 data/derived/coffee.sqlite < sql/26_coffee_premium_burden.sql
```
