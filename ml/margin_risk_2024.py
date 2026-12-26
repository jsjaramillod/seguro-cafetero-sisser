"""Conditional probability of missing the 5% margin on Brasilseg's 2024 MG coffee book."""

import csv
from contextlib import closing
from decimal import Decimal
import sqlite3

import numpy as np
from scipy.optimize import brentq
from scipy.special import betaln, logsumexp

from app.pricing_calculator import DATABASE
from ml.payment_frequency import ROOT, write_csv


RULES = ("original_first", "latest_first", "higher_amount")
SEED = 202405
DIRECT = 1_000_000
WEIGHTED = 250_000
SHARED_WEIGHTED = 1_000_000
BATCH = 10_000


def inputs(db, limits_file):
    """Validate the historical sample and all three SQL 33 budgets against the archived book."""
    db.executescript((ROOT / "data/demo.sql").read_text(encoding="utf-8"))
    history = np.array(db.execute((ROOT / "sql/34_margin_risk_inputs_2024.sql").read_text()).fetchall(),
                       dtype=np.int64)
    if history.ndim != 2 or history.shape[1] != 2:
        raise ValueError("Missing historical sample")
    for year, reported, paid, total in db.execute(
            "SELECT year, reported, positive_payments, payment_cents FROM annual_demo_cohorts WHERE year < 2024"):
        amounts = history[history[:, 0] == year, 1]
        if (len(amounts), (amounts > 0).sum(), amounts.sum()) != (reported, paid, total) or np.any(amounts < 0):
            raise ValueError(f"Historical amounts differ from the archived {year} cohort")
    previous = history[history[:, 0] == 2023, 1]
    frequency = (previous > 0).mean()
    severity = history[history[:, 1] > 0, 1]
    policies, premiums = db.execute(
        "SELECT policies, premium_cents FROM annual_demo_cohorts WHERE year = 2024").fetchone()
    with limits_file.open(encoding="utf-8", newline="") as stream:
        rows = list(csv.DictReader(stream))
    if sorted(r["rule"] for r in rows) != sorted(RULES):
        raise ValueError("Expected three distinct reconciliation rules")
    budgets = {}
    for row in rows:
        selected = Decimal(row["selected_brl"]) * 100
        available = Decimal(row["available_for_unresolved_brl"]) * 100
        if (int(row["policies"]) != policies or int(row["unresolved"]) != 760
                or int(row["positive_policies"]) + int(row["zero_policies"]) + 760 != policies
                or Decimal(row["net_premiums_brl"]) * 100 != premiums
                or tuple(Decimal(row[k]) for k in ("expenses_pct", "commissions_pct", "target_margin_pct"))
                != (15, 10, 5)
                or abs(float(row["pooled_mean_brl"]) - severity.mean() / 100) > 1e-7
                or available + selected != Decimal(premiums) * Decimal("0.70")
                or Decimal(row["claims_budget_brl"]) * 100 != available + selected):
            raise ValueError("SQL 33 limits must match the original portfolio and pricing assumptions")
        budgets[row["rule"]] = available
    if not budgets["original_first"] > budgets["latest_first"] > budgets["higher_amount"] > 0:
        raise ValueError("Check the order of the reconciled indemnity budgets")
    return int(rows[0]["unresolved"]), premiums, frequency, severity, budgets


def simulate_costs(rng, counts, amounts, weights=None):
    """Sum independent draws with replacement in centavos, including zero-count trials."""
    costs = np.empty(len(counts), dtype=np.int64)
    for start in range(0, len(counts), BATCH):
        group = counts[start:start + BATCH]
        ends = group.cumsum()
        draws = rng.choice(amounts, size=int(ends[-1]), p=weights)
        cumulative = np.empty(len(draws) + 1, dtype=np.int64)
        cumulative[0] = 0
        np.cumsum(draws, out=cumulative[1:])
        costs[start:start + len(group)] = np.diff(cumulative[ends], prepend=0)
    return costs


def direct(rng, n, p, rho, amounts, trials):
    """One set of ordinary simulations per scenario, paired across reconciliation rules."""
    if rho:
        k = 1 / rho - 1
        p = rng.beta(p * k, (1 - p) * k, size=trials)
    counts = rng.binomial(n, p, size=trials)
    return simulate_costs(rng, counts, amounts)


def independent_tail(rng, n, p, amounts, budget, trials):
    """Tilt the entire per-policy distribution, including the point mass at zero."""
    scale = float(amounts.max())
    support = np.r_[0.0, amounts / scale]
    log_mass = np.log(np.r_[1 - p, np.full(len(amounts), p / len(amounts))])

    def tilted(t):
        log_weights = log_mass + t * support
        log_m = logsumexp(log_weights)
        return np.exp(log_weights - log_m), log_m

    # Center the proposal at the spending limit. The support is scaled to [0, 1].
    t = brentq(lambda x: n * (tilted(x)[0] @ support) - float(budget) / scale, -64, 64)
    mass, log_m = tilted(t)
    counts = rng.binomial(n, mass[1:].sum(), size=trials)
    costs = simulate_costs(rng, counts, amounts, mass[1:] / mass[1:].sum())
    # A cent above the floored limit fails. Equality passes, including in the lower tail.
    breach = t >= 0
    event = (costs > int(budget)) == breach
    weighted = np.zeros(trials)
    weighted[event] = np.exp(n * log_m - t * (costs[event] / scale))
    return breach, weighted


