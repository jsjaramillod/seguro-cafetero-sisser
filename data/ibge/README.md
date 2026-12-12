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
