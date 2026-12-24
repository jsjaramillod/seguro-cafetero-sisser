"""Reconcile the December 2026 SISSER release to the original 2024 Brasilseg quote."""

import csv
from contextlib import closing
from decimal import Decimal
from math import isclose
import sqlite3

from ml.payment_frequency import ROOT, write_csv


INSURER = "BRASILSEG COMPANHIA DE SEGUROS"
SCENARIOS = {"calculator_reference", "prior_year_mean", "policy_gamma"}


def read_rows(path, delimiter=","):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream, delimiter=delimiter)


def cents(raw):
    if raw in ("", "-"):
        return None
    value = Decimal(raw) * 100
    if not value.is_finite() or value < 0 or value != value.to_integral_value():
        raise ValueError("Expected a nonnegative indemnity in whole centavos")
    return int(value)


def load_release(db, policies_csv, claims_csv):
    db.executescript("""
        CREATE TEMP TABLE new_policies (
            proposal_id TEXT PRIMARY KEY NOT NULL, policy_number TEXT UNIQUE NOT NULL
        );
        CREATE TEMP TABLE new_indemnities (
            proposal_id TEXT PRIMARY KEY NOT NULL, policy_number TEXT UNIQUE NOT NULL, amount_cents INTEGER
        );
    """)
    db.executemany("INSERT INTO new_policies VALUES (?, ?)", (
        (r["ID_PROPOSTA"].strip(), r["NR_APOLICE"].strip())
        for r in read_rows(policies_csv, ";")
        if r["ANO_APOLICE"].strip() == "2024" and r["NM_RAZAO_SOCIAL"].strip() == INSURER
        and r["SG_UF_PROPRIEDADE"].strip() == "MG" and r["NM_CULTURA_GLOBAL"].strip() == "Café"
    ))
    # Keep policy numbers as text, including leading zeros. No producer fields enter the join.
    if db.execute("""
        SELECT 1 FROM original_cohort o LEFT JOIN new_policies p USING (proposal_id, policy_number)
        WHERE p.proposal_id IS NULL LIMIT 1
    """).fetchone():
        raise ValueError("An original policy is missing or has a conflicting key in the new policy file")

    ids = {r["proposal_id"]: r["policy_number"] for r in db.execute("SELECT * FROM new_policies")}
    numbers = set(ids.values())
    if not ids or "" in ids or "" in numbers:
        raise ValueError("Expected a nonempty policy cohort with both identifiers")
    for row in read_rows(claims_csv):
        key, number = row["ID_PROPOSTA"].strip(), row["NR_APOLICE"].strip()
        same_book = row["ANO_APOLICE"].strip() == "2024" and row["NM_RAZAO_SOCIAL"].strip() == INSURER
        if key not in ids and not (same_book and number in numbers):
            continue
        if not same_book or ids.get(key) != number:
            raise ValueError("Indemnity keys disagree on proposal, policy, insurer or year")
        db.execute("INSERT INTO new_indemnities VALUES (?, ?, ?)",
                   (key, number, cents(row["VALOR_INDENIZAÇÃO"].strip())))


