"""Reproduce the underwriting decision using the four annual cohorts in this repository."""

from contextlib import closing
from pathlib import Path
import sqlite3
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
DEMO = (ROOT / "data/demo.sql").read_text(encoding="utf-8")
QUOTE = (ROOT / "sql/24_pricing_calculator.sql").read_text(encoding="utf-8")


class PublicDemo(unittest.TestCase):
    def test_two_decisions_using_the_published_data(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.row_factory = sqlite3.Row
            db.executescript(DEMO)
            for frequency, expected in (
                (None, (7921.52, 11316.45, 44.4683, 1)),
                (30, (21319.52, 30456.45, -7.1714, 0)),
            ):
                inputs = dict(
                    frequency_pct=frequency,
                    mean_payment_brl=None,
                    expenses_pct=None,
                    commissions_pct=None,
                    margin_pct=None,
                )
                row = db.execute(QUOTE, inputs).fetchone()
                self.assertEqual(row["status"], "OK")
                self.assertEqual(
                    (row["policies"], row["missing_amounts"], row["recorded_premium_brl"]),
                    (2688, 865, 25945.18),
                )
                fields = (
                    "pure_premium_brl",
                    "commercial_premium_brl",
                    "margin_at_recorded_premium_pct",
                    "meets_target",
                )
                self.assertEqual(tuple(row[field] for field in fields), expected)

    def test_command_line_demo(self):
        output = subprocess.run(
            [sys.executable, "-B", str(ROOT / "app/pricing_calculator.py")],
            input="1\n30\nq\n",
            text=True,
            capture_output=True,
            check=True,
            timeout=15,
        ).stdout
        self.assertIn("BRL 11,316.45", output)
        self.assertIn("BRL 30,456.45", output)
        self.assertIn("BRL 4,511.27", output)


if __name__ == "__main__":
    unittest.main()
