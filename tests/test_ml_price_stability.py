"""Verify that the economic sensitivity changes only the out-of-range unit value."""

import unittest


PRICE = "municipal_unit_value_brl_per_tonne"


class UnitValueBounds(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            from ml.price_stability import cap_unit_value, evaluate_fold
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML dependencies to run price stability tests") from error
        cls.cap = staticmethod(cap_unit_value)
        cls.evaluate = staticmethod(evaluate_fold)

    def test_training_only_bounds_and_unchanged_inputs(self):
        train = [{PRICE: v} for v in (20.0, None, 0.0, -1.0, float("inf"), 10.0)]
        test = [
            {PRICE: v, "municipal_yield_tonnes_per_ha": i + 2, "paid": i % 2}
            for i, v in enumerate((2.0, 10.0, 13.0, 20.0, 100.0, None))
        ]
        train_before = [row.copy() for row in train]
        test_before = [row.copy() for row in test]
        capped, low, high = self.cap(train, test)
        self.assertEqual((low, high), (10.0, 20.0))
        self.assertEqual(capped, [
            {**row, PRICE: v} for row, v in zip(test_before, (10.0, 10.0, 13.0, 20.0, 20.0, None))
        ])
        self.assertEqual(train, train_before)
        self.assertEqual(test, test_before)

    def test_no_usable_training_prices(self):
        train = [{PRICE: value} for value in (None, 0, float("nan"))]
        test = [{PRICE: 12.0}, {PRICE: None}]
        capped, low, high = self.cap(train, test)
        self.assertEqual((low, high), (None, None))
        self.assertEqual(capped, [{PRICE: None}, {PRICE: None}])
        self.assertEqual(test[0][PRICE], 12.0)

    def test_single_observed_training_value(self):
        capped, low, high = self.cap([{PRICE: 7.5}, {PRICE: None}],
                                    [{PRICE: 5.0}, {PRICE: 8.2}, {PRICE: None}])
        self.assertEqual((low, high), (7.5, 7.5))
        self.assertEqual([r[PRICE] for r in capped], [7.5, 7.5, None])

    def test_extreme_price_changes_projection_while_unknown_outcome_stays_unscored(self):
        def policy(year, price, paid):
            return {"proposal_date": f"{year}-01-01", PRICE: price, "paid": paid, "insured_area_ha": 2.0,
                    "sum_insured_per_ha_brl": 1000.0, "municipal_yield_tonnes_per_ha": 2.0}

        train = [policy(2024, v, y) for v, y in [(1, 0), (2, 0), (5, 1), (6, 1)]]
        def run(price):
            return {r["model"]: r for r in self.evaluate(train, [policy(2025, price, None)], 2025)}

        extreme = run(60)
        at_limit = run(6)
        raw = "logistic_policy_ibge"
        bounded = "logistic_policy_ibge_bounded_price"
        self.assertAlmostEqual(extreme[bounded]["expected_paid_test"], at_limit[raw]["expected_paid_test"])
        self.assertGreater(extreme[raw]["expected_paid_test"], extreme[bounded]["expected_paid_test"])
        self.assertEqual(extreme[bounded]["test_above_max"], 1)
        self.assertEqual(extreme[bounded]["test_reported"], 0)
        self.assertIsNone(extreme[bounded]["absolute_count_error_reported"])
        self.assertIsNone(extreme[bounded]["brier_reported"])


if __name__ == "__main__":
    unittest.main()
