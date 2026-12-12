"""Reconcile municipal contributions with the policy records and statewide pricing scenarios."""

import sqlite3
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "sql/22_brasilseg_mg_municipal_margins.sql").read_text(encoding="utf-8")
STATEWIDE = (ROOT / "sql/21_brasilseg_mg_margin_at_recorded_premium.sql").read_text(
    encoding="utf-8"
)


class MunicipalMargin(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(
            (ROOT / "data/derived/coffee.sqlite").as_uri() + "?mode=ro", uri=True
        )
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def query(self, code=None, g=15, c=10, m=5):
        return self.db.execute(
            SQL, dict(municipality_code=code, expenses_pct=g, commissions_pct=c, margin_pct=m)
        ).fetchall()

    def test_additivity_and_source_totals(self):
        total, *details = self.query()
        self.assertEqual(total["level"], "state")
        self.assertEqual(len({r["municipality_code"] for r in details}), 232)
        self.assertEqual(len(details), 232)
        for field in ("policies", "reported", "positive_payments", "missing_amounts"):
            self.assertEqual(total[field], sum(r[field] for r in details))
        self.assertEqual(
            [total[k] for k in ("policies", "reported", "positive_payments", "missing_amounts")],
            [2688, 1823, 199, 865],
        )
        self.assertTrue(all(r["reported"] + r["missing_amounts"] == r["policies"] for r in details))
        self.assertEqual(
            (total["recorded_net_premium_brl"], total["known_payments_brl"]),
            (69740638.24, 16659675.34),
        )
        for field in (
            "reference_headroom_brl",
            "pooled_headroom_brl",
            "reference_imputed_brl",
            "pooled_imputed_brl",
        ):
            self.assertAlmostEqual(
                sum(r[field] for r in details), total[field], delta=len(details) * 0.005 + 0.005
            )

    def test_reconciliation_with_statewide_query(self):
        for g, c, m in ((15, 10, 5), (0, 0, 0), (12, 5, 10)):
            total = self.query(g=g, c=c, m=m)[0]
            previous = {
                r["scenario"]: r
                for r in self.db.execute(
                    STATEWIDE, dict(expenses_pct=g, commissions_pct=c, margin_pct=m)
                )
            }
            for margin_col, meets_col, rule in (
                ("reference_margin_pct", "meets_target_reference", "reference_2023"),
                ("pooled_margin_pct", "meets_target_pooled", "pooled_history"),
            ):
                self.assertEqual(total[margin_col], previous[rule]["scenario_margin_pct"])
                self.assertEqual(total[meets_col], previous[rule]["meets_target"])
            self.assertEqual(
                total["headroom_before_imputation_brl"],
                previous["reference_2023"]["budget_for_missing_payments_brl"],
            )

    def test_sample_size_and_margin_diagnostics(self):
        total, *d = self.query()
        self.assertEqual(
            [sum(not r[k] for r in d) for k in ("meets_target_reference", "meets_target_pooled")],
            [34, 120],
        )
        self.assertEqual(sum(r["headroom_before_imputation_brl"] < 0 for r in d), 27)
        self.assertEqual(sum(r["policies"] < 10 for r in d), 153)
        self.assertEqual(sum(r["reported"] == 0 for r in d), 15)
        self.assertEqual(sum(r["missing_amounts"] == 0 for r in d), 58)
        self.assertTrue(
            all(r["reduction_in_headroom_brl"] == 0 for r in d if r["missing_amounts"] == 0)
        )
        self.assertEqual(
            [total["reference_headroom_brl"], total["pooled_headroom_brl"]],
            [27525413.39, -7455326.89],
        )
        municipality = self.query(code="3111606")
        self.assertEqual(len(municipality), 2)
        self.assertEqual(dict(municipality[0]), dict(total))
        self.assertEqual(municipality[1]["name"], "Campos Gerais")
        self.assertEqual(
            [municipality[1][k] for k in ("reference_headroom_brl", "pooled_headroom_brl")],
            [137380.03, -873624.02],
        )
        for r in self.query(code="3111606", m=75):
            self.assertNotEqual(r["validation"], "OK")
            self.assertIsNone(r["meets_target_reference"])
            self.assertIsNone(r["pooled_headroom_brl"])


if __name__ == "__main__":
    unittest.main()
