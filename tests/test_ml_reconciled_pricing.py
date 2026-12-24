"""Test release precedence, unresolved costs and the margin boundary on a fictional book."""

import sqlite3
import unittest


class ReconciledPricing(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            from ml.reconciled_pricing_2024 import reprice
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "sklearn"}:
                raise unittest.SkipTest("Install the ML dependencies to run reconciliation tests") from exc
            raise
        cls.reprice = staticmethod(reprice)

    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.row_factory = sqlite3.Row
        self.db.executescript("""
            CREATE TABLE reconciled (original_status, original_cents, new_cents, gamma_expected_brl);
            INSERT INTO reconciled VALUES
                ('positive', 2500, NULL, NULL), ('zero', 0, 3500, NULL),
                ('positive', 3000, 0, NULL), ('positive', 4000, 3000, NULL),
                ('dash', NULL, 1000, 6), ('dash', NULL, 0, 7),
                ('dash', NULL, NULL, 8), ('dash', NULL, NULL, 10),
                ('added', NULL, 123000, NULL);
            CREATE TABLE original_quotes (scenario, payment_probability, mean_positive_brl);
            INSERT INTO original_quotes VALUES ('calculator_reference', 0.25, 40.0);
            CREATE TABLE brasilseg_mg_premium_by_rule_2024 (
                rule, policies, missing_amounts, known_payments_brl, net_premiums_brl,
                missing_payment_frequency_pct, common_mean_payment_brl, expected_indemnities_brl
            );
            INSERT INTO brasilseg_mg_premium_by_rule_2024 VALUES ('last_year', 8, 4, 95.0, 200.0, 25.0, 40.0, 135.0);
        """)

    def results(self):
        limits, prices = self.reprice(self.db)
        self.assertEqual((len(limits), len(prices)), (3, 15))
        return {r["rule"]: r for r in limits}, {(r["rule"], r["scenario"]): r for r in prices}

    def test_one_amount_per_original_policy_including_explicit_zeros(self):
        limits, _ = self.results()
        for rule, amount, positives in (("original_first", 105, 4), ("latest_first", 100, 4),
                                        ("higher_amount", 140, 5)):
            row = limits[rule]
            self.assertEqual((row["policies"], row["unresolved"], row["selected_brl"]), (8, 2, amount))
            self.assertEqual((row["positive_policies"], row["zero_policies"]), (positives, 6 - positives))

    def test_only_unknown_policies_receive_forecasts(self):
        _, prices = self.results()
        latest = {s: r for (rule, s), r in prices.items() if rule == "latest_first"}
        self.assertEqual({s: r["expected_additional_brl"] for s, r in latest.items()},
                         {"no_further_payments": 0, "pooled_mean": 20, "policy_gamma": 18,
                          "stress_15pct": 12, "stress_30pct": 24})
        row = latest["pooled_mean"]
        self.assertEqual((row["pure_brl_per_policy"], row["required_commercial_brl_per_policy"]), (15, 21.43))
        self.assertEqual((row["estimated_margin_pct"], row["headroom_brl"], row["meets_target"]), (15, 20, 1))

    def test_budget_equality_passes_and_the_next_payment_fails(self):
        limits, prices = self.results()
        latest = limits["latest_first"]
        self.assertEqual((latest["max_paid_at_target"], latest["first_below_target"]), (1, 2))
        self.assertEqual(latest["max_expected_frequency_pct"], 50)
        self.assertEqual((latest["margin_at_max_pct"], latest["first_below_margin_pct"]), (5, -15))
        self.assertEqual(limits["higher_amount"]["max_paid_at_target"], 0)
        self.assertEqual(prices["higher_amount", "no_further_payments"]["meets_target"], 1)
        self.assertEqual(prices["higher_amount", "pooled_mean"]["meets_target"], 0)

    def test_display_rounding_cannot_turn_a_shortfall_into_a_pass(self):
        self.db.execute("UPDATE brasilseg_mg_premium_by_rule_2024 SET net_premiums_brl = 199999.99")
        self.db.execute("UPDATE reconciled SET new_cents = 13987000 WHERE new_cents = 1000")
        limits, prices = self.results()
        row = prices["higher_amount", "no_further_payments"]
        self.assertEqual((round(row["estimated_margin_pct"], 4), row["meets_target"]), (5.0, 0))
        self.assertIsNone(limits["higher_amount"]["max_paid_at_target"])
        self.assertEqual(limits["higher_amount"]["first_below_target"], 0)

    def test_threshold_is_capped_at_the_number_of_unresolved_policies(self):
        self.db.execute("UPDATE brasilseg_mg_premium_by_rule_2024 SET net_premiums_brl = 1000")
        limits, _ = self.results()
        for row in limits.values():
            self.assertEqual((row["max_paid_at_target"], row["max_expected_frequency_pct"]), (2, 100))
            self.assertIsNone(row["first_below_target"])

    def test_missing_forecast_is_never_treated_as_zero(self):
        self.db.execute("UPDATE reconciled SET gamma_expected_brl = NULL WHERE gamma_expected_brl = 8")
        with self.assertRaisesRegex(ValueError, "cover the original quote"):
            self.reprice(self.db)

    def test_calculator_assumptions_must_match_the_archive(self):
        self.db.execute("UPDATE original_quotes SET payment_probability = 0.3")
        with self.assertRaisesRegex(ValueError, "archived reference assumptions"):
            self.reprice(self.db)
