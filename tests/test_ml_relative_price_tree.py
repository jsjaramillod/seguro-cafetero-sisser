"""Check the pruned payment tree on synthetic policies with known leaf frequencies."""

import sqlite3
from contextlib import closing
import unittest


class PrunedPaymentTree(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy as np
            from sklearn.tree import DecisionTreeClassifier
        except ModuleNotFoundError as error:
            if error.name not in {"numpy", "sklearn"}:
                raise
            raise unittest.SkipTest("Install the ML requirements to run the payment tree tests") from error
        from ml.relative_price_tree import load_features, make_tree, tree_predict

        cls.load_features = staticmethod(load_features)
        cls.np = np
        cls.tree_class = DecisionTreeClassifier
        cls.make_tree = staticmethod(make_tree)
        cls.tree_predict = staticmethod(tree_predict)

    def test_state_denominator_uses_same_pam_year_and_preserves_missing_values(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.row_factory = sqlite3.Row
            db.executescript("""
                CREATE TABLE ml_payment_features (proposal_id TEXT, policy_year INT, pam_reference_year INT,
                    paid INT, municipal_unit_value_brl_per_tonne REAL);
                INSERT INTO ml_payment_features VALUES ('a', 2024, 2022, 0, 9000), ('b', 2024, 2023, 1, 9000),
                    ('c', 2024, 2023, 1, NULL), ('d', 2024, 2023, NULL, 5000);
                CREATE TABLE pam_coffee_mg_state (reference_year INT PRIMARY KEY, production_tonnes INT,
                    production_value_thousand_brl INT);
                INSERT INTO pam_coffee_mg_state VALUES (2022, 200, 1000), (2023, 300, 4500);
            """)
            rows = self.load_features(db)
            self.assertEqual([r["proposal_id"] for r in rows], ["a", "b", "c"])
            self.assertEqual([r["municipal_to_state_unit_value"] for r in rows], [1.8, 0.6, None])
            db.execute("DELETE FROM pam_coffee_mg_state WHERE reference_year = 2022")
            with self.assertRaisesRegex(ValueError, "PAM edition"):
                self.load_features(db)

    def test_pruning_removes_a_weak_split_allowed_by_leaf_size(self):
        x = self.np.repeat([[1.0], [2.0]], 60, axis=0)
        y = [1] * 22 + [0] * 38 + [1] * 25 + [0] * 35
        model = self.make_tree()
        step_name, tree = model.steps[-1]
        self.assertIsInstance(tree, self.tree_class)
        self.assertEqual((tree.ccp_alpha, tree.min_samples_leaf, tree.random_state), (0.005, 20, 42))

        # Both children have 60 observations. Their frequencies differ too little to keep the split.
        unpruned = self.make_tree().set_params(**{f"{step_name}__ccp_alpha": 0})
        unpruned.fit(x, y)
        model.fit(x, y)
        self.assertEqual(unpruned.steps[-1][1].get_n_leaves(), 2)
        self.assertEqual(tree.get_n_leaves(), 1)
        self.np.testing.assert_allclose(model.predict_proba(x)[:, 1], sum(y) / len(y))

    def test_unknown_test_outcomes_and_extreme_batch_do_not_change_predictions(self):
        train = [{"price": v} for v in [1.0] * 60 + [9.0] * 40 + [None] * 5]
        y = self.np.array([0] * 60 + [1] * 40 + [0] * 5)
        test = [{"price": v, "paid": None} for v in (None, 0.1, 1.0, 9.0, 100.0)]
        original, fitted = self.tree_predict(train, y, test, ("price",))
        self.assertEqual(fitted.steps[-1][1].get_n_leaves(), 2)
        # The training median is 1. The out-of-range values land in the nearest boundary leaf.
        self.np.testing.assert_allclose(original, [0, 0, 0, 1, 1])

        # A large high-price batch would change the imputation median if test rows entered the fit.
        later = [{**row, "paid": 1} for row in test] + [{"price": 200.0, "paid": 0}] * 200
        rescored, _ = self.tree_predict(train, y, later, ("price",))
        self.np.testing.assert_allclose(rescored[:len(test)], original)


if __name__ == "__main__":
    unittest.main()