def load_forecasts(db, scenarios_csv, predictions_csv):
    db.executescript("""
        CREATE TEMP TABLE frozen_gamma (
            proposal_id TEXT PRIMARY KEY, conditional_brl REAL NOT NULL, expected_brl REAL NOT NULL
        );
        CREATE TEMP TABLE original_quotes (
            scenario TEXT PRIMARY KEY, payment_probability REAL NOT NULL, mean_positive_brl REAL NOT NULL
        );
    """)
    original = db.execute("""
        SELECT count(*) AS policies, sum(original_indemnity = '-') AS dashes,
               sum(indemnity_cents) AS reported_cents FROM original_cohort
    """).fetchone()
    quotes = list(read_rows(scenarios_csv))
    if {r["scenario"] for r in quotes} != SCENARIOS or not original["dashes"]:
        raise ValueError("Expected the three archived scenarios and a nonempty dash cohort")
    probability = int(quotes[0]["paid_2023"]) / int(quotes[0]["reported_2023"])
    for quote in quotes:
        if (int(quote["portfolio_policies"]) != original["policies"]
                or int(quote["dash_policies"]) != original["dashes"]
                or cents(quote["recorded_indemnities_brl"]) != original["reported_cents"]
                or not isclose(float(quote["payment_probability"]), probability, abs_tol=1e-8)
                or not isclose(float(quote["expected_paid_dashes"]), probability * original["dashes"], abs_tol=1e-8)):
            raise ValueError("Archived scenario does not match the original quote cohort")
        db.execute("INSERT INTO original_quotes VALUES (?, ?, ?)",
                   (quote["scenario"], probability, float(quote["mean_positive_payment_brl"])))
    for r in read_rows(predictions_csv):
        conditional, expected = float(r["conditional_positive_payment_brl"]), float(r["expected_indemnity_brl"])
        if (not isclose(float(r["payment_probability"]), probability, abs_tol=1e-8)
                or not isclose(conditional * probability, expected, abs_tol=1e-7, rel_tol=0)):
            raise ValueError("Inconsistent frozen payment probability or forecast")
        db.execute("INSERT INTO frozen_gamma VALUES (?, ?, ?)", (r["proposal_id"], conditional, expected))
    matched = db.execute("""
        SELECT count(*) FROM original_cohort JOIN frozen_gamma USING (proposal_id)
        WHERE original_indemnity = '-'
    """).fetchone()[0]
    if matched != original["dashes"] or matched != db.execute("SELECT count(*) FROM frozen_gamma").fetchone()[0]:
        raise ValueError("Frozen predictions must cover exactly the original dashes")
    return {r["scenario"]: float(r["expected_dash_indemnities_brl"]) for r in quotes}


def reconcile(db, policies_csv, claims_csv, scenarios_csv, predictions_csv):
    db.execute("""
        CREATE TEMP TABLE original_cohort AS
        SELECT proposal_id, policy_number, original_indemnity, indemnity_cents
        FROM coffee_policies WHERE year = 2024 AND state_code = 'MG' AND insurer = ?
    """, (INSURER,))
    if db.execute("""
        SELECT 1 FROM original_cohort
        WHERE (indemnity_cents IS NULL) != (original_indemnity IS '-') LIMIT 1
    """).fetchone():
        raise ValueError("Original missing outcomes must correspond to literal dashes")
    load_release(db, policies_csv, claims_csv)
    forecasts = load_forecasts(db, scenarios_csv, predictions_csv)
    db.executescript((ROOT / "sql/32_reconcile_indemnities_2024.sql").read_text(encoding="utf-8"))
    transitions = [dict(r) for r in db.execute("SELECT * FROM transitions ORDER BY original_status, new_status")]
    comparisons = [dict(r) for r in db.execute("SELECT * FROM dash_comparison ORDER BY scope, scenario")]
    for r in comparisons:
        if r["scope"] == "all_dashes" and abs(r["expected_indemnities_brl"] - forecasts[r["scenario"]]) > 0.005001:
            raise ValueError("Forecasts fail to reconcile with the archived quote")
    detail = [dict(r) for r in db.execute("""
        SELECT proposal_id, policy_number, original_status, new_status, original_cents / 100.0 AS original_amount_brl,
               new_cents / 100.0 AS new_amount_brl, change_cents / 100.0 AS comparable_change_brl,
               gamma_conditional_brl, gamma_expected_brl FROM reconciled ORDER BY proposal_id
    """)]
    return transitions, comparisons, detail


def reconcile_project(db):
    raw, local, results = ROOT / "data/raw", ROOT / "data/derived", ROOT / "results"
    return reconcile(
        db, raw / "sisser_policies_2021_2025.csv", raw / "sisser_indemnities_2006_2025.csv",
        results / "gamma_quote_2024.csv", local / "gamma_quote_2024_dash_predictions.csv",
    )


def main():
    local, results = ROOT / "data/derived", ROOT / "results"
    with closing(sqlite3.connect((local / "coffee.sqlite").as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        transitions, comparisons, detail = reconcile_project(db)
    write_csv(results / "indemnity_reconciliation_2024.csv", transitions)
    write_csv(results / "dash_forecast_comparison_2024.csv", comparisons)
    write_csv(local / "indemnity_reconciliation_2024_detail.csv", detail)


if __name__ == "__main__":
    main()
