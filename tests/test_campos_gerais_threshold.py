"""Verify the largest payment count that preserves a 5% margin and the first count that misses it."""

from decimal import Decimal as D
from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "sql/23_campos_gerais_missing_payment_threshold_2024.sql").read_text(encoding="utf-8")
MUNICIPALITIES = (ROOT / "sql/22_brasilseg_mg_municipal_margins.sql").read_text(encoding="utf-8")


class CamposGeraisPaymentThreshold(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(
            (ROOT / "data/derived/coffee.sqlite").as_uri() + "?mode=ro", uri=True
        )
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def query(self, payment=None, limits=0):
        return self.db.execute(SQL, dict(mean_payment_brl=payment, show_limits=limits)).fetchall()

    def test_portfolio_and_historical_scenarios(self):
        rows = self.query()
        self.assertEqual(len(rows), 9)
        previous = self.db.execute(
            MUNICIPALITIES,
            dict(expenses_pct=15, commissions_pct=10, margin_pct=5, municipality_code="3111606"),
        ).fetchall()[-1]
        for r in rows:
            self.assertEqual(
                (r["policies"], r["reported"], r["positive_payments"], r["missing_amounts"]),
                (50, 25, 5, 25),
            )
            self.assertEqual(
                round(r["missing_claims_budget_brl"], 2), previous["headroom_before_imputation_brl"]
            )
            self.assertEqual(r["net_premium_brl"], previous["recorded_net_premium_brl"])
            self.assertEqual(r["known_payments_brl"], previous["known_payments_brl"])
            years = (2021, 2023) if r["period"] == "2021-2023" else (int(r["period"]),) * 2
            total, n = self.db.execute(
                """SELECT sum(indemnity_cents), count(*) FROM coffee_policies
                WHERE insurer='BRASILSEG COMPANHIA DE SEGUROS' AND state_code='MG'
                AND (?='minas_gerais' OR municipality_code='3111606') AND year BETWEEN ? AND ?
                AND indemnity_cents>0""",
                (r["area"], *years),
            ).fetchone()
            mean_payment = D(total) / (100 * n)
            maximum = r["max_paid_missing_policies"]
            self.assertEqual(r["source_positive_payments"], n)
            self.assertLessEqual(maximum * mean_payment, D("271292.116"))
            self.assertGreater((1 + maximum) * mean_payment, D("271292.116"))
            self.assertGreaterEqual(r["margin_at_max_count_pct"], 5)
            self.assertLess(r["margin_with_one_more_pct"], 5)
        x = {(r["area"], r["period"]): r["max_paid_missing_policies"] for r in rows}
        self.assertEqual(
            [
                x["campos_gerais", "2021-2023"],
                x["campos_gerais", "2024"],
                x["minas_gerais", "2021-2023"],
            ],
            [3, 4, 1],
        )

    def test_payment_limit_for_each_claim_count(self):
        rows = self.query(limits=1)
        self.assertEqual([r["count_evaluated"] for r in rows], list(range(1, 26)))
        for r in rows:
            k = r["count_evaluated"]
            amount = D(str(r["mean_payment_brl"]))
            self.assertLessEqual(k * amount, D("271292.116"))
            self.assertGreater(k * (amount + D(".01")), D("271292.116"))
            self.assertEqual(r["max_paid_missing_policies"], k)
        self.assertIsNone(rows[-1]["first_count_below_target"])
        self.assertIsNone(rows[-1]["margin_with_one_more_pct"])

    def test_custom_payments_and_rounding_boundaries(self):
        for amount, k in (
            (0.01, 25),
            (10851.68, 25),
            (10851.69, 24),
            (54258.42, 5),
            (54258.43, 4),
            (100000, 2),
            (271292.11, 1),
            (271292.116, 1),
            (271292.12, 0),
        ):
            r = self.query(amount)[0]
            self.assertEqual(r["max_paid_missing_policies"], k)
            self.assertEqual(r["first_count_below_target"], k + 1 if k < 25 else None)
        for amount in (-1, 0, "text", float("inf")):
            r = self.query(amount)[0]
            self.assertNotEqual(r["status"], "OK")
            self.assertIsNone(r["max_paid_missing_policies"])


if __name__ == "__main__":
    unittest.main()
