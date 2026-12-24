# Data source and reproducibility

This analysis uses the September 3, 2025 SISSER release from Brazil’s Ministry of Agriculture. Policies are grouped by the year in which they were written. The import converts monetary amounts to integer Brazilian centavos. It retains the original indemnity field to distinguish explicit zeroes from dashes. [Official release and download](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4) · [Official data dictionary (Portuguese)](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf)

The demo contains four annual aggregates for Brasilseg’s coffee portfolio in Minas Gerais, covering 2021 through 2024. The reference payment frequency is the share of policies with a positive payment among the 2023 policies with a reported amount. Reference severity is the total paid from 2021 through 2023 divided by the number of policies with a positive payment in those years. [Demo data](demo.sql)

Throughout the case, **recorded net premium** is the premium in SISSER’s `VL_PREMIO_LIQUIDO` field. **Pure premium** is the model’s expected indemnity cost per policy.

## Rebuild the full database

From the repository root, create the local directories with `mkdir -p data/raw data/derived results`. Download the historical release from the official source and extract its CSV. The original file uses ISO-8859-1 encoding and a semicolon delimiter. Its SHA-256 checksum before compression is `9948d9b9be80036142ca022c47409df89ad545557e7ff3615f91f720f5fb9095`.

In the commands below, replace `/path/to/extract.csv` with the file you extracted.

```sh
gzip -c "/path/to/extract.csv" > data/raw/sisser_2016_2024.csv.gz
sqlite3 data/derived/coffee.sqlite < sql/rebuild.sql
python3 -B -m unittest discover -s tests
```

The rebuild requires SQLite 3.37 or later, gzip and iconv. To check the source file on macOS or Linux, run `shasum -a 256 "/path/to/extract.csv"`. The original records include policyholder and policy identifiers and location fields. The raw extract and the policy-level database are stored locally.

The rebuild also imports the included IBGE municipal coffee observations and joins them to the proposal dates in the full SISSER extract. [IBGE input and provenance](ibge/README.md) · [Results for Campos Gerais and Minas Gerais](../docs/economic_coverage_2024.md)

The optional ML comparison uses the same local policy records and the historical IBGE releases. The full SQL rebuild prepares the features. The Python command in the model report produces the three aggregate evaluation tables. [Payment-frequency model and reproduction instructions](../docs/payment_frequency_ml.md)

The December 2026 reconciliation reads two additional SISSER files in a separate step. It compares them with the original policy records and saved 2024 forecasts. [Reconciliation inputs, checksums and commands](../docs/indemnity_reconciliation_2024.md#reproduce-the-reconciliation)

## Verify the four aggregates

After rebuilding, run this query against `data/derived/coffee.sqlite` and compare the rows with the values in `data/demo.sql`. Names in the official SISSER extract retain their Portuguese spelling.

```sql
SELECT year, count(*) AS policies, count(indemnity_cents) AS reported,
       count(*) FILTER (WHERE indemnity_cents > 0) AS positive_payments,
       count(*) FILTER (WHERE original_indemnity = '-') AS missing_amounts,
       sum(premium_cents_per_policy) AS premium_cents, sum(indemnity_cents) AS payment_cents
FROM coffee_policies
WHERE state_code = 'MG' AND insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
  AND year BETWEEN 2021 AND 2024
GROUP BY year
ORDER BY year;
```
