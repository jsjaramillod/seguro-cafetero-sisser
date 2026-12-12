"""Reconcile scenario margins with the policy records and commercial pricing calculator."""

from decimal import Decimal as D
from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[1]
DB = (ROOT / "data/derived/coffee.sqlite").as_uri() + "?mode=ro"
QUERY = (ROOT / "sql/21_brasilseg_mg_margin_at_recorded_premium.sql").read_text(encoding="utf-8")
COMMERCIAL = (ROOT / "sql/20_brasilseg_mg_commercial_premium.sql").read_text(encoding="utf-8")


class PremiumAdequacy(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(DB, uri=True)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def rows(self, g=15, c=10, m=5):
        return list(self.db.execute(QUERY, dict(expenses_pct=g, commissions_pct=c, margin_pct=m)))

    def test_reconciliation_with_written_premiums_and_pricing_calculator(self):
        n, p = self.db.execute(
            """SELECT count(*), sum(premium_cents_per_policy) FROM coffee_policies
            WHERE year = 2024 AND state_code = 'MG' AND insurer = 'BRASILSEG COMPANHIA DE SEGUROS'"""
        ).fetchone()
        self.assertEqual((n, p), (2688, 6974063824))
        commercial = self.db.execute(
            COMMERCIAL,
            dict.fromkeys(
                (
                    "frequency_pct",
                    "mean_payment_brl",
                    "expenses_pct",
                    "commissions_pct",
                    "margin_pct",
                )
            ),
        ).fetchall()[-1]
        r = self.rows()[1]
        self.assertEqual(
            r["required_commercial_premium_brl_per_policy"],
            commercial["commercial_premium_brl_per_policy"],
        )
        self.assertEqual(r["recorded_net_premium_brl_per_policy"], round(p / (n * 100), 2))

    def test_four_portfolio_scenarios(self):
        rows = self.rows()
        self.assertEqual([r["meets_target"] for r in rows], [1, 1, 0, 0])
        self.assertEqual(
            [round(r["scenario_margin_pct"], 2) for r in rows], [51.11, 44.47, -5.69, -72.97]
        )
        self.assertEqual(
            [r["required_commercial_premium_brl_per_policy"] for r in rows],
            [8853.99, 11316.45, 29907.41, 54846.08],
        )

    def test_integer_payment_threshold_against_historical_records(self):
        for i, last_year in ((1, 2023), (3, 2021)):
            cents, n = self.db.execute(
                """SELECT sum(indemnity_cents), count(*) FROM coffee_policies
                WHERE year BETWEEN 2021 AND ? AND state_code='MG' AND insurer='BRASILSEG COMPANHIA DE SEGUROS'
                AND indemnity_cents > 0""",
                (last_year,),
            ).fetchone()
            mean_payment = D(cents) / (100 * n)
            budget = D("69740638.24") * D(".70") - D("16659675.34")
            r = self.rows()[i]
            limit = r["max_paid_policies_with_dash"]
            self.assertLessEqual(limit * mean_payment, budget)
            self.assertGreater((limit + 1) * mean_payment, budget)
            self.assertEqual(r["budget_for_missing_payments_brl"], float(round(budget, 2)))

    def test_target_changes_and_edge_cases(self):
        for initial, new in zip(self.rows(), self.rows(m=10)):
            self.assertEqual(initial["scenario_margin_pct"], new["scenario_margin_pct"])
            self.assertLess(
                new["max_pure_premium_for_target_brl_per_policy"],
                initial["max_pure_premium_for_target_brl_per_policy"],
            )
        for r in self.rows(0, 0, 0):
            self.assertEqual(
                r["pure_premium_brl_per_policy"], r["required_commercial_premium_brl_per_policy"]
            )
        for r in self.rows(70, 20, 5):
            self.assertEqual(r["meets_target"], 0)
            self.assertLess(r["budget_for_missing_payments_brl"], 0)
            self.assertIsNone(r["max_paid_policies_with_dash"])
        for g, c, m in ((15, 10, 75), (-1, 10, 5), ("text", 10, 5)):
            for r in self.rows(g, c, m):
                self.assertNotEqual(r["status"], "OK")
                self.assertIsNone(r["scenario_margin_pct"])
                self.assertIsNone(r["meets_target"])


if __name__ == "__main__":
    unittest.main()
