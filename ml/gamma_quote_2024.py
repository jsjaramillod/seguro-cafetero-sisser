"""Apply the 2023 payment frequency and policy Gamma severity to 2024 dash policies."""

from contextlib import closing
from math import fsum, isclose
import sqlite3

import numpy as np

from app.pricing_calculator import BASELINE, QUOTE_SQL
from ml.payment_frequency import POLICY_FEATURES, ROOT, predictors, write_csv
from ml.payment_severity import predict_severity


def model_diagnostics(train, dashes, severity):
    training = predictors(train, POLICY_FEATURES)
    scoring = predictors(dashes, POLICY_FEATURES)
    valid = np.isfinite(scoring) & (scoring > 0)
    outside = np.zeros(len(dashes), dtype=bool)
    result = {"training_positive_policies": len(train), "dash_policies": len(dashes),
              "dashes_with_complete_inputs": int(valid.all(axis=1).sum())}
    for j, feature in enumerate(POLICY_FEATURES):
        column = training[:, j]
        available = column[np.isfinite(column) & (column > 0)]
        if available.size:
            low, high = float(available.min()), float(available.max())
            beyond = valid[:, j] & ((scoring[:, j] < low) | (scoring[:, j] > high))
            outside |= beyond
            result.update({f"train_min_{feature}": low, f"train_max_{feature}": high,
                           f"dashes_outside_{feature}": int(beyond.sum())})
    result["dashes_outside_any_observed_range"] = int(outside.sum())
    result["dashes_predicted_severity_above_sum_insured"] = sum(
        float(amount) > row["sum_insured_cents"] / 100 for row, amount in zip(dashes, severity)
    )
    return result


def calculate(db):
    sql = (ROOT / "sql/31_gamma_quote_2024.sql").read_text(encoding="utf-8")
    rows = db.execute(sql).fetchall()
    prior_reported = [r for r in rows if r["policy_year"] == 2023 and r["indemnity_cents"] is not None]
    train = [r for r in prior_reported if r["indemnity_cents"] > 0]
    current = [r for r in rows if r["policy_year"] == 2024]
    dashes = [r for r in current if r["original_indemnity"] == "-"]
    reported = [r for r in current if r["indemnity_cents"] is not None]
    if (not train or not dashes or any(r["indemnity_cents"] is not None for r in dashes)
            or len(dashes) + len(reported) != len(current)):
        raise ValueError("Expected positive training payments and a current cohort of reported amounts and literal dashes")
    if any(r["feature_key"] is None or not r["proposal_date"] for r in train + dashes):
        raise ValueError("Missing feature row or proposal date for a training or scoring policy")
    if max(r["proposal_date"] for r in train) >= min(r["proposal_date"] for r in dashes):
        raise ValueError("Training and scoring proposal dates overlap")

    probability = len(train) / len(prior_reported)
    known = sum(r["indemnity_cents"] for r in reported) / 100
    quote_sql = QUOTE_SQL.read_text(encoding="utf-8")
    baseline = db.execute(quote_sql, BASELINE).fetchone()
    if baseline is None or baseline["status"] != "OK":
        raise ValueError("Pricing calculator reference is unavailable")
    if (baseline["policies"] != len(current) or baseline["missing_amounts"] != len(dashes)
            or not isclose(known, baseline["known_payments_brl"], rel_tol=0, abs_tol=1e-6)
            or not isclose(100 * probability, baseline["missing_payment_frequency_pct"], rel_tol=1e-12)):
        raise ValueError("Cohort inputs do not reconcile to the pricing calculator")

    gamma = predict_severity(train, dashes, POLICY_FEATURES)
    policy_rows = [
        {"proposal_id": row["proposal_id"], "payment_probability": probability,
         "conditional_positive_payment_brl": float(amount), "expected_indemnity_brl": probability * float(amount)}
        for row, amount in zip(dashes, gamma)
    ]
    expected_paid = len(dashes) * probability
    ref_mean = baseline["mean_payment_brl"]
    prior_mean = sum(r["indemnity_cents"] for r in train) / (100 * len(train))
    ref_total = known + expected_paid * ref_mean
    scenarios = []
    for name, mean, dash_cost in (
        ("calculator_reference", ref_mean, expected_paid * ref_mean),
        ("prior_year_mean", prior_mean, expected_paid * prior_mean),
        ("policy_gamma", float(gamma.mean()), fsum(r["expected_indemnity_brl"] for r in policy_rows)),
    ):
        total = known + dash_cost
        pure = total / len(current)
        quote = db.execute(quote_sql, {**BASELINE, "mean_payment_brl": mean}).fetchone()
        if (quote["status"] != "OK" or abs(quote["pure_premium_brl"] - pure) > 0.00500001
                or abs(quote["expected_indemnities_brl"] - total) > 0.00500001):
            raise ValueError(f"{name} does not reconcile to the calculator at quote precision")
        scenarios.append({
            "scenario": name, "portfolio_policies": len(current), "reported_2024": len(reported),
            "dash_policies": len(dashes), "reported_2023": len(prior_reported), "paid_2023": len(train),
            "payment_probability": probability, "expected_paid_dashes": expected_paid,
            "mean_positive_payment_brl": mean, "recorded_indemnities_brl": known,
            "expected_dash_indemnities_brl": dash_cost, "expected_portfolio_indemnities_brl": total,
            "pure_premium_brl": quote["pure_premium_brl"],
            "indemnity_change_vs_reference_brl": total - ref_total,
            "pure_premium_change_vs_reference_brl": (total - ref_total) / len(current),
            "change_vs_reference_pct": 100 * (total - ref_total) / ref_total,
        })
    return scenarios, model_diagnostics(train, dashes, gamma), policy_rows


def main():
    database = ROOT / "data/derived/coffee.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        db.row_factory = sqlite3.Row
        scenarios, diagnostics, policies = calculate(db)
    write_csv(ROOT / "results/gamma_quote_2024.csv", scenarios)
    write_csv(ROOT / "results/gamma_quote_2024_diagnostics.csv", [diagnostics])
    write_csv(database.parent / "gamma_quote_2024_dash_predictions.csv", policies)


if __name__ == "__main__":
    main()
