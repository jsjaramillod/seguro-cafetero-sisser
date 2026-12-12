"""Compare previous-year payment frequency with two regularized logistic regressions."""

import argparse
import csv
from pathlib import Path
import sqlite3
from contextlib import closing
from tempfile import NamedTemporaryFile
import warnings

import numpy as np
from sklearn.exceptions import ConvergenceWarning
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import FunctionTransformer, StandardScaler


ROOT = Path(__file__).resolve().parents[1]
POLICY_FEATURES = ("insured_area_ha", "sum_insured_per_ha_brl")
ECONOMIC_FEATURES = ("municipal_yield_tonnes_per_ha", "municipal_unit_value_brl_per_tonne")
MODEL_FEATURES = {
    "last_year": (),
    "logistic_policy": POLICY_FEATURES,
    "logistic_policy_ibge": POLICY_FEATURES + ECONOMIC_FEATURES,
}


def positive_logs(values):
    values = np.asarray(values, dtype=float)
    return np.log(np.where(np.isfinite(values) & (values > 0), values, np.nan))


def make_model():
    return make_pipeline(
        FunctionTransformer(positive_logs),
        SimpleImputer(strategy="median", keep_empty_features=True),
        StandardScaler(),
        LogisticRegression(C=1.0, penalty="l2", solver="lbfgs", max_iter=1000, tol=1e-9),
    )


def score_predictions(y, p):
    observed = int(np.sum(y))
    expected = float(np.sum(p))
    return {
        "observed_paid": observed,
        "expected_paid": expected,
        "count_error": expected - observed,
        "absolute_count_error": abs(expected - observed),
        "brier_score": float(np.mean((p - y) ** 2)),
    }


def predictors(rows, names):
    return np.array([[r[name] for name in names] for r in rows], dtype=float)


def fit_predict(train, train_y, test, features):
    if not features:
        return np.full(len(test), train_y.mean())
    fit = make_model()
    with warnings.catch_warnings():
        warnings.simplefilter("error", ConvergenceWarning)
        fit.fit(predictors(train, features), train_y)
    return fit.predict_proba(predictors(test, features))[:, 1]


def compare(rows):
    cohorts = {year: [r for r in rows if r["policy_year"] == year] for year in range(2021, 2025)}
    known = {year: [r for r in cohort if r["paid"] is not None] for year, cohort in cohorts.items()}
    results = []
    diagnostics = {}
    for year, cohort in cohorts.items():
        sample = known[year]
        if not sample or any(not r["proposal_date"] for r in sample):
            raise ValueError(f"The {year} cohort requires reported outcomes with valid proposal dates")
        diagnostics[year] = {
            "policy_year": year,
            "all_policies": len(cohort),
            "reported": len(sample),
            "unknown": len(cohort) - len(sample),
            "reported_pct": 100 * len(sample) / len(cohort),
            "observed_paid": sum(r["paid"] for r in sample),
            "reported_with_both_ibge_features": sum(all(r[k] is not None for k in ECONOMIC_FEATURES) for r in sample),
            "first_reported_proposal": min(r["proposal_date"] for r in sample),
            "last_reported_proposal": max(r["proposal_date"] for r in sample),
            "prior_min_unit_value_brl_per_tonne": None,
            "prior_max_unit_value_brl_per_tonne": None,
            "scored_with_unit_value": None,
            "outside_prior_unit_value_range": None,
        }

    for year in (2022, 2023, 2024):
        train, test = known[year - 1], known[year]
        if max(r["proposal_date"] for r in train) >= min(r["proposal_date"] for r in test):
            raise ValueError(f"Overlapping proposal dates in the {year} evaluation fold")
        train_y = np.array([r["paid"] for r in train])
        test_y = np.array([r["paid"] for r in test])
        # Measure price drift on observed economic values, before training-fold imputation.
        price = "municipal_unit_value_brl_per_tonne"
        prior_prices = [r[price] for r in train if r[price] is not None]
        test_prices = [r[price] for r in test if r[price] is not None]
        diagnostics[year]["scored_with_unit_value"] = len(test_prices)
        if prior_prices:
            low, high = min(prior_prices), max(prior_prices)
            diagnostics[year].update({
                "prior_min_unit_value_brl_per_tonne": low,
                "prior_max_unit_value_brl_per_tonne": high,
                "outside_prior_unit_value_range": sum(v < low or v > high for v in test_prices),
            })
        for model, features in MODEL_FEATURES.items():
            probabilities = fit_predict(train, train_y, test, features)
            results.append({
                "test_year": year, "model": model, "training_year": year - 1,
                "training_reported": len(train), "test_reported": len(test),
                "observed_frequency_pct": 100 * test_y.mean(),
                "predicted_frequency_pct": 100 * probabilities.mean(),
                **score_predictions(test_y, probabilities),
            })

    summary = []
    for model in MODEL_FEATURES:
        folds = [r for r in results if r["model"] == model]
        n = sum(r["test_reported"] for r in folds)
        summary.append({
            "model": model, "folds": len(folds), "test_reported": n,
            "observed_paid": sum(r["observed_paid"] for r in folds),
            "expected_paid": sum(r["expected_paid"] for r in folds),
            "mean_absolute_annual_count_error": np.mean([r["absolute_count_error"] for r in folds]),
            "pooled_brier_score": sum(r["test_reported"] * r["brier_score"] for r in folds) / n,
        })
    return results, summary, list(diagnostics.values())


def write_csv(path, rows):
    with NamedTemporaryFile("w", newline="", encoding="utf-8", dir=path.parent, delete=False) as f:
        temp = Path(f.name)
        writer = csv.DictWriter(f, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        for row in rows:
            writer.writerow({k: round(v, 8) if isinstance(v, float) else v for k, v in row.items()})
    temp.replace(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, default=ROOT / "data/derived/coffee.sqlite")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "results")
    args = parser.parse_args()
    with closing(sqlite3.connect(args.database.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        rows = db.execute("SELECT * FROM ml_payment_features ORDER BY policy_year, proposal_id").fetchall()
    results, summary, diagnostics = compare(rows)
    args.output_dir.mkdir(parents=True, exist_ok=True)
    write_csv(args.output_dir / "payment_frequency_ml_by_year.csv", results)
    write_csv(args.output_dir / "payment_frequency_ml_summary.csv", summary)
    write_csv(args.output_dir / "payment_frequency_ml_cohorts.csv", diagnostics)


if __name__ == "__main__":
    main()
