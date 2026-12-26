"""Check empirical tails, funding definitions and all 24 public portfolio comparisons."""

import csv
from decimal import Decimal as D, ROUND_HALF_UP
from pathlib import Path
import unittest


RESULTS = Path(__file__).resolve().parents[1] / "results"


def read(name):
    with (RESULTS / name).open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def cents(amount):
    return amount.quantize(D("0.01"), rounding=ROUND_HALF_UP)


class TailMeasures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy
            from ml import tail_capital_2024
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "scipy", "sklearn"}:
                raise unittest.SkipTest("Install ml/requirements.txt for simulation tests") from exc
            raise
        cls.np = numpy
        cls.model = tail_capital_2024

    def test_exact_tail_size_with_ties_at_var(self):
        losses = self.np.array([0] * 93 + [10] * 5 + [25, 40])
        var, tvar, tail = self.model.empirical_tail(losses, 95)
        self.assertEqual((var, tvar), (10, 19))
        self.assertEqual(tail.tolist(), [10, 10, 10, 25, 40])
        var, tvar, tail = self.model.empirical_tail(losses, 99)
        self.assertEqual((var, tvar, len(tail)), (25, 40, 1))

    def test_fractional_tail_size_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "whole number"):
            self.model.empirical_tail(self.np.arange(99), 99)

    def test_positive_shortfall_is_floored_per_path(self):
        # BRL 60 recognized plus tail outcomes of BRL 3 and BRL 17.
        # TVaR exactly uses the BRL 70 target budget. The second path exceeds both budgets.
        tail = self.np.array([300, 1700])
        row = self.model.capital(10000, D(1000), D(150), D(300), D(1000), tail)
        self.assertEqual(row["tvar_indemnities_brl"], 70)
        self.assertEqual(row["tvar_target_gap_brl"], 0)
        self.assertEqual(row["tail_mean_target_shortfall_brl"], D("3.50"))
        self.assertEqual(row["tail_mean_break_even_shortfall_brl"], 1)

    def test_measuring_loss_and_measuring_margin_produce_distinct_gaps(self):
        tail = self.np.array([1700, 1900])
        row = self.model.capital(10000, D(1000), D(700), D(1400), D(1800), tail)
        self.assertEqual(row["var_break_even_gap_brl"], 0)
        self.assertEqual(row["var_target_gap_brl"], 4)
        self.assertEqual(row["tvar_break_even_gap_brl"], 3)
        self.assertEqual(row["tvar_target_gap_brl"], 8)
        self.assertEqual(row["tvar_above_expected_brl"], 11)

    def test_changing_reconciliation_shifts_cost_and_leaves_unexpected_cost_fixed(self):
        rows = [self.model.capital(10000, D(b), D(100), D(500), D(700), self.np.array([700]))
                for b in (800, 400)]
        for measure in ("var", "tvar"):
            self.assertEqual(rows[1][measure + "_indemnities_brl"] - rows[0][measure + "_indemnities_brl"], 4)
            self.assertEqual(rows[1][measure + "_above_expected_brl"], rows[0][measure + "_above_expected_brl"])


class PublishedTailCapital(unittest.TestCase):
    def test_rebuild_funding_gaps_from_public_aggregates(self):
        limits = {r["rule"]: r for r in read("reconciled_margin_limits_2024.csv")}
        tails = {(r["scenario"], r["confidence_pct"]): r for r in read("unresolved_tails_2024.csv")}
        rows = read("tail_capital_2024.csv")
        self.assertEqual(len(tails), 8)
        self.assertEqual(len(rows), 24)
        self.assertEqual({(r["scenario"], r["confidence_pct"], r["rule"]) for r in rows},
                         {(s, level, rule) for s, level in tails for rule in limits})
        for r in rows:
            base = limits[r["rule"]]
            t = tails[r["scenario"], r["confidence_pct"]]
            self.assertEqual(int(t["tail_paths"]), {"95": 50000, "99": 10000}[r["confidence_pct"]])
            self.assertEqual(int(t["direct_trials"]), 1_000_000)
            fixed = D(base["selected_brl"])
            premium = D(base["net_premiums_brl"])
            mean = D(t["expected_unresolved_brl"])
            self.assertEqual(D(r["expected_indemnities_brl"]), cents(fixed + mean))
            for metric in ("var", "tvar"):
                cost = D(t[metric + "_unresolved_brl"])
                self.assertEqual(D(r[metric + "_indemnities_brl"]), cents(fixed + cost))
                self.assertEqual(D(r[metric + "_above_expected_brl"]), cents(cost - mean))
                for basis, fraction in (("target", "0.70"), ("break_even", "0.75")):
                    budget = premium * D(fraction)
                    gap = max(D(0), fixed + cost - budget)
                    self.assertEqual(D(r[basis + "_budget_brl"]), budget)
                    self.assertEqual(D(r[f"{metric}_{basis}_gap_brl"]), cents(gap))
                    if metric == "tvar":
                        self.assertGreaterEqual(D(r[f"tail_mean_{basis}_shortfall_brl"]), cents(gap))
            self.assertGreaterEqual(D(r["tvar_indemnities_brl"]), D(r["var_indemnities_brl"]))

    def test_tail_costs_increase_at_higher_confidence(self):
        tails = read("unresolved_tails_2024.csv")
        for scenario in ("reference", "shared_rate", "stress_15pct", "stress_30pct"):
            rows = {r["confidence_pct"]: r for r in tails if r["scenario"] == scenario}
            for field in ("var_unresolved_brl", "tvar_unresolved_brl"):
                self.assertGreater(D(rows["99"][field]), D(rows["95"][field]))
