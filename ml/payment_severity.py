"""Backtest positive indemnity amounts for Brasilseg coffee policies in Minas Gerais."""

from contextlib import closing
import sqlite3
import warnings

import numpy as np
from sklearn.exceptions import ConvergenceWarning
from sklearn.impute import SimpleImputer
from sklearn.linear_model import GammaRegressor
from sklearn.metrics import mean_gamma_deviance
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import FunctionTransformer, StandardScaler

from ml.payment_frequency import ECONOMIC_FEATURES, POLICY_FEATURES, ROOT, positive_logs, predictors, write_csv


MODELS = {
    "previous_year_mean": (),
    "gamma_policy": POLICY_FEATURES,
    "gamma_policy_ibge": POLICY_FEATURES + ECONOMIC_FEATURES,
}


def amounts_brl(rows):
    return np.array([r["indemnity_cents"] for r in rows], dtype=float) / 100


def predict_severity(train, test, features):
    amounts = amounts_brl(train)
    mean = amounts.mean()
    if not features:
        return np.full(len(test), mean)

    model = make_pipeline(
        FunctionTransformer(positive_logs),
        SimpleImputer(strategy="median", keep_empty_features=True),
        StandardScaler(),
        GammaRegressor(alpha=1.0, max_iter=2000, tol=1e-9),
    )
    # Fit in units of one training-year mean, then convert the conditional means back to BRL.
    with warnings.catch_warnings():
        warnings.simplefilter("error", ConvergenceWarning)
        model.fit(predictors(train, features), amounts / mean)
    return model.predict(predictors(test, features)) * mean


def policy_scores(observed, predicted):
    error = predicted - observed
    return {
        "mae_brl": float(np.mean(np.abs(error))),
        "rmse_brl": float(np.sqrt(np.mean(error ** 2))),
        "mean_gamma_deviance": float(mean_gamma_deviance(observed, predicted)),
    }


def compare(rows):
    positive = [r for r in rows if r["indemnity_cents"] is not None and r["indemnity_cents"] > 0]
    cohorts = {year: [r for r in positive if r["policy_year"] == year] for year in range(2021, 2025)}
    for year, cohort in cohorts.items():
        if not cohort or any(not r["proposal_date"] for r in cohort):
            raise ValueError(f"Expected positive indemnities with proposal dates in {year}")
        if year > 2021 and max(r["proposal_date"] for r in cohorts[year - 1]) >= min(r["proposal_date"] for r in cohort):
            raise ValueError(f"Training and test proposal dates overlap in {year}")

    annual, summary = [], []
    for name, features in MODELS.items():
        actuals, forecasts, annual_errors = [], [], []
        for year in (2022, 2023, 2024):
            train, test = cohorts[year - 1], cohorts[year]
            observed = amounts_brl(test)
            predicted = predict_severity(train, test, features)
            total_error = float(predicted.sum() - observed.sum())
            annual.append({
                "test_year": year, "training_year": year - 1, "model": name,
                "training_positive": len(train), "test_positive": len(test),
                "observed_mean_brl": float(observed.mean()), "predicted_mean_brl": float(predicted.mean()),
                "observed_total_brl": float(observed.sum()), "predicted_total_brl": float(predicted.sum()),
                "total_error_brl": total_error, **policy_scores(observed, predicted),
            })
            actuals.append(observed)
            forecasts.append(predicted)
            annual_errors.append(abs(total_error))
        observed, predicted = np.concatenate(actuals), np.concatenate(forecasts)
        summary.append({
            "model": name, "from_year": 2022, "to_year": 2024, "test_positive": len(observed),
            **policy_scores(observed, predicted),
            "mean_absolute_annual_total_error_brl": float(np.mean(annual_errors)),
        })
    return sorted(annual, key=lambda r: r["test_year"]), summary


def main():
    database = ROOT / "data/derived/coffee.sqlite"
    sql = (ROOT / "sql/30_positive_payment_severity.sql").read_text(encoding="utf-8")
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        rows = db.execute(sql).fetchall()
    annual, summary = compare(rows)
    write_csv(ROOT / "results/payment_severity_by_year.csv", annual)
    write_csv(ROOT / "results/payment_severity_summary.csv", summary)


if __name__ == "__main__":
    main()
