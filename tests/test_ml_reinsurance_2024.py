"""Validate the aggregate treaty, cost accounting and the public comparison."""

import csv
from decimal import Decimal as D
import json
from pathlib import Path
import unittest

from portfolio import refresh_reinsurance as explorer


def read(name):
    with (Path(__file__).resolve().parents[1] / "results" / name).open(encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


class StopLoss(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import numpy
            from ml import reinsurance_2024
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "scipy", "sklearn"}:
                raise unittest.SkipTest("Install the ML requirements to run simulation tests") from exc
            raise
        cls.np, cls.model = numpy, reinsurance_2024

    def test_retention_exhaustion_and_payout_above_the_limit(self):
        gross = self.np.array([0, 3999, 4000, 4001, 5000, 6000, 6500])
        paid = self.model.recoveries(gross, 4000, 2000)
        self.assertEqual(paid.tolist(), [0, 0, 0, 1, 1000, 2000, 2000])
        self.assertEqual((gross - paid).tolist(), [0, 3999, 4000, 4000, 4000, 4000, 4500])
        with self.assertRaises(ValueError):
            self.model.recoveries(gross, 4000, -1)

    def test_post_treaty_ties_and_fixed_premium(self):
        # At 95%, the top five retained claims are four 40s and one 60.
        gross = self.np.array([3000] * 95 + [4500, 5000, 5500, 6000, 8000])
        rows = list(self.model.evaluate(gross, D("3140"), 10000, 4000, 2000))
        self.assertEqual([r["confidence_pct"] for r in rows], [95, 99])
        a, b = rows
        self.assertEqual((a["triggered_paths"], a["exhausted_paths"]), (5, 2))
        self.assertEqual((a["retained_tvar_brl"], a["all_in_tvar_brl"]), (44, 45))
        self.assertEqual((b["retained_tvar_brl"], b["all_in_tvar_brl"]), (60, 61))
        self.assertEqual(b["expected_recovery_brl"], D("0.70"))
        self.assertEqual(b["capital_released_brl"], D("19.30"))
        self.assertEqual(b["max_premium_at_target_brl"], 10)

    def test_premium_moves_tail_cost_but_cancels_from_unexpected_cost(self):
        gross = self.np.array([6000] * 100)
        a, b = [list(self.model.evaluate(gross, D(6000), 10000, 4000, 2000, pct))[1]
                for pct in (5, 10)]
        self.assertEqual(b["all_in_tvar_brl"] - a["all_in_tvar_brl"], 1)
        self.assertEqual(a["expected_margin_pct"] - b["expected_margin_pct"], 1)
        self.assertEqual(a["capital_released_brl"], 0)
        self.assertEqual(a["net_capital_brl"], b["net_capital_brl"])

    def test_equality_passes_and_an_infeasible_budget_has_no_price(self):
        costs = self.np.array([7000] * 99 + [9000])
        a, b = self.model.evaluate(costs, D(7020), 10000, 7000, 1000, 0)
        self.assertEqual(a["below_target_paths"], 1)
        self.assertEqual(a["tvar_target_gap_brl"], 2)
        self.assertIsNone(b["max_premium_at_target_brl"])


class PublishedReinsurance(unittest.TestCase):
    def test_reproduce_cost_and_capital_from_aggregate_csv(self):
        archive = {(r["scenario"], r["rule"], r["confidence_pct"]): r for r in read("tail_capital_2024.csv")}
        rows = read("reinsurance_2024.csv")
        self.assertEqual(len(rows), 168)
        layers = {(a * 10**6, u * 10**6) for a in (40, 45, 50) for u in (10, 20)} | {(0, 0)}
        seen = set()
        for row in rows:
            key = row["scenario"], row["rule"], row["confidence_pct"]
            base = archive[key]
            layer = int(row["attachment_brl"]), int(row["limit_brl"])
            seen.add((key, layer))
            fee = D(row["ceded_premium_brl"])
            self.assertEqual(fee, D(layer[1]) * D("0.05"))
            self.assertEqual(row["gross_tvar_brl"], base["tvar_indemnities_brl"])
            self.assertEqual(row["gross_capital_brl"], base["tvar_above_expected_brl"])
            self.assertTrue(0 <= int(row["exhausted_paths"]) <= int(row["triggered_paths"]) <= 1_000_000)
            gross, cost = D(row["gross_tvar_brl"]), D(row["all_in_tvar_brl"])
            self.assertEqual(cost, D(row["retained_tvar_brl"]) + fee)
            self.assertGreaterEqual(cost, D(row["all_in_var_brl"]))
            self.assertTrue(0 <= D(row["expected_recovery_brl"]) <= layer[1])
            self.assertTrue(0 <= D(row["capital_released_brl"]) <= D(row["gross_capital_brl"]))
            self.assertAlmostEqual(gross - cost, D(row["tvar_saving_brl"]), delta=D(".01"))
            self.assertAlmostEqual(gross - cost, D(row["capital_released_brl"]) +
                                   D(row["expected_profit_change_brl"]), delta=D(".02"))
            for gap, budget in (("loss", "break_even"), ("target", "target")):
                expected = max(D(0), cost - D(base[budget + "_budget_brl"]))
                self.assertAlmostEqual(D(row["tvar_" + gap + "_gap_brl"]), expected, delta=D(".01"))
            if layer == (0, 0):
                self.assertEqual(cost, gross)
                self.assertEqual(row["tvar_target_gap_brl"], base["tvar_target_gap_brl"])
                self.assertEqual(row["expected_all_in_cost_brl"], base["expected_indemnities_brl"])
        self.assertEqual(seen, {(k, l) for k in archive for l in layers})

    def test_offline_comparison_matches_all_public_aggregates(self):
        payload = explorer.PAGE.read_text(encoding="utf-8").split(explorer.MARKER)[1].split("</script>")[0]
        cases = json.loads(payload)
        self.assertEqual(cases, explorer.data())
        orders = {tuple(tuple(row[:3]) for row in group["contracts"]) for group in cases["cases"].values()}
        self.assertEqual(len(orders), 1)
        self.assertEqual(next(iter(orders))[0], (0, 0, 0))
