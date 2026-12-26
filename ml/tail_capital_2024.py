"""Measure aggregate claim tails and 2024 funding gaps on the original Brasilseg MG portfolio."""

from contextlib import closing
import csv
from decimal import Decimal, ROUND_HALF_UP
import sqlite3

import numpy as np

from app.pricing_calculator import DATABASE
from ml.margin_risk_2024 import RULES, SEED, direct_scenarios, inputs
from ml.payment_frequency import ROOT, write_csv


LEVELS = (95, 99)
BATCHES = 50
TARGET = Decimal("0.70")
BREAK_EVEN = Decimal("0.75")


def money(cents):
    """Convert to BRL only after calculating the risk measure or funding gap."""
    return (cents / Decimal(100)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def empirical_tail(ranked, level):
    """Inverse empirical CDF and upper tail of a sorted, equally weighted centavo sample."""
    rank, remainder = divmod(len(ranked) * level, 100)
    if remainder or not 0 < rank < len(ranked):
        raise ValueError("Use a sample with a positive whole number of paths on both sides")
    # Take exactly the worst (100 - level)% of paths, even when the VaR is tied.
    tail = ranked[rank:]
    return Decimal(int(ranked[rank - 1])), Decimal(int(tail.sum())) / len(tail), tail


def batch_errors(sorted_batches, level):
    """Approximate standard errors of full-sample VaR and TVaR from disjoint batches."""
    rank = sorted_batches.shape[1] * level // 100
    var = sorted_batches[:, rank - 1]
    tvar = sorted_batches[:, rank:].mean(axis=1)
    return [round(v.std(ddof=1) / np.sqrt(len(v)) / 100, 2) for v in (var, tvar)]


def mean_tail_gap(tail, available):
    """Average of positive shortfalls across the entire tail, including zero shortfalls."""
    excess = tail[tail > int(available)]
    return (Decimal(int(excess.sum())) - len(excess) * available) / len(tail)


def capital(premium, available, mean, var, tvar, tail):
    """All inputs are centavos. The selected cost stays fixed in every simulated path."""
    target_budget = TARGET * premium
    loss_budget = BREAK_EVEN * premium
    selected = target_budget - available
    if not 0 <= selected <= target_budget:
        raise ValueError("Expected a positive claim allowance under the 2024 reconciliation")
    return dict(
        selected_indemnities_brl=money(selected),
        expected_indemnities_brl=money(selected + mean),
        var_indemnities_brl=money(selected + var),
        tvar_indemnities_brl=money(selected + tvar),
        var_above_expected_brl=money(var - mean),
        tvar_above_expected_brl=money(tvar - mean),
        break_even_budget_brl=loss_budget / 100,
        target_budget_brl=target_budget / 100,
        var_break_even_gap_brl=money(max(0, selected + var - loss_budget)),
        tvar_break_even_gap_brl=money(max(0, selected + tvar - loss_budget)),
        var_target_gap_brl=money(max(0, var - available)),
        tvar_target_gap_brl=money(max(0, tvar - available)),
        tail_mean_break_even_shortfall_brl=money(mean_tail_gap(tail, loss_budget - selected)),
        tail_mean_target_shortfall_brl=money(mean_tail_gap(tail, available)),
    )


def check_replay(checks, scenario, costs, budgets):
    """Prevent mixing a new simulation with results from a different margin study."""
    for rule in RULES:
        previous = checks[scenario, rule]
        hits = int((costs > int(budgets[rule])).sum())
        if (int(previous["seed"]) != SEED or int(previous["direct_trials"]) != len(costs)
                or int(previous["direct_breaches"]) != hits
                or abs(float(previous["direct_mean_cost_brl"]) - costs.mean() / 100) > 1e-6):
            raise ValueError(f"Direct simulation differs from the margin study for {scenario} / {rule}")


def run(n, premium, frequency, amounts, budgets, checks):
    summaries, portfolios = [], []
    for scenario, p, rho, costs, mean_cost, _, _ in direct_scenarios(n, frequency, amounts):
        check_replay(checks, scenario, costs, budgets)
        mean = Decimal(str(mean_cost))
        batches = np.sort(costs.reshape(BATCHES, -1), axis=1)
        ranked = np.sort(costs)
        for level in LEVELS:
            var, tvar, tail = empirical_tail(ranked, level)
            var_se, tvar_se = batch_errors(batches, level)
            key = dict(scenario=scenario, confidence_pct=level)
            summaries.append(dict(
                **key, payment_frequency_pct=100 * p, payment_correlation_pct=100 * rho,
                unresolved=n, seed=SEED, direct_trials=len(costs), tail_paths=len(tail),
                expected_unresolved_brl=mean / 100, var_unresolved_brl=var / 100,
                tvar_unresolved_brl=tvar / 100, batches=BATCHES,
                var_mc_se_brl=var_se, tvar_mc_se_brl=tvar_se,
            ))
            for rule in RULES:
                portfolios.append(dict(**key, rule=rule, **capital(premium, budgets[rule], mean, var, tvar, tail)))
    return summaries, portfolios


def main():
    results = ROOT / "results"
    with closing(sqlite3.connect(DATABASE.as_uri() + "?mode=ro", uri=True)) as db:
        data = inputs(db, results / "reconciled_margin_limits_2024.csv")
    with (results / "margin_risk_checks_2024.csv").open(encoding="utf-8", newline="") as stream:
        checks = {(r["scenario"], r["rule"]): r for r in csv.DictReader(stream)}
    summaries, portfolios = run(*data, checks)
    write_csv(results / "unresolved_tails_2024.csv", summaries)
    write_csv(results / "tail_capital_2024.csv", portfolios)


if __name__ == "__main__":
    main()
