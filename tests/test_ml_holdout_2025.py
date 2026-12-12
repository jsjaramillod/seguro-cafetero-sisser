"""Check the frozen 2025 comparison on a synthetic portfolio, without policy data."""

import unittest


class FrozenHoldout(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy
            import sklearn
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML dependencies to run the holdout comparison") from error
        from ml.holdout_2025 import compare_2025

        cls.compare = staticmethod(compare_2025)

    @staticmethod
    def policies(year, outcomes):
        return [
            {
                "proposal_id": f"{year}-{i}", "policy_year": year,
                "proposal_date": f"{year}-01-{i + 1:02d}", "paid": y,
                "insured_area_ha": float(i + 2), "sum_insured_per_ha_brl": 1000 + i * 100,
                "municipal_yield_tonnes_per_ha": 2 + i * 0.5,
                "municipal_unit_value_brl_per_tonne": 1200 + i * 50,
            }
            for i, y in enumerate(outcomes)
        ]

    def setUp(self):
        self.train = self.policies(2024, [1, 0, 0, 0, None])
        self.cohort = self.policies(2025, [None, None, None])
        self.fields = (
            "observed_paid_reported", "expected_paid_reported",
            "absolute_count_error_reported", "brier_score_reported",
        )

    def indexed(self, train, cohort):
        rows, predictions = self.compare(train, cohort)
        self.assertEqual([r["proposal_id"] for r in predictions], [r["proposal_id"] for r in cohort])
        indexed = {r["model"]: r for r in rows}
        self.assertEqual(len(rows), 3)
        self.assertEqual(set(indexed), {"last_year", "logistic_policy", "logistic_policy_ibge"})
        return indexed

    def test_all_unknown_supports_projections_but_not_validation(self):
        models = self.indexed(self.train, self.cohort)
        for name, result in models.items():
            with self.subTest(model=name):
                self.assertEqual(result["training_reported"], 4)
                self.assertEqual((result["policies"], result["reported"], result["unknown"]), (3, 0, 3))
                self.assertTrue(0 <= result["expected_paid_all"] <= 3)
                self.assertAlmostEqual(result["predicted_frequency_pct_all"], 100 * result["expected_paid_all"] / 3)
                for field in self.fields:
                    self.assertIsNone(result[field])
        self.assertAlmostEqual(models["last_year"]["expected_paid_all"], 0.75)

    def test_other_years_cannot_influence_the_2024_fit(self):
        expected = self.indexed(self.train, self.cohort)
        for invalid_year in (2023, 2025):
            with self.subTest(invalid_year=invalid_year):
                mixed = self.policies(invalid_year, [1, 1, 1, 1]) + self.train
                try:
                    actual = self.indexed(mixed, self.cohort)
                except ValueError:
                    # A caller that accidentally supplies multiple training years may be rejected.
                    continue
                for name, result in actual.items():
                    self.assertEqual(result["training_reported"], expected[name]["training_reported"])
                    self.assertAlmostEqual(result["expected_paid_all"], expected[name]["expected_paid_all"])

    def test_reported_only_metrics_keep_explicit_zero_and_ignore_unknown(self):
        sets = [self.policies(2025, outcomes) for outcomes in ([1, 0, None], [0, 0, None], [None] * 3)]
        positive, zero, missing = [self.indexed(self.train, group) for group in sets]
        for name in positive:
            with self.subTest(model=name):
                for result, observed in ((positive[name], 1), (zero[name], 0)):
                    self.assertEqual((result["reported"], result["unknown"]), (2, 1))
                    self.assertEqual(result["observed_paid_reported"], observed)
                    self.assertAlmostEqual(result["expected_paid_all"], missing[name]["expected_paid_all"])
                    self.assertAlmostEqual(result["absolute_count_error_reported"],
                                           abs(result["expected_paid_reported"] - observed))
                    self.assertTrue(0 <= result["brier_score_reported"] <= 1)
                self.assertAlmostEqual(positive[name]["expected_paid_reported"], zero[name]["expected_paid_reported"])
        self.assertAlmostEqual(positive["last_year"]["expected_paid_reported"], 0.5)
        self.assertAlmostEqual(positive["last_year"]["brier_score_reported"], 0.3125)
        self.assertAlmostEqual(zero["last_year"]["brier_score_reported"], 0.0625)


if __name__ == "__main__":
    unittest.main()
