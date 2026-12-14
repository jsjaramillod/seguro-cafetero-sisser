"""Synthetic checks for payment probabilities from a bootstrapped classification forest."""

import unittest


class PaymentForest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy as np
            from sklearn.ensemble import RandomForestClassifier
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML dependencies to run the payment forest tests") from error
        from ml.payment_forest import forest_predict, make_forest

        cls.np = np
        cls.forest_class = RandomForestClassifier
        cls.make_forest = staticmethod(make_forest)
        cls.predict = staticmethod(forest_predict)

    def test_probabilities_average_bootstrap_leaf_rates(self):
        np = self.np
        y = np.array([1] * 25 + [0] * 75)
        model = self.make_forest().fit(np.ones((len(y), 1)), y)
        forest = model.steps[-1][1]
        self.assertIsInstance(forest, self.forest_class)
        self.assertEqual((forest.n_estimators, forest.min_samples_leaf, forest.max_features,
                          forest.bootstrap, forest.random_state, forest.n_jobs),
                         (500, 20, "sqrt", True, 42, 1))
        # Every tree is a single leaf. Its payment probability is the mean of its own bootstrap labels.
        expected = np.mean([y[indices].mean() for indices in forest.estimators_samples_])
        self.assertTrue(0.2 < expected < 0.3)
        train = [{"unit_value": 1.0} for _ in y]
        test = [{"unit_value": 1.0}, {"unit_value": 3.0}]
        np.testing.assert_allclose(self.predict(train, y, test, ("unit_value",)), [expected, expected])

    def test_training_median_and_predictions_ignore_evaluation_batch(self):
        np = self.np
        train = [{"unit_value": v} for v in [1.0] * 90 + [9.0] * 60 + [None] * 5]
        y = np.array([0] * 90 + [1] * 60 + [0] * 5)
        test = [{"unit_value": v, "paid": 0} for v in (None, 0, 1.0, 9.0, 90.0)]
        original = self.predict(train, y, test, ("unit_value",))
        # Missing and nonpositive values use the training median, which matches the low-price group.
        np.testing.assert_allclose(original[:3], [original[2]] * 3)
        np.testing.assert_allclose(original[3:], [original[3]] * 2)
        self.assertLess(original[2], 0.05)
        self.assertGreater(original[3], 0.95)
        new_batch = [{**r, "paid": 1} for r in test] + [{"unit_value": 900.0, "paid": None}] * 300
        rescored = self.predict(train, y, new_batch, ("unit_value",))
        np.testing.assert_allclose(rescored[:len(test)], original)

    def test_single_class_training_returns_its_positive_probability(self):
        train = [{"unit_value": 1.0}] * 50
        test = [{"unit_value": None}, {"unit_value": 99.0}]
        for paid in (0, 1):
            with self.subTest(paid=paid):
                y = self.np.full(len(train), paid)
                self.np.testing.assert_array_equal(self.predict(train, y, test, ("unit_value",)), [paid, paid])


if __name__ == "__main__":
    unittest.main()
