"""Evaluate 2024 reinsurance bids with SQLite and published aggregates only."""

from contextlib import closing
import csv
from decimal import Decimal
from itertools import groupby
from operator import itemgetter
from pathlib import Path
import sqlite3


ROOT = Path(__file__).resolve().parents[1]
RESULTS = ROOT / "results"
QUERY = ROOT / "sql/35_reinsurance_value_2024.sql"
BOOK = ("scenario", "rule", "confidence_pct")


def read_csv(name):
    with (RESULTS / name).open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def cents(value):
    amount = Decimal(value) * 100
    if not amount.is_finite() or amount != int(amount):
        raise ValueError("Expected an amount in whole centavos")
    return int(amount)


def options():
    books = {itemgetter(*BOOK)(r): r for r in read_csv("tail_capital_2024.csv")}
    for r in read_csv("reinsurance_2024.csv"):
        key = itemgetter(*BOOK)(r)
        gross = books[key]
        limit, attachment = int(r["limit_brl"]), int(r["attachment_brl"])
        label = f"{limit // 1_000_000} above {attachment // 1_000_000}" if limit else "none"
        base = cents(gross["break_even_budget_brl"]) - cents(gross["expected_indemnities_brl"])
        capital = cents(r["net_capital_brl"])
        quote, recovery = cents(r["ceded_premium_brl"]), cents(r["expected_recovery_brl"])
        # Whole-cent TVaR must not exceed the fractional-cent allowance.
        budget = int(Decimal(gross["target_budget_brl"]) * 100)
        if (min(capital, quote, recovery) < 0 or recovery > limit * 100
                or (not limit and (quote or recovery or capital != cents(gross["tvar_above_expected_brl"])))
                or abs(cents(gross["expected_indemnities_brl"]) + quote - recovery
                       - cents(r["expected_all_in_cost_brl"])) > 1):
            raise ValueError(f"Inconsistent reinsurance aggregates for {key}, {label}")
        yield (*key, label, quote, recovery, capital, base, cents(r["retained_tvar_brl"]), budget)


def evaluate(rows):
    with closing(sqlite3.connect(":memory:")) as db:
        db.row_factory = sqlite3.Row
        db.execute("""
            CREATE TABLE options (
                scenario TEXT, rule TEXT, confidence_pct INTEGER, cover TEXT,
                quote INTEGER, recovery INTEGER, capital INTEGER, profit_before_cover INTEGER,
                retained_tvar INTEGER, target_budget INTEGER,
                PRIMARY KEY (scenario, rule, confidence_pct, cover)
            )
        """)
        db.executemany("INSERT INTO options VALUES (?,?,?,?,?,?,?,?,?,?)", rows)
        if db.execute("""
            SELECT 1 FROM options GROUP BY scenario, rule, confidence_pct
            HAVING sum(cover='none') <> 1 OR count(*) < 2 LIMIT 1
        """).fetchone():
            raise ValueError("Each comparison needs no cover and at least one alternative")
        return [dict(r) for r in db.execute(QUERY.read_text(encoding="utf-8"))]


def decisions(rows):
    fields = BOOK + ("cost_of_capital_pct",)
    for key, group in groupby(rows, key=itemgetter(*fields)):
        ranked = list(group)
        best = ranked[0]
        leaders = [r for r in ranked if r["raroc_rank"] == 1]
        # Keep ties visible. A negative maximum identifies the least negative option.
        yield dict(
            **dict(zip(fields, key)),
            best_economic_value=" | ".join(r["cover"] for r in ranked if r["value_rank"] == 1),
            economic_profit_brl=best["economic_profit_brl"],
            gain_vs_no_cover_brl=best["gain_vs_no_cover_brl"],
            nonnegative_value=best["nonnegative_value"],
            highest_raroc=" | ".join(r["cover"] for r in leaders) or None,
            highest_raroc_pct=leaders[0]["raroc_pct"] if leaders else None,
            best_with_margin_and_hurdle=" | ".join(
                r["cover"] for r in ranked if r["best_with_margin_and_hurdle"]) or "infeasible",
        )


def write_csv(name, rows):
    with (RESULTS / name).open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def main():
    rows = evaluate(options())
    summary = list(decisions(rows))
    if len(rows) != 1008 or len(summary) != 144:
        raise ValueError("Expected 24 portfolio cases with seven choices and six capital costs")
    write_csv("reinsurance_value_2024.csv", rows)
    write_csv("reinsurance_decisions_2024.csv", summary)


if __name__ == "__main__":
    main()
