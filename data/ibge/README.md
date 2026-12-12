# Municipal coffee observations from IBGE

The pinned CSV contains 1,704 municipality-year observations returned by Brazil’s Municipal Agricultural Production survey (PAM) for Minas Gerais, reference years 2022 and 2023. Table 1613 covers permanent crops. Classification 82, category 2723 selects total coffee in beans across varieties. The three variables are harvested area (216, hectares), production (214, tonnes), and production value (215, thousands of nominal BRL). Municipality codes are seven-digit text keys. [Table 1613 metadata](https://servicodados.ibge.gov.br/api/v3/agregados/1613/metadados) · [Official SIDRA extraction](https://apisidra.ibge.gov.br/values/t/1613/n6/in%20n3%2031/v/216,214,215/p/2022,2023/c82/2723)

In the JSON, IBGE uses `-` for an absolute zero, `0` for a rounded zero, `...` for unavailable data, `..` for an inapplicable value and `X` for a suppressed value. The CSV represents both kinds of numeric zero as `0` and the three nonnumeric markers as empty fields. The archived raw response preserves the original markers. The economic SQL keeps reported zeros distinct from unknowns. [IBGE coffee series and symbol legend](https://www.ibge.gov.br/explica/producao-agropecuaria/cafe/mg) · [Coverage methodology](../../docs/economic_coverage_2024.md)

## Reproduce the pinned input

The project retrieved the JSON on December 12, 2026. The SHA-256 of that response is `10389d31f80271485df3d13f9d637ad94145dbf4adbea362804de04d55965f0d`. The normalized UTF-8 CSV has SHA-256 `473c3eacf3ae42a884fe5ed955c651fe65d41320798001be1abfb4f1e23efa94`. IBGE lists October 23, 2026 as the latest table modification for both reference periods at retrieval. That is a series-level timestamp. Individual cells can have different revision histories. [Period metadata](https://servicodados.ibge.gov.br/api/v3/agregados/1613/periodos)

The full rebuild uses the included CSV offline. To compare a fresh official download with the saved input, run the following commands from the project root. A difference can indicate a source revision.

```sh
mkdir -p data/raw
curl --fail --location 'https://apisidra.ibge.gov.br/values/t/1613/n6/in%20n3%2031/v/216,214,215/p/2022,2023/c82/2723' \
  --output data/raw/pam_latest.json
python3 data/ibge/prepare_pam.py < data/raw/pam_latest.json > data/raw/pam_latest.csv
diff -u data/ibge/pam_coffee_mg.csv data/raw/pam_latest.csv
```

## Historical inputs for the payment-frequency backtest

The earliest proposal in the 2021–2024 Brasilseg Minas Gerais cohorts was dated December 4, 2020. The latest PAM available then was the 2019 survey. The historical CSV adds 2,556 municipality-year observations covering 2019, 2020 and 2021. Together with the 2022–2023 file it provides five reference years with identical units and municipal keys. [Historical observations](pam_coffee_mg_history.csv) · [2022–2023 observations](pam_coffee_mg.csv)

| PAM reference year | Publication date |
|---:|---|
| 2019 | October 1, 2020 |
| 2020 | September 22, 2021 |
| 2021 | September 15, 2022 |
| 2022 | September 14, 2023 |
| 2023 | September 12, 2024 |

Assign the latest edition published **before** the proposal day. This keeps proposals on the publication date on the prior edition because SISSER has no quote time. IBGE can revise individual historical observations. The pinned values reproduce the current extract using the historical release calendar. An exact reconstruction of the published values on any date would require archived copies from those dates. [Machine-readable release calendar](pam_release_dates.csv) · [IBGE release announcements and revisions](https://www.ibge.gov.br/en/statistics/economic/agriculture-forestry-and-fishing/16773-municipal-agricultural-production-temporary-and-permanent-crops.html?edicao=41332&t=destaques)

The 2019–2021 JSON retrieved on December 12, 2026 has SHA-256 `971d74c7fe4a629f102f7fa6f4ee590413f379959201aecad924bdec9dd4eb56`. The normalized CSV has SHA-256 `be8f8cf7e40ab34ee17f242e3e341ac86ca2f73a9bd814412be704aeec224d6f`. To check a fresh download, run from the project root. [Official SIDRA extraction](https://apisidra.ibge.gov.br/values/t/1613/n6/in%20n3%2031/v/216,214,215/p/2019,2020,2021/c82/2723)

```sh
mkdir -p data/raw
curl --fail --location 'https://apisidra.ibge.gov.br/values/t/1613/n6/in%20n3%2031/v/216,214,215/p/2019,2020,2021/c82/2723' \
  --output data/raw/pam_history_latest.json
python3 data/ibge/prepare_pam.py --years 2019 2020 2021 < data/raw/pam_history_latest.json > data/raw/pam_history_latest.csv
diff -u data/ibge/pam_coffee_mg_history.csv data/raw/pam_history_latest.csv
```
