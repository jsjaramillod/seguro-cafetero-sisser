"""Backtest pruned payment trees and the municipal-to-state coffee unit value."""

import argparse
from contextlib import closing
import sqlite3

import numpy as np
from sklearn.impute import SimpleImputer
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import FunctionTransformer
from sklearn.tree import DecisionTreeClassifier

from ml.payment_frequency import (
    ECONOMIC_FEATURES, MODEL_FEATURES, POLICY_FEATURES, ROOT, fit_predict, positive_logs,
    predictors, score_predictions, write_csv,
)
from ml.price_stability import cap_unit_value, historical_summary, usable_price


YIELD, NOMINAL = ECONOMIC_FEATURES
RELATIVE = "municipal_to_state_unit_value"
FEATURE_SETS = {
    "policy": POLICY_FEATURES,
    "policy_ibge": POLICY_FEATURES + (YIELD, NOMINAL),
    "policy_ibge_relative": POLICY_FEATURES + (YIELD, RELATIVE),
}


def load_features(db, *, holdout=False):
    table = "ml_payment_features_2025" if holdout else "ml_payment_features"
    where = "" if holdout else "WHERE f.paid IS NOT NULL"
    rows = db.execute(f"""
        SELECT f.*, s.reference_year AS state_reference_year,
               f.municipal_unit_value_brl_per_tonne
                   / (1000.0 * s.production_value_thousand_brl / s.production_tonnes)
                   AS municipal_to_state_unit_value
        FROM {table} AS f
        LEFT JOIN pam_coffee_mg_state AS s ON s.reference_year = f.pam_reference_year
        {where}
        ORDER BY f.policy_year, f.proposal_id
    """).fetchall()
    if any(r["pam_reference_year"] is not None and r["state_reference_year"] is None for r in rows):
        raise ValueError("A selected PAM edition has no state total")
    return rows


def make_tree():
    return make_pipeline(
        FunctionTransformer(positive_logs),
        SimpleImputer(strategy="median", keep_empty_features=True),
        DecisionTreeClassifier(criterion="gini", min_samples_leaf=20, ccp_alpha=0.005, random_state=42),
    )


def tree_predict(train, train_y, test, features):
    model = make_tree().fit(predictors(train, features), train_y)
    probabilities = model.predict_proba(predictors(test, features))
    positive = model.classes_ == 1
    return probabilities[:, positive].sum(axis=1), model


def price_support(train, test, year, name):
    training = [r[name] for r in train if usable_price(r[name])]
    scoring = [r[name] for r in test if usable_price(r[name])]
    low, high = (min(training), max(training)) if training else (None, None)
    return {
        "test_year": year, "feature": name, "train_with_value": len(training),
        "train_min": low, "train_max": high, "test_policies": len(test),
        "test_with_value": len(scoring), "test_missing": len(test) - len(scoring),
        "test_outside_training_range": sum(v < low or v > high for v in scoring) if training else None,
    }


def predict_fold(train, test, year):
    if not train or not test or any(r["paid"] not in (0, 1) or r["policy_year"] != year - 1 for r in train):
        raise ValueError(f"Expected known outcomes from {year - 1} and a nonempty {year} test cohort")
    if any(r["policy_year"] != year or not r["proposal_date"] for r in test) or any(
        not r["proposal_date"] for r in train
    ):
        raise ValueError(f"Invalid policy year or proposal date for the {year} fold")
    if max(r["proposal_date"] for r in train) >= min(r["proposal_date"] for r in test):
        raise ValueError(f"Training and test proposal dates overlap in {year}")

    train_y = np.array([r["paid"] for r in train])
    predictions = {
        model: fit_predict(train, train_y, test, features) for model, features in MODEL_FEATURES.items()
    }
    capped, _, _ = cap_unit_value(train, test)
    predictions["logistic_policy_ibge_bounded_price"] = fit_predict(train, train_y, capped, FEATURE_SETS["policy_ibge"])
    predictions["logistic_policy_ibge_relative"] = fit_predict(train, train_y, test, FEATURE_SETS["policy_ibge_relative"])

    tree_details = {}
    for name, features in FEATURE_SETS.items():
        name = f"tree_{name}"
        predictions[name], fitted = tree_predict(train, train_y, test, features)
        tree = fitted.steps[-1][1]
        root_index = tree.tree_.feature[0]
        tree_details[name] = (tree.get_n_leaves(), features[root_index] if root_index >= 0 else None)

    return predictions, tree_details


def evaluate_fold(train, test, year):
    predictions, tree_details = predict_fold(train, test, year)
    observed = np.array([r["paid"] is not None for r in test])
    test_y = np.array([r["paid"] for r in test if r["paid"] is not None])
    annual = []
    for model, p in predictions.items():
        score = score_predictions(test_y, p[observed]) if len(test_y) else {}
        leaves, root = tree_details.get(model, (None, None))
        annual.append({
            "test_year": year, "training_year": year - 1, "model": model, "training_reported": len(train),
            "test_policies": len(test), "test_reported": len(test_y), "observed_paid_reported": score.get("observed_paid"),
            "expected_paid_test": float(p.sum()), "predicted_frequency_pct_test": 100 * float(p.mean()),
            "expected_paid_reported": score.get("expected_paid"), "absolute_count_error_reported": score.get("absolute_count_error"),
            "brier_reported": score.get("brier_score"), "tree_leaves": leaves, "tree_root_feature": root,
        })
    return annual, predictions


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--include-2025", action="store_true", help="also forecast the pinned partial 2025 extract")
    args = parser.parse_args()
    database = ROOT / "data/derived/coffee.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        reported = load_features(db)
        cohorts = {year: [r for r in reported if r["policy_year"] == year] for year in range(2021, 2025)}
        if args.include_2025:
            cohorts[2025] = load_features(db, holdout=True)

    output = ROOT / "results"
    annual, support = [], []
    for year in sorted(cohorts)[1:]:
        train, test = cohorts[year - 1], cohorts[year]
        rows, predictions = evaluate_fold(train, test, year)
        if year == 2025:
            write_csv(output / "relative_price_tree_2025_forecasts.csv", rows)
            write_csv(database.parent / "relative_price_tree_2025_predictions.csv", [
                {"proposal_id": r["proposal_id"], **{name: p[i] for name, p in predictions.items()}}
                for i, r in enumerate(test)
            ])
            continue
        annual.extend(rows)
        support.extend(price_support(train, test, year, field) for field in (NOMINAL, RELATIVE))

    write_csv(output / "relative_price_tree_by_year.csv", annual)
    write_csv(output / "relative_price_tree_summary.csv", historical_summary(annual))
    write_csv(output / "relative_price_tree_price_ranges.csv", support)


if __name__ == "__main__":
    main()
