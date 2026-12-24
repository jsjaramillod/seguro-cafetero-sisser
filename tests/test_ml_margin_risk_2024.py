"""Validate both simulation estimators with known probabilities and published SQL totals."""

import csv
from decimal import Decimal
import sqlite3
import unittest


class MarginRisk(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy
            from scipy import stats
            from ml import margin_risk_2024
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "scipy", "sklearn"}:
                raise unittest.SkipTest("Install the ML requirements to run the simulation tests") from exc
            raise
        cls.np = numpy
        cls.stats = stats
        cls.model = margin_risk_2024

    def setUp(self):
        self.rng = self.np.random.default_rng(42)

    def test_history_filter_keeps_zeros_and_repeated_payments(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE coffee_policies (year, state_code, insurer, indemnity_cents)")
        name = "BRASILSEG COMPANHIA DE SEGUROS"
        db.executemany("INSERT INTO coffee_policies VALUES (?,?,?,?)", [
            (2020, "MG", name, 10), (2021, "MG", name, 15), (2021, "MG", name, 15),
            (2022, "MG", name, 0), (2023, "MG", name, None), (2023, "MG", name, 200),
            (2024, "MG", name, 300), (2023, "SP", name, 50), (2023, "MG", "Other", 70)])
        sql = (self.model.ROOT / "sql/34_margin_risk_inputs_2024.sql").read_text()
        self.assertEqual(db.execute(sql).fetchall(), [(2021, 15), (2021, 15), (2022, 0), (2023, 200)])

    def test_costs_include_zero_count_paths_and_batch_boundaries(self):
        counts = self.np.resize([0, 1, 0, 2, 4, 0], self.model.BATCH + 5)
        costs = self.model.simulate_costs(self.rng, counts, self.np.array([250]))
        self.np.testing.assert_array_equal(costs, counts * 250)

    def test_importance_sampling_matches_binomial_tails_with_equality_passing(self):
        # Ten possible payments of 100 cents each. A total of exactly 500 cents meets the target.
        for p in (0.03, 0.85):
            breach, weighted = self.model.independent_tail(
                self.rng, 10, p, self.np.array([100]), Decimal(500), 80_000)
            self.assertEqual(breach, p < 0.5)
            exact = self.stats.binom.sf(5, 10, p) if breach else self.stats.binom.cdf(5, 10, p)
            self.assertLess(abs(weighted.mean() - exact), 5 * weighted.std() / len(weighted)**0.5)

    def test_unequal_severities_match_exact_enumeration(self):
        # Each policy costs 0, 100 or 350 cents with probabilities 0.8, 0.1 and 0.1.
        law = self.np.array([0.8, 0, 0.1, 0, 0, 0, 0, 0.1])
        exact = self.np.convolve(self.np.convolve(law, law), law)[9:].sum()
        breach, weighted = self.model.independent_tail(
            self.rng, 3, 0.2, self.np.array([100, 350]), Decimal("400.8"), 80_000)
        self.assertTrue(breach)
        self.assertLess(abs(weighted.mean() - exact), 5 * weighted.std() / len(weighted)**0.5)

    def test_common_rate_matches_beta_binomial(self):
        p, rho, n = 33 / 965, 0.01, 120
        amounts = self.np.array([1])
        costs = self.model.direct(self.rng, n, p, rho, amounts, 100_000)
        exact = self.stats.betabinom(n, p * 99, (1 - p) * 99)
        self.assertAlmostEqual(costs.mean(), n * p, delta=0.06)
        self.assertAlmostEqual(costs.var(), exact.var(), delta=0.3)
        samples, weights = self.model.shared_tail(self.rng, n, p, rho, amounts, 100_000)
        weighted = weights * (samples > 12)
        self.assertLess(abs(weighted.mean() - exact.sf(12)), 5 * weighted.std() / len(weighted)**0.5)

    def test_tiny_tails_survive_conversion_to_percent(self):
        weights = self.np.tile([0.0, 2e-20], 5000)
        for breach in (False, True):
            estimate, lower, upper = self.model.risk_interval(breach, weights)
            self.assertTrue(0 < lower < estimate < upper < 100)
            self.assertEqual(estimate if breach else 100 - estimate, Decimal("1e-18"))

    def test_published_results_match_sql_and_direct_simulation(self):
        def read(table):
            with (self.model.ROOT / "results" / table).open() as stream:
                return list(csv.DictReader(stream))

        prices = {(r["scenario"], r["rule"]): r for r in read("reconciled_pricing_2024.csv")}
        rows = read("margin_risk_2024.csv")
        checks = {(r["scenario"], r["rule"]): r for r in read("margin_risk_checks_2024.csv")}
        self.assertEqual(len(rows), 12)
        self.assertEqual(len(checks), 12)
        for scenario in ("reference", "shared_rate", "stress_15pct", "stress_30pct"):
            sql_scenario = "pooled_mean" if scenario in ("reference", "shared_rate") else scenario
            previous = -1
            for rule in self.model.RULES:
                r = next(row for row in rows if (row["scenario"], row["rule"]) == (scenario, rule))
                check = checks[scenario, rule]
                self.assertEqual(int(r["unresolved"]), 760)
                self.assertEqual(int(check["severity_observations"]), 533)
                self.assertEqual(r["expected_margin_pct"], prices[sql_scenario, rule]["estimated_margin_pct"])
                risk = Decimal(r["probability_below_target_pct"])
                self.assertTrue(previous < risk < 100)
                self.assertTrue(Decimal(r["mc_95_low_pct"]) < risk < Decimal(r["mc_95_high_pct"]))
                previous = risk
                direct = int(check["direct_breaches"]) / int(check["direct_trials"])
                self.assertAlmostEqual(float(risk) / 100, direct, delta=0.003)
