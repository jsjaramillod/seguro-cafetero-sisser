"""Compare forests, pruned trees and logistic models on reported 2022–2024 payments."""

from contextlib import closing
import sqlite3

import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import FunctionTransformer

from ml.payment_frequency import ROOT, positive_logs, predictors, score_predictions, write_csv
from ml.price_stability import historical_summary
from ml.relative_price_tree import FEATURE_SETS, load_features, predict_fold


def make_forest():
    return make_pipeline(
        FunctionTransformer(positive_logs),
        SimpleImputer(strategy="median", keep_empty_features=True),
        RandomForestClassifier(n_estimators=500, criterion="gini", max_features="sqrt",
                               min_samples_leaf=20, bootstrap=True, ccp_alpha=0.0,
                               random_state=42, n_jobs=1),
    )


def forest_predict(train, train_y, test, features):
    model = make_forest().fit(predictors(train, features), train_y)
    probabilities = model.predict_proba(predictors(test, features))
    return probabilities[:, model.classes_ == 1].sum(axis=1)


def compare(rows):
    cohorts = {
        year: [r for r in rows if r["policy_year"] == year and r["paid"] is not None]
        for year in range(2021, 2025)
    }
    annual = []
    for year in (2022, 2023, 2024):
        train, test = cohorts[year - 1], cohorts[year]
        predictions, _ = predict_fold(train, test, year)
        train_y = np.array([r["paid"] for r in train])
        test_y = np.array([r["paid"] for r in test])
        for name, features in FEATURE_SETS.items():
            predictions[f"forest_{name}"] = forest_predict(train, train_y, test, features)

        for name, probabilities in predictions.items():
            scores = score_predictions(test_y, probabilities)
            annual.append({
                "test_year": year, "training_year": year - 1, "model": name,
                "training_reported": len(train), "test_reported": len(test),
                "observed_paid_reported": scores["observed_paid"],
                "expected_paid_reported": scores["expected_paid"],
                "count_error_reported": scores["count_error"],
                "absolute_count_error_reported": scores["absolute_count_error"],
                "brier_reported": scores["brier_score"],
            })
    return annual, historical_summary(annual)


def main():
    database = ROOT / "data/derived/coffee.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        annual, summary = compare(load_features(db))
    write_csv(ROOT / "results/payment_forest_by_year.csv", annual)
    write_csv(ROOT / "results/payment_forest_summary.csv", summary)


if __name__ == "__main__":
    main()
