"""Test aggregate stop-loss protection on the 2024 Brasilseg coffee portfolio."""

import csv
import sqlite3
from contextlib import closing
from decimal import Decimal

import numpy as np

from app.pricing_calculator import DATABASE
from ml.margin_risk_2024 import RULES, direct_scenarios, inputs
from ml.payment_frequency import ROOT, write_csv
from ml.tail_capital_2024 import BREAK_EVEN, LEVELS, TARGET, check_replay, empirical_tail, money


MILLION_BRL = 100_000_000  # centavos
LAYERS = [(0, 0)] + [(a * MILLION_BRL, u * MILLION_BRL) for a in (40, 45, 50) for u in (10, 20)]
RATE_PCT = 5  # illustrative cost as a share of the limit, held fixed across scenarios


def recoveries(gross, attachment, limit):
    """One limit per policy-year cohort, applied to total indemnities once."""
    if attachment < 0 or limit < 0:
        raise ValueError("Attachment and limit must be nonnegative")
    return np.clip(gross - attachment, 0, limit)


def evaluate(ranked, gross_mean, premium, attachment, limit, rate_pct=RATE_PCT):
    """Price a layer on sorted aggregate paths and report both confidence levels."""
    if rate_pct < 0:
        raise ValueError("The rate on line cannot be negative")
    paid = recoveries(ranked, attachment, limit)
    # Limited stop-loss leaves the retained cost nondecreasing, with ties on the layer.
    retained = ranked - paid
    fee = Decimal(limit) * Decimal(str(rate_pct)) / 100
    recovery = Decimal(int(paid.sum())) / len(paid)
    mean_cost = gross_mean - recovery + fee
    target = TARGET * premium
    loss_budget = BREAK_EVEN * premium
    common = dict(
        attachment_brl=attachment // 100, limit_brl=limit // 100,
        rate_on_line_pct=rate_pct if limit else 0, ceded_premium_brl=money(fee),
        direct_paths=len(ranked), triggered_paths=int(np.count_nonzero(paid)),
        exhausted_paths=int(np.count_nonzero(paid == limit)) if limit else 0,
        expected_recovery_brl=money(recovery), expected_profit_change_brl=money(recovery - fee),
        expected_all_in_cost_brl=money(mean_cost),
        expected_margin_pct=round(100 * (loss_budget - mean_cost) / premium, 6),
        below_target_paths=int(np.count_nonzero(retained > int(target - fee))),
    )
    for level in LEVELS:
        gross_var, gross_tvar, _ = empirical_tail(ranked, level)
        net_var, net_tvar, _ = empirical_tail(retained, level)
        all_in = net_tvar + fee
        gross_capital = gross_tvar - gross_mean
        net_capital = all_in - mean_cost
        yield dict(
            confidence_pct=level, **common,
            gross_var_brl=money(gross_var), all_in_var_brl=money(net_var + fee),
            gross_tvar_brl=money(gross_tvar), retained_tvar_brl=money(net_tvar),
            all_in_tvar_brl=money(all_in), tvar_saving_brl=money(gross_tvar - all_in),
            gross_capital_brl=money(gross_capital), net_capital_brl=money(net_capital),
            capital_released_brl=money(gross_capital - net_capital),
            tvar_loss_gap_brl=money(max(0, all_in - loss_budget)),
            tvar_target_gap_brl=money(max(0, all_in - target)),
            tvar_neutral_premium_brl=money(gross_tvar - net_tvar),
            # Blank if even a zero price would leave the budget short.
            max_premium_at_target_brl=money(target - net_tvar) if limit and net_tvar <= target else None,
        )


def run(n, premium, frequency, amounts, budgets, checks, previous):
    rows = []
    for scenario, _, _, costs, mean_cost, _, _ in direct_scenarios(n, frequency, amounts):
        check_replay(checks, scenario, costs, budgets)
        costs.sort()
        for rule in RULES:
            selected = TARGET * premium - budgets[rule]
            if selected != int(selected):
                raise ValueError("Selected amounts must be in whole centavos")
            gross = costs + int(selected)
            gross_mean = selected + Decimal(str(mean_cost))
            for attachment, limit in LAYERS:
                for row in evaluate(gross, gross_mean, premium, attachment, limit):
                    base = previous[scenario, rule, row["confidence_pct"]]
                    if (row["gross_var_brl"] != Decimal(base["var_indemnities_brl"])
                            or row["gross_tvar_brl"] != Decimal(base["tvar_indemnities_brl"])
                            or row["gross_capital_brl"] != Decimal(base["tvar_above_expected_brl"])):
                        raise ValueError("Gross results must reproduce the pre-reinsurance study")
                    rows.append(dict(scenario=scenario, rule=rule, **row))
    return rows


def main():
    results = ROOT / "results"
    with closing(sqlite3.connect(DATABASE.as_uri() + "?mode=ro", uri=True)) as db:
        data = inputs(db, results / "reconciled_margin_limits_2024.csv")
    with (results / "margin_risk_checks_2024.csv").open(encoding="utf-8", newline="") as f:
        checks = {(r["scenario"], r["rule"]): r for r in csv.DictReader(f)}
    with (results / "tail_capital_2024.csv").open(encoding="utf-8", newline="") as f:
        previous = {(r["scenario"], r["rule"], int(r["confidence_pct"])): r for r in csv.DictReader(f)}
    write_csv(results / "reinsurance_2024.csv", run(*data, checks, previous))


if __name__ == "__main__":
    main()
