"""Forecast the available 2025 portfolio, evaluating only policies with reported payment outcomes."""

from contextlib import closing
import sqlite3

import numpy as np

from ml.payment_frequency import MODEL_FEATURES, ROOT, fit_predict, score_predictions, write_csv


def compare_2025(train, cohort):
    known = [r for r in train if r["policy_year"] == 2024 and r["paid"] is not None]
    if not known or not cohort or any(r["policy_year"] != 2025 for r in cohort):
        raise ValueError("Expected reported 2024 training outcomes and a non-empty 2025 cohort")
    if max(r["proposal_date"] for r in known) >= min(r["proposal_date"] for r in cohort):
        raise ValueError("Training and holdout proposal dates overlap")
    train_y = np.array([r["paid"] for r in known])
    observed_mask = np.array([r["paid"] is not None for r in cohort])
    y = np.array([r["paid"] for r in cohort if r["paid"] is not None])
    results = []
    predictions = [{"proposal_id": r["proposal_id"]} for r in cohort]
    for name, features in MODEL_FEATURES.items():
        p = fit_predict(known, train_y, cohort, features)
        for policy, probability in zip(predictions, p):
            policy[name] = float(probability)
        scores = score_predictions(y, p[observed_mask]) if len(y) else {}
        results.append({
            "policy_year": 2025, "model": name, "training_year": 2024,
            "training_reported": len(known), "training_paid": int(train_y.sum()),
            "policies": len(cohort), "reported": len(y), "unknown": len(cohort) - len(y),
            "expected_paid_all": float(p.sum()), "predicted_frequency_pct_all": 100.0 * float(p.mean()),
            "observed_paid_reported": scores.get("observed_paid"),
            "expected_paid_reported": scores.get("expected_paid"),
            "absolute_count_error_reported": scores.get("absolute_count_error"),
            "brier_score_reported": scores.get("brier_score"),
        })
    return results, predictions


def main():
    database = ROOT / "data/derived/coffee.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        train = db.execute("SELECT * FROM ml_payment_features WHERE policy_year=2024 ORDER BY proposal_id").fetchall()
        cohort = db.execute("SELECT * FROM ml_payment_features_2025 ORDER BY proposal_id").fetchall()
    results, predictions = compare_2025(train, cohort)
    write_csv(database.parent / "payment_frequency_2025_predictions.csv", predictions)
    write_csv(ROOT / "results/payment_frequency_2025_holdout.csv", results)


if __name__ == "__main__":
    main()
