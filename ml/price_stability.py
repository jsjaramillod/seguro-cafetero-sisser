"""Measure how out-of-range municipal coffee unit values affect the IBGE forecasts."""

from contextlib import closing
from math import isfinite
import sqlite3

import numpy as np

from ml.payment_frequency import MODEL_FEATURES, ROOT, fit_predict, score_predictions, write_csv


PRICE = "municipal_unit_value_brl_per_tonne"


def usable_price(value):
    return value is not None and isfinite(value) and value > 0


def cap_unit_value(train, test):
    prices = [r[PRICE] for r in train if usable_price(r[PRICE])]
    low, high = (min(prices), max(prices)) if prices else (None, None)
    capped = []
    for row in test:
        value = row[PRICE]
        bounded = min(high, max(low, value)) if low is not None and usable_price(value) else None
        capped.append({**dict(row), PRICE: bounded})
    return capped, low, high


def evaluate_fold(train, test, year):
    if not train or not test or any(r["paid"] is None for r in train):
        raise ValueError("Expected reported training outcomes and a nonempty test cohort")
    if max(r["proposal_date"] for r in train) >= min(r["proposal_date"] for r in test):
        raise ValueError(f"Overlapping training and test proposal dates in {year}")
    capped, low, high = cap_unit_value(train, test)
    prices = [r[PRICE] for r in test if usable_price(r[PRICE])]
    y_train = np.array([r["paid"] for r in train])
    observed = np.array([r["paid"] is not None for r in test])
    y_test = np.array([r["paid"] for r in test if r["paid"] is not None])

    # Score both sets with a single fitted IBGE model. Scaling and imputation see only training rows.
    raw, bounded = np.split(fit_predict(train, y_train, test + capped, MODEL_FEATURES["logistic_policy_ibge"]), 2)
    predictions = {
        "last_year": fit_predict(train, y_train, test, MODEL_FEATURES["last_year"]),
        "logistic_policy": fit_predict(train, y_train, test, MODEL_FEATURES["logistic_policy"]),
        "logistic_policy_ibge": raw,
        "logistic_policy_ibge_bounded_price": bounded,
    }
    results = []
    for model, p in predictions.items():
        score = score_predictions(y_test, p[observed]) if len(y_test) else {}
        results.append({
            "test_year": year, "training_year": year - 1, "model": model,
            "training_reported": len(train), "test_policies": len(test), "test_reported": len(y_test),
            "observed_paid_reported": score.get("observed_paid"),
            "expected_paid_test": float(p.sum()), "expected_paid_reported": score.get("expected_paid"),
            "absolute_count_error_reported": score.get("absolute_count_error"), "brier_reported": score.get("brier_score"),
            "train_min_brl_per_tonne": low, "train_max_brl_per_tonne": high,
            "test_missing_unit_value": len(test) - len(prices),
            "test_below_min": sum(v < low for v in prices) if low is not None else None,
            "test_above_max": sum(v > high for v in prices) if high is not None else None,
        })
    return results


def historical_summary(results):
    summary = []
    for model in dict.fromkeys(r["model"] for r in results):
        folds = [r for r in results if r["test_year"] <= 2024 and r["model"] == model]
        n = sum(r["test_reported"] for r in folds)
        summary.append({
            "model": model, "from_year": folds[0]["test_year"], "to_year": folds[-1]["test_year"],
            "reported_policies": n,
            "mean_absolute_annual_count_error": np.mean([r["absolute_count_error_reported"] for r in folds]),
            "pooled_brier_score": sum(r["brier_reported"] * r["test_reported"] for r in folds) / n,
        })
    return summary


def main():
    database = ROOT / "data/derived/coffee.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        reported = db.execute(
            "SELECT * FROM ml_payment_features WHERE paid IS NOT NULL ORDER BY policy_year, proposal_id"
        ).fetchall()
        holdout = db.execute("SELECT * FROM ml_payment_features_2025 ORDER BY proposal_id").fetchall()
    cohorts = {year: [r for r in reported if r["policy_year"] == year] for year in range(2021, 2025)}
    cohorts[2025] = holdout
    results = []
    for year in range(2022, 2026):
        results.extend(evaluate_fold(cohorts[year - 1], cohorts[year], year))
    write_csv(ROOT / "results/payment_frequency_price_stability.csv", results)
    write_csv(ROOT / "results/payment_frequency_price_stability_summary.csv", historical_summary(results))


if __name__ == "__main__":
    main()