def shared_tail(rng, n, p, rho, amounts, trials):
    """Oversample adverse common rates, retaining the original conditional count and amount laws."""
    k = 1 / rho - 1
    rates = rng.beta(2, 10, size=trials)
    counts = rng.binomial(n, rates)
    # Integrate out the common rate. The binomial coefficient cancels in this
    # ratio of target and proposal beta-binomial probabilities for each count.
    a, b = p * k, (1 - p) * k
    j = np.arange(n + 1)
    log_ratio = betaln(j + a, n - j + b) - betaln(a, b) - betaln(j + 2, n - j + 10) + betaln(2, 10)
    return simulate_costs(rng, counts, amounts), np.exp(log_ratio[counts])


def risk_interval(breach, weighted):
    """Approximate 95% Monte Carlo interval for the weighted mean, preserving tiny complements."""
    estimate = weighted.mean()
    se = weighted.std(ddof=1) / np.sqrt(len(weighted))
    if not 0 < estimate < 1 or not 0 < se < estimate / 10:
        raise ValueError("Insufficient precision in the importance sample")
    low, high = max(0, estimate - 1.96 * se), min(1, estimate + 1.96 * se)
    # CSV writer normally rounds floats to eight places. Keep rare events in significant digits.
    tail, lower, upper = [Decimal(format(x * 100, ".8g")) for x in (estimate, low, high)]
    if not breach:
        return 100 - tail, 100 - upper, 100 - lower
    return tail, lower, upper


def direct_scenarios(n, frequency, amounts):
    """Replay the ordinary cost paths in the same order for margin and capital calculations."""
    scenarios = (("reference", frequency, 0.0), ("shared_rate", frequency, 0.01),
                 ("stress_15pct", 0.15, 0.0), ("stress_30pct", 0.30, 0.0))
    for index, (scenario, p, rho) in enumerate(scenarios):
        streams = np.random.SeedSequence([SEED, index]).spawn(4)
        costs = direct(np.random.default_rng(streams[0]), n, p, rho, amounts, DIRECT)
        mean_cost = n * p * amounts.mean()
        count_var = n * p * (1 - p) * (1 + (n - 1) * rho)
        sd_cost = np.sqrt(n * p * amounts.var() + count_var * amounts.mean() ** 2)
        if abs(costs.mean() - mean_cost) > 6 * sd_cost / np.sqrt(DIRECT):
            raise ValueError("Mean simulated cost differs from the compound model expectation")
        yield scenario, p, rho, costs, mean_cost, sd_cost, streams[1:]


def run(n, premiums, frequency, amounts, budgets):
    summary, checks = [], []
    for scenario, p, rho, costs, mean_cost, sd_cost, streams in direct_scenarios(n, frequency, amounts):
        if rho:
            shared_costs, weights = shared_tail(
                np.random.default_rng(streams[0]), n, p, rho, amounts, SHARED_WEIGHTED)

        quantiles = np.quantile(costs, [0.95, 0.5, 0.05])
        for rule, stream in zip(RULES, streams):
            budget = budgets[rule]
            if rho:
                breach, weighted = True, weights * (shared_costs > int(budget))
            else:
                breach, weighted = independent_tail(np.random.default_rng(stream), n, p, amounts, budget, WEIGHTED)
            risk, lower, upper = risk_interval(breach, weighted)
            hits = int((costs > int(budget)).sum())
            se = weighted.std(ddof=1) / np.sqrt(len(weighted))
            # Compare estimators on the smaller tail, avoiding cancellation close to 100%.
            tail_hits = hits if breach else DIRECT - hits
            sampling_sd = np.sqrt(se ** 2 + weighted.mean() * (1 - weighted.mean()) / DIRECT)
            if abs(tail_hits / DIRECT - weighted.mean()) > 6 * sampling_sd + 1 / DIRECT:
                raise ValueError(f"Direct and weighted estimates disagree for {scenario} / {rule}")
            margins = 5 + 100 * (float(budget) - quantiles) / premiums
            key = dict(scenario=scenario, rule=rule)
            summary.append(dict(
                **key, unresolved=n, payment_frequency_pct=100 * p, payment_correlation_pct=100 * rho,
                available_for_unresolved_brl=budget / 100, target_margin_pct=5,
                probability_below_target_pct=risk, mc_95_low_pct=lower, mc_95_high_pct=upper,
                expected_margin_pct=5 + 100 * (float(budget) - mean_cost) / premiums,
                margin_p05_pct=margins[0], margin_median_pct=margins[1], margin_p95_pct=margins[2],
            ))
            checks.append(dict(
                **key, seed=SEED, severity_observations=len(amounts), severity_mean_brl=amounts.mean() / 100,
                direct_trials=DIRECT, direct_breaches=hits, theoretical_mean_cost_brl=mean_cost / 100,
                direct_mean_cost_brl=costs.mean() / 100, theoretical_sd_cost_brl=sd_cost / 100,
                direct_sd_cost_brl=costs.std(ddof=1) / 100, weighted_trials=len(weighted),
                sampled_tail="below_target" if breach else "meets_target",
                weighted_tail_probability=format(weighted.mean(), ".10g"),
                weighted_tail_standard_error=format(se, ".10g"),
            ))
    return summary, checks


def main():
    results = ROOT / "results"
    with closing(sqlite3.connect(DATABASE.as_uri() + "?mode=ro", uri=True)) as db:
        args = inputs(db, results / "reconciled_margin_limits_2024.csv")
    summary, checks = run(*args)
    write_csv(results / "margin_risk_2024.csv", summary)
    write_csv(results / "margin_risk_checks_2024.csv", checks)


if __name__ == "__main__":
    main()
