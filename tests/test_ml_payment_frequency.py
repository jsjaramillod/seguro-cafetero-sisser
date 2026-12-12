"""Public checks of payment-frequency model scoring and preprocessing on synthetic policies."""

import unittest


class PaymentFrequencyModel(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # The pricing demo runs with just the standard library. These checks need the ML dependencies.
        try:
            import numpy as np
            import sklearn
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML requirements to run payment-frequency tests") from error
        from ml import payment_frequency

        cls.np = np
        cls.ml = payment_frequency

    def test_expected_count_and_brier_use_probabilities(self):
        observed = self.np.array([1, 1, 0, 0])
        probabilities = self.np.array([0.8, 0.3, 0.4, 0.1])
        scores = self.ml.score_predictions(observed, probabilities)

        self.assertEqual(scores["observed_paid"], 2)
        self.assertAlmostEqual(scores["expected_paid"], 1.6)
        self.assertAlmostEqual(scores["count_error"], -0.4)
        self.assertAlmostEqual(scores["absolute_count_error"], 0.4)
        self.assertAlmostEqual(scores["brier_score"], 0.175)

    def test_direction_and_held_out_batch_invariance(self):
        np = self.np
        x = np.array([[1, 2], [2, np.nan], [4, 4], [16, 2], [32, 4], [64, np.nan]])
        model = self.ml.make_model()
        model.fit(x, np.array([0, 0, 0, 1, 1, 1]))

        comparison = np.array([[2, np.nan], [32, np.nan]])
        original = model.predict_proba(comparison)[:, 1]
        self.assertLess(original[0], original[1])
        np.testing.assert_allclose(model.predict_proba(comparison).sum(axis=1), 1)
        # Additional policies scored in the same batch cannot change the original two predictions.
        later_batch = np.vstack([comparison, [[np.nan, np.nan], [1e4, 1e4]]])
        np.testing.assert_allclose(model.predict_proba(later_batch)[:2, 1], original)

    def test_comparison_uses_previous_cohort_and_common_reported_outcomes(self):
        labels = {2021: [0, 0, 1], 2022: [0, 1], 2023: [0, 1, 1, 1], 2024: [1, 0, 0, 0, 0]}

        def policy(year, paid, x):
            return {"policy_year": year, "proposal_date": f"{year}-06-01", "paid": paid,
                    "insured_area_ha": x, "sum_insured_per_ha_brl": 1000,
                    "municipal_yield_tonnes_per_ha": x, "municipal_unit_value_brl_per_tonne": 500}

        reported = [policy(year, paid, 2 + i) for year, outcomes in labels.items()
                    for i, paid in enumerate(outcomes)]
        unknown = [policy(year, None, 1e25) for year in labels]
        results, summary, diagnostic = self.ml.compare(reported + unknown)
        expected_results, expected_summary, _ = self.ml.compare(reported)
        self.assertEqual(results, expected_results)
        self.assertEqual(summary, expected_summary)
        self.assertEqual([r["unknown"] for r in diagnostic], [1] * 4)
        self.assertEqual(len(results), 9)

        for year in (2022, 2023, 2024):
            fold = {r["model"]: r for r in results if r["test_year"] == year}
            self.assertEqual(set(fold), {"last_year", "logistic_policy", "logistic_policy_ibge"})
            for r in fold.values():
                self.assertEqual((r["training_year"], r["training_reported"]), (year - 1, len(labels[year - 1])))
                self.assertEqual((r["test_reported"], r["observed_paid"]), (len(labels[year]), sum(labels[year])))
            prior_frequency = sum(labels[year - 1]) / len(labels[year - 1])
            self.assertAlmostEqual(fold["last_year"]["expected_paid"], len(labels[year]) * prior_frequency)

        # Moving a 2024 covariate cannot affect 2022 or 2023. Moving a 2021 covariate
        # also cannot affect the 2024 fit, whose only training cohort is 2023.
        modified = [dict(r) for r in reported]
        modified[-1]["insured_area_ha"] = 1e20
        future_change, _, _ = self.ml.compare(modified)
        self.assertEqual([r for r in results if r["test_year"] < 2024],
                         [r for r in future_change if r["test_year"] < 2024])
        modified = [dict(r) for r in reported]
        modified[0]["insured_area_ha"] = 1e20
        earlier_change, _, _ = self.ml.compare(modified)
        self.assertEqual([r for r in results if r["test_year"] == 2024],
                         [r for r in earlier_change if r["test_year"] == 2024])

    def test_constant_features_preserve_observed_frequency(self):
        np = self.np
        model = self.ml.make_model()
        train = np.full((8, 2), 10.0)
        model.fit(train, np.array([1, 1, 0, 0, 0, 0, 0, 0]))
        self.assertAlmostEqual(model.predict_proba([[10., 10.]])[0, 1], .25, delta=.001)

    def test_economic_covariate_entirely_missing_in_train(self):
        np = self.np
        model = self.ml.make_model()
        train = np.array([[1, np.nan], [2, np.nan], [4, np.nan], [8, np.nan]])
        model.fit(train, np.array([0, 0, 1, 1]))
        probabilities = model.predict_proba(np.array([[3, np.nan], [3, 2.0]]))
        self.assertTrue(np.isfinite(probabilities).all())
        self.assertTrue(((probabilities >= 0) & (probabilities <= 1)).all())
        np.testing.assert_allclose(probabilities.sum(axis=1), 1)


if __name__ == "__main__":
    unittest.main()
