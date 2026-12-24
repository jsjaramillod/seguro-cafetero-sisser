"""Reprice Brasilseg's original MG coffee portfolio under alternative indemnity rules."""

from contextlib import closing
from math import isclose
import sqlite3

from app.pricing_calculator import BASELINE, DATABASE, QUOTE_SQL
from ml.claims_reconciliation import reconcile_project
from ml.payment_frequency import ROOT, write_csv


def reprice(db):
    """Use the calculator defaults and the same policies as the archived forecasts."""
    db.execute("CREATE TEMP TABLE original_price AS " + QUOTE_SQL.read_text(encoding="utf-8"), BASELINE)
    quote = db.execute("SELECT * FROM original_price").fetchone()
    archived = db.execute("SELECT * FROM original_quotes WHERE scenario = 'calculator_reference'").fetchone()
    if (not quote or quote["status"] != "OK" or not archived or quote["mean_payment_brl"] <= 0
            or not isclose(quote["missing_payment_frequency_pct"] / 100, archived["payment_probability"])
            or not isclose(quote["mean_payment_brl"], archived["mean_positive_brl"], abs_tol=1e-7, rel_tol=0)):
        raise ValueError("Calculator defaults must agree with the archived reference assumptions")

    cohort = db.execute("""
        SELECT count(*) AS policies, count(*) FILTER (WHERE original_cents IS NULL) AS dashes,
               coalesce(sum(original_cents), 0) AS known_cents,
               count(*) FILTER (WHERE original_cents IS NULL AND new_cents IS NULL
                                 AND gamma_expected_brl IS NULL) AS missing_forecasts
        FROM reconciled WHERE original_status <> 'added'
    """).fetchone()
    if (cohort["policies"] != quote["policies"] or cohort["dashes"] != quote["missing_amounts"]
            or cohort["known_cents"] != round(100 * quote["known_payments_brl"]) or cohort["missing_forecasts"]):
        raise ValueError("Reconciled policies and forecasts must cover the original quote")

    db.executescript((ROOT / "sql/33_reconciled_pricing_2024.sql").read_text(encoding="utf-8"))
    limits = [dict(r) for r in db.execute("SELECT * FROM reconciled_margin_limits ORDER BY rule")]
    prices = [dict(r) for r in db.execute("SELECT * FROM reconciled_prices ORDER BY rule, unresolved_frequency_pct, scenario")]
    return limits, prices


def main():
    with closing(sqlite3.connect(DATABASE.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        reconcile_project(db)
        limits, prices = reprice(db)
    write_csv(ROOT / "results/reconciled_margin_limits_2024.csv", limits)
    write_csv(ROOT / "results/reconciled_pricing_2024.csv", prices)


if __name__ == "__main__":
    main()
