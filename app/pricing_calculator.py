"""Interactive pricing calculator for Brasilseg's coffee portfolio. SQLite performs the calculations."""

from contextlib import closing
import math
from pathlib import Path
import re
import sqlite3
import sys


PROJECT = Path(__file__).resolve().parents[1]
DATABASE = PROJECT / "data" / "derived" / "coffee.sqlite"
QUOTE_SQL = PROJECT / "sql" / "24_pricing_calculator.sql"
FIELDS = (
    ("frequency_pct", "missing_payment_frequency_pct", "Payment frequency on missing amounts", "%"),
    ("mean_payment_brl", "mean_payment_brl", "Mean payment if a policy pays", "BRL"),
    ("expenses_pct", "expenses_pct", "Expenses", "%"),
    ("commissions_pct", "commissions_pct", "Commissions", "%"),
    ("margin_pct", "target_margin_pct", "Target margin", "%"),
)
BASELINE = dict.fromkeys(field[0] for field in FIELDS)


def currency(value):
    return f"BRL {value:,.2f}"


def parse_number(text):
    """Accept English decimal numbers and retain support for ungrouped decimal-comma input."""
    if re.fullmatch(r"[+-]?[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]+)?", text):
        text = text.replace(",", "")
    elif re.fullmatch(r"[+-]?(?:[0-9]+(?:[.,][0-9]+)?|[.,][0-9]+)", text):
        text = text.replace(",", ".")
    else:
        raise ValueError
    value = float(text)
    if not math.isfinite(value):
        raise ValueError
    return value


def display(row, inputs):
    title = "BASELINE" if all(value is None for value in inputs.values()) else "YOUR SCENARIO"
    print(f"\n{title}  ·  Brasilseg, coffee insurance, Minas Gerais, 2024")
    for index, (_, column, label, unit) in enumerate(FIELDS, 1):
        value = currency(row[column]) if unit == "BRL" else f"{row[column]:,.2f}%"
        print(f"  {index}  {label:<38} {value}")
    print("\nPremium per policy for its coverage term")
    for label, column in (
        ("Pure premium", "pure_premium_brl"),
        ("Required commercial premium", "commercial_premium_brl"),
        ("Average recorded net premium", "recorded_premium_brl"),
        ("Required minus recorded premium", "price_gap_brl"),
    ):
        print(f"     {label:<39} {currency(row[column])}")
    verdict = "meets" if row["meets_target"] else "falls short of"
    print(
        f"\nAt the recorded premium, the estimated margin is {row['margin_at_recorded_premium_pct']:,.2f}%."
    )
    print(f"This scenario {verdict} the {row['target_margin_pct']:,.2f}% target.")


def run_calculator(db, sql):
    def quote(inputs):
        row = db.execute(sql, inputs).fetchone()
        if row is None:
            raise RuntimeError("The database contains no baseline row for this portfolio.")
        return row

    inputs = BASELINE.copy()
    baseline = quote(inputs)
    if baseline["status"] != "OK":
        raise RuntimeError(baseline["status"])
    print("COFFEE INSURANCE PRICING CALCULATOR")
    print(
        "Retrospective analysis of the 2024 portfolio. All amounts are in nominal Brazilian reais (BRL)."
    )
    display(baseline, inputs)
    print("\nTo try the interview example, select 1 and enter 30 for a 30% payment frequency.")
    while True:
        choice = input("\nChoose 1–5 to edit, r to reset or q to quit > ").strip().lower()
        if choice == "q":
            return
        if choice == "r":
            inputs = BASELINE.copy()
            display(baseline, inputs)
            continue
        if choice not in ("1", "2", "3", "4", "5"):
            print("Enter a number from 1 to 5, r or q.")
            continue
        key, _, label, unit = FIELDS[int(choice) - 1]
        print(f"{label} ({unit}). Use 30 for 30% or 100000.50 for a payment amount.")
        text = input("New value, or press Enter to keep the current value > ").strip()
        if not text:
            continue
        try:
            candidate = dict(inputs, **{key: parse_number(text)})
        except ValueError:
            print(
                "Enter a number such as 3.5 or 100,000.50. The previous scenario is still active."
            )
            continue
        row = quote(candidate)
        if row["status"] != "OK":
            print(f"{row['status']} The previous scenario is still active.")
            continue
        inputs = candidate
        display(row, inputs)


def main():
    try:
        sql = QUOTE_SQL.read_text(encoding="utf-8")
        destination = DATABASE.as_uri() + "?mode=ro" if DATABASE.is_file() else ":memory:"
        with closing(sqlite3.connect(destination, uri=True)) as db:
            if destination == ":memory:":
                db.executescript((PROJECT / "data" / "demo.sql").read_text(encoding="utf-8"))
            db.row_factory = sqlite3.Row
            run_calculator(db, sql)
    except (EOFError, KeyboardInterrupt):
        print()
    except (OSError, sqlite3.Error, RuntimeError) as error:
        print(f"Could not open the pricing calculator. {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
