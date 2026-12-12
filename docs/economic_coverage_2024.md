# Which municipal coffee data were available when Brasilseg priced the 2024 cohort?

In **Campos Gerais**, the latest eligible IBGE coffee survey has usable economic data for **50 of 50 policies** and **BRL 20,285,977.19 of BRL 20,285,977.19 insured**. Two survey years apply to the same policy cohort. The split below reconstructs availability at the proposal date using the official release calendar and the municipal figures in the saved SIDRA extract. [Coverage totals](../results/economic_coverage_2024.csv) · [Results by release](../results/campos_gerais_pam_by_release_2024.csv)

| PAM reference year | Published | Policies | Share of policies | Sum insured (BRL) | Share of sum insured |
|---|---|---:|---:|---:|---:|
| 2022 | Sep 14, 2023 | 37 | 74.00% | 14,913,867.61 | 73.52% |
| 2023 | Sep 12, 2024 | 13 | 26.00% | 5,372,109.58 | 26.48% |

Using 2023 survey data for all 50 policies would introduce future information for 37 proposals. The 2022 observation for Campos Gerais gives 16,270 harvested hectares, 24,987 tonnes and BRL 512.437 million of production value. The 2023 observation gives 20,957 hectares, 32,698 tonnes and BRL 454.582 million. These figures describe the municipality’s entire coffee crop. [IBGE municipal observations](../data/ibge/pam_coffee_mg.csv) · [IBGE release dates](https://www.ibge.gov.br/en/statistics/economic/agriculture-forestry-and-fishing/16773-municipal-agricultural-production-temporary-and-permanent-crops.html?edicao=41332&t=destaques)

## Results for all of Minas Gerais

| Data in the latest eligible release | Policies covered / total | Policy coverage | Sum insured covered / total (BRL) | Insured-value coverage |
|---|---:|---:|---:|---:|
| Three reported numeric fields, including explicit zeros | 2,688 / 2,688 | 100.0000% | 1,448,699,913.89 / 1,448,699,913.89 | 100.0000% |
| All three fields positive and usable for coffee unit-value and yield comparisons | 2,687 / 2,688 | 99.9628% | 1,448,225,350.82 / 1,448,699,913.89 | 99.9672% |

All 232 insured municipalities matched by code. In Pains the eligible survey reports zero harvested hectares, zero tonnes and zero production value. This is a valid reported observation, but both yield (tonnes per hectare) and unit value (BRL per tonne) would require division by zero. Its exposure stays in both denominators. All 25 Campos Gerais policies with a dash in SISSER’s indemnity field also stay in the analysis. [Coverage SQL](../sql/25_economic_coverage.sql)

## How to reproduce the join

1. Select the Brasilseg coffee policies written in 2024 with the insured property in Minas Gerais. Use the seven-digit property municipality code, `CD_GEOCMU`, as the geographic key. Use the proposal contracting date, `DT_PROPOSTA`, as the closest available proxy for the quote. An actual quote could have been given earlier. [SISSER data dictionary, page 2](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf#page=2)
2. For each proposal, select the latest PAM publication strictly before the proposal date. Dates have day precision. The 26 statewide proposals dated September 12, 2024 use the 2022 release. The earliest proposal for the statewide 2024 cohort was December 29, 2023. The two releases above cover the full date range.
3. Left join the selected reference year and municipality code to the three IBGE observations. Count reported and usable outcomes separately. A missing code, date or observation stays in the denominator. Each policy appears once. Divide covered policy counts by all policies and covered sums insured by the entire sum insured. The insured amount is SISSER’s `VL_LIMITE_GARANTIA`, aggregated in integer centavos.
4. Run the full rebuild from the repository root, or rerun just `sqlite3 data/derived/coffee.sqlite < sql/25_economic_coverage.sql` after loading proposal dates and the pinned PAM input. This exports the two linked summaries and all 232 municipal rows to `results/economic_coverage_by_municipality_2024.csv`. [Full rebuild](../data/README.md) · [Economic input and download instructions](../data/ibge/README.md)

**Historical limitation.** IBGE revises municipal data after initial publication. The release dates identify which survey year had been published. The values and missing-data statuses are reconstructed from the December 12, 2026 extract. Verifying exactly what an underwriter saw in 2024 would require contemporaneous municipal snapshots and the actual quote timestamp. [IBGE revision policy](https://www.ibge.gov.br/en/statistics/economic/agriculture-forestry-and-fishing/16773-municipal-agricultural-production-temporary-and-permanent-crops.html?edicao=41332&t=destaques) · [IBGE period metadata](https://servicodados.ibge.gov.br/api/v3/agregados/1613/periodos)

The next analysis uses the matched releases to compare the premium after federal support with municipal coffee output per hectare. [Premium and output comparison](coffee_premium_burden_2024.md)
