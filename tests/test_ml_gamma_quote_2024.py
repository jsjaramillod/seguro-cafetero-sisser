"""Check the 2024 dash quote against a portfolio with hand-calculated expected losses."""

import sqlite3
import unittest


class GammaDashQuote(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            from ml.gamma_quote_2024 import calculate
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "sklearn"}:
                raise unittest.SkipTest("Install the ML requirements for the Gamma quote test") from exc
            raise
        cls.calculate = staticmethod(calculate)

    def setUp(self):
        db = self.db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.row_factory = sqlite3.Row
        db.executescript("""
            CREATE TABLE coffee_policies (
                proposal_id TEXT PRIMARY KEY, year INTEGER, state_code TEXT, insurer TEXT,
                proposal_date TEXT, original_indemnity TEXT, indemnity_cents INTEGER,
                sum_insured_cents INTEGER
            );
            CREATE TABLE ml_payment_features (
                proposal_id TEXT PRIMARY KEY, policy_year INTEGER, insured_area_ha REAL,
                sum_insured_per_ha_brl REAL
            );
            CREATE TABLE brasilseg_mg_premium_by_rule_2024 (
                rule TEXT, policies INTEGER, missing_amounts INTEGER, known_payments_brl REAL,
                net_premiums_brl REAL, missing_payment_frequency_pct REAL, common_mean_payment_brl REAL
            );
            INSERT INTO brasilseg_mg_premium_by_rule_2024
            VALUES ('last_year', 4, 2, 40, 200, 100.0 * 2 / 3, 30);
        """)
        # In 2023 two of three reported policies received BRL 12 each. The dash stays unknown.
        # In 2024 one policy received BRL 40, one has a recorded zero and two have dashes.
        for year, amounts in [(2023, [1200, 1200, 0, None]), (2024, [4000, 0, None, None])]:
            for i, cents in enumerate(amounts):
                key = f"{year}-{i}"
                raw = "-" if cents is None else f"{cents / 100:.2f}"
                db.execute(
                    "INSERT INTO coffee_policies VALUES (?, ?, 'MG', 'BRASILSEG COMPANHIA DE SEGUROS', ?, ?, ?, ?)",
                    (key, year, f"{year}-04-20", raw, cents, (i + 1) * 100000),
                )
                db.execute("INSERT INTO ml_payment_features VALUES (?, ?, ?, ?)", (key, year, i + 1, 1000))

    def test_conditional_severity_is_applied_only_to_dashes(self):
        scenarios, _, policy_rows = self.calculate(self.db)
        self.assertEqual(len(policy_rows), 2)
        by_id = {row["scenario"]: row for row in scenarios}
        self.assertEqual(set(by_id), {"calculator_reference", "prior_year_mean", "policy_gamma"})
        for scenario, expected_mean, expected_unknown, expected_pure in (
            ("calculator_reference", 30, 40, 20), ("prior_year_mean", 12, 16, 14), ("policy_gamma", 12, 16, 14)
        ):
            with self.subTest(scenario=scenario):
                row = by_id[scenario]
                self.assertAlmostEqual(row["expected_paid_dashes"], 4 / 3)
                self.assertAlmostEqual(row["mean_positive_payment_brl"], expected_mean)
                self.assertAlmostEqual(row["expected_dash_indemnities_brl"], expected_unknown)
                self.assertEqual(row["recorded_indemnities_brl"], 40)
                self.assertAlmostEqual(row["pure_premium_brl"], expected_pure)

    def test_known_2024_policy_features_do_not_enter_fit_or_scoring(self):
        # Distinct positive training amounts give the Gamma a nonconstant relationship.
        self.db.execute("UPDATE coffee_policies SET indemnity_cents=3600, original_indemnity='36.00' WHERE proposal_id='2023-1'")
        before, _, original_detail = self.calculate(self.db)
        self.db.execute("""
            UPDATE ml_payment_features SET insured_area_ha=5000, sum_insured_per_ha_brl=900000
            WHERE proposal_id IN ('2024-0', '2024-1')
        """)
        after, _, rescored_detail = self.calculate(self.db)
        self.assertEqual(before, after)
        self.assertEqual(original_detail, rescored_detail)


if __name__ == "__main__":
    unittest.main()
