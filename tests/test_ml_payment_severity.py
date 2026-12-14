"""Check the units, sample selection and temporal isolation of the severity backtest."""

import unittest


class PaymentSeverity(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy as np
            import sklearn
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML requirements to run severity tests") from error
        from ml import payment_severity

        cls.np = np
        cls.ml = payment_severity

    def test_constant_predictors_give_arithmetic_mean_in_brl(self):
        train = [{"area": 3, "indemnity_cents": cents} for cents in (250, 1000, 2500)]
        test = [{"area": 3, "indemnity_cents": None}, {"area": 3, "indemnity_cents": 90000}]
        # BRL 2.50, 10.00 and 25.00 have an arithmetic mean of BRL 12.50.
        for features in ((), ("area",)):
            with self.subTest(features=features):
                self.np.testing.assert_allclose(self.ml.predict_severity(train, test, features), [12.5, 12.5])

    def test_gamma_uses_training_median_and_ignores_held_out_amounts(self):
        train = [{"area": x, "indemnity_cents": 1200 * x} for x in (1, 2, 4, 8, 16)]
        test = [{"area": x, "indemnity_cents": 600} for x in (None, 4, 16)]
        expected = self.ml.predict_severity(train, test, ("area",))
        self.assertGreater(expected[0], 0)
        self.assertAlmostEqual(expected[0], expected[1])
        self.assertGreater(expected[2], expected[1])
        changed = [{**r, "indemnity_cents": 10**12} for r in test]
        changed.extend({"area": 1000, "indemnity_cents": None} for _ in range(10))
        self.np.testing.assert_allclose(self.ml.predict_severity(train, changed, ("area",))[:3], expected)

    def test_only_positive_payments_enter_previous_year_folds(self):
        cents_by_year = {2021: [200, 800], 2022: [1200, 1800, 2100],
                         2023: [350, 1250], 2024: [3000, 1500, 150, 2400]}
        rows = []
        for year, positive in cents_by_year.items():
            for i, amount in enumerate([*positive, 0, None]):
                rows.append({
                    "proposal_id": f"{year}-{i}", "proposal_date": f"{year}-03-01",
                    "policy_year": year, "indemnity_cents": amount,
                    "insured_area_ha": 1 + i, "sum_insured_per_ha_brl": 2000,
                    "municipal_yield_tonnes_per_ha": 2, "municipal_unit_value_brl_per_tonne": 5000,
                })
        annual, summary = self.ml.compare(rows)
        self.assertEqual(len(annual), 9)
        for row in annual:
            year = row["test_year"]
            current = cents_by_year[year]
            prior = cents_by_year[year - 1]
            self.assertEqual((row["training_positive"], row["test_positive"]), (len(prior), len(current)))
            self.assertAlmostEqual(row["observed_total_brl"], sum(current) / 100)
            if row["model"] == "previous_year_mean":
                self.assertAlmostEqual(row["predicted_total_brl"], sum(prior) / len(prior) / 100 * len(current))
        self.assertEqual({r["model"] for r in annual}, {"previous_year_mean", "gamma_policy", "gamma_policy_ibge"})

        pooled = next(row for row in summary if row["model"] == "previous_year_mean")
        errors, annual_errors = [], []
        for year in (2022, 2023, 2024):
            previous_mean_cents = sum(cents_by_year[year - 1]) / len(cents_by_year[year - 1])
            fold_errors = [(previous_mean_cents - cents) / 100 for cents in cents_by_year[year]]
            errors.extend(fold_errors)
            annual_errors.append(abs(sum(fold_errors)))
        self.assertAlmostEqual(pooled["mae_brl"], sum(abs(e) for e in errors) / len(errors))
        self.assertAlmostEqual(pooled["rmse_brl"], (sum(e * e for e in errors) / len(errors)) ** 0.5)
        self.assertAlmostEqual(pooled["mean_absolute_annual_total_error_brl"], sum(annual_errors) / 3)


if __name__ == "__main__":
    unittest.main()
