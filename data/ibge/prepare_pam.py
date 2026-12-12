"""Convert the official SIDRA table 1613 JSON response to the pinned municipal CSV."""

import argparse
import csv
import json
import sys


# Response columns encode municipality, variable, year and crop, in that order.
VARIABLES = {
    "216": ("harvested_area_ha", "1006"),
    "214": ("production_tonnes", "1017"),
    "215": ("production_value_thousand_brl", "40"),
}


def numeric_value(raw):
    if raw == "-":  # IBGE's absolute zero
        return 0
    if raw in {"...", "..", "X"}:  # Unavailable, inapplicable or suppressed
        return None
    if raw.isascii() and raw.isdigit():
        return int(raw)
    raise ValueError(f"Unexpected nonnegative integer or SIDRA marker: {raw!r}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--years", nargs="+", default=["2022", "2023"],
                        metavar="YEAR", help="reference years expected in the JSON response")
    expected_years = set(parser.parse_args().years)
    header, *records = json.load(sys.stdin)
    if header.get("D1C") != "Município (Código)" or header.get("D3C") != "Ano (Código)":
        raise ValueError("Unexpected SIDRA dimensions")
    observations = {}
    for row in records:
        code, year, variable = row["D1C"], row["D3C"], row["D2C"]
        if (row["NC"] != "6" or row["D4C"] != "2723" or year not in expected_years
                or not (len(code) == 7 and code.startswith("31") and code.isdigit())):
            raise ValueError("Unexpected geography, crop or reference year")
        field, unit = VARIABLES[variable]
        if row["MC"] != unit:
            raise ValueError(f"Unexpected unit for {field}")
        values = observations.setdefault((code, year), {})
        if field in values:
            raise ValueError(f"Duplicate observation for {code}, {year}, {field}")
        values[field] = numeric_value(row["V"])

    fields = [field for field, _ in VARIABLES.values()]
    if not observations or {year for _, year in observations} != expected_years:
        raise ValueError("Incomplete SIDRA response")
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["municipality_code", "reference_year", *fields])
    for (code, year), values in sorted(observations.items()):
        if set(values) != set(fields):
            raise ValueError(f"Incomplete variable set for {code}, {year}")
        writer.writerow([code, year, *(values[key] for key in fields)])


if __name__ == "__main__":
    main()
