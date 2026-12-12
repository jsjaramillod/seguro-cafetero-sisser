"""Reconcile the pricing calculator with the historical analysis and exercise the terminal interface."""

from pathlib import Path
import sqlite3
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
INPUTS = dict.fromkeys(
    ("frequency_pct", "mean_payment_brl", "expenses_pct", "commissions_pct", "margin_pct")
)


def sql(name):
    return (ROOT / "sql" / name).read_text(encoding="utf-8")


class UnifiedPricingCalculator(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(
            (ROOT / "data/derived/coffee.sqlite").as_uri() + "?mode=ro", uri=True
        )
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def quote(self, **changes):
        rows = self.db.execute(sql("24_pricing_calculator.sql"), dict(INPUTS, **changes)).fetchall()
        self.assertEqual(len(rows), 1)
        return rows[0]

    def test_reconciliation_of_the_four_case_scenarios(self):
        previous_quotes = self.db.execute(
            sql("21_brasilseg_mg_margin_at_recorded_premium.sql"), INPUTS
        ).fetchall()
        (pooled_frequency,) = self.db.execute(
            """SELECT missing_payment_frequency_pct FROM brasilseg_mg_premium_by_rule_2024
                                   WHERE rule='pooled_history'"""
        ).fetchone()
        f21, s21 = self.db.execute(
            """SELECT historical_frequency_pct,historical_mean_positive_payment_brl
                                     FROM brasilseg_mg_historical_benchmarks_2024 WHERE reference_year=2021"""
        ).fetchone()
        for previous_row, (f, sev) in zip(
            previous_quotes, ((0, None), (None, None), (pooled_frequency, None), (f21, s21))
        ):
            with self.subTest(scenario=previous_row["scenario"]):
                r = self.quote(frequency_pct=f, mean_payment_brl=sev)
                for field, previous in (
                    ("pure_premium_brl", "pure_premium_brl_per_policy"),
                    ("commercial_premium_brl", "required_commercial_premium_brl_per_policy"),
                    ("recorded_premium_brl", "recorded_net_premium_brl_per_policy"),
                    ("price_gap_brl", "required_minus_recorded_brl_per_policy"),
                    ("margin_at_recorded_premium_pct", "scenario_margin_pct"),
                    ("meets_target", "meets_target"),
                ):
                    self.assertEqual(r[field], previous_row[previous])

    def test_all_five_pricing_inputs(self):
        for f, s, g, c, m in (
            (10, 100000, 15, 10, 5),
            (10, 100000, 7, 3, 2),
            (30, None, 15, 10, 5),
            (100, 0, 0, 0, 0),
        ):
            p = dict(
                frequency_pct=f, mean_payment_brl=s, expenses_pct=g, commissions_pct=c, margin_pct=m
            )
            r = self.quote(**p)
            pure = self.db.execute(sql("19_brasilseg_mg_pure_premium_calculator.sql"), p).fetchone()
            com = self.db.execute(sql("20_brasilseg_mg_commercial_premium.sql"), p).fetchall()[-1]
            self.assertEqual(r["pure_premium_brl"], pure["pure_premium_brl_per_policy"])
            self.assertEqual(r["expected_indemnities_brl"], pure["expected_indemnities_brl"])
            self.assertEqual(r["commercial_premium_brl"], com["commercial_premium_brl_per_policy"])
        self.assertEqual(
            self.quote()["margin_at_recorded_premium_pct"],
            self.quote(margin_pct=0)["margin_at_recorded_premium_pct"],
        )
        self.assertEqual(self.quote(frequency_pct=30)["meets_target"], 0)
        self.assertEqual(self.quote()["meets_target"], 1)

    def test_inputs_outside_supported_range(self):
        for args in (
            dict(frequency_pct=-1),
            dict(frequency_pct=101),
            dict(mean_payment_brl=-1),
            dict(expenses_pct="text"),
            dict(commissions_pct=-1),
            dict(margin_pct=75),
            dict(margin_pct=float("inf")),
            dict(frequency_pct=100, mean_payment_brl=1e308),
        ):
            r = self.quote(**args)
            self.assertNotEqual(r["status"], "OK")
            self.assertIsNone(r["commercial_premium_brl"])
            self.assertIsNone(r["meets_target"])

    def test_launcher_scenario_input_validation_and_reset(self):
        interaction = "1\n30\n3\n95\n2\ntext\n2\n100000,50\nr\nq\n"
        log = subprocess.run(
            [str(ROOT / "Open Pricing Calculator.command")],
            input=interaction,
            text=True,
            capture_output=True,
            cwd=ROOT.parent,
            check=True,
            timeout=15,
        ).stdout
        self.assertIn("BRL 30,456.45", log)
        self.assertIn("BRL 100,000.50", log)
        self.assertIn("The previous scenario is still active.", log)
        self.assertEqual(log.count("BRL 11,316.45"), 2)


if __name__ == "__main__":
    unittest.main()
