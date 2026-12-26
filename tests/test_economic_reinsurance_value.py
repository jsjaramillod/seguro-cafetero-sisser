"""Verify the bid limits, value rankings and optional tail-margin constraint."""

from decimal import Decimal as D, ROUND_FLOOR
from itertools import groupby
from operator import itemgetter
import unittest

from app import reinsurance_value as model


def option(name, quote, recovery, capital, base=10000, retained=5000, budget=10000):
    # Monetary inputs are in centavos.
    return ("case", "latest", 99, name, quote, recovery, capital, base, retained, budget)


def case(*options, cost=10):
    return {r["cover"]: r for r in model.evaluate(options) if r["cost_of_capital_pct"] == cost}


class Bidding(unittest.TestCase):
    def test_raroc_can_increase_while_value_falls(self):
        r = case(option("none", 0, 0, 5000), option("layer", 1000, 200, 1000))
        self.assertEqual(r["none"]["value_rank"], 1)
        self.assertEqual(r["layer"]["raroc_rank"], 1)
        self.assertEqual(r["layer"]["gain_vs_no_cover_brl"], -4)
        self.assertEqual(r["layer"]["ceiling_vs_no_cover_brl"], 6)
        self.assertEqual(r["layer"]["switch_vs_no_cover_pct"], 20)
        self.assertEqual(r["layer"]["ceiling_for_raroc_hurdle_brl"], 101)

    def test_competing_bid_and_ineligible_rival(self):
        r = case(option("none", 0, 0, 5000), option("A", 500, 900, 1000),
                 option("B", 100, 300, 2000, retained=10000))
        self.assertEqual(r["A"]["ceiling_vs_no_cover_brl"], 13)
        self.assertEqual(r["A"]["max_bid_brl"], 8)
        self.assertEqual(r["A"]["max_bid_with_margin_brl"], 13)
        self.assertEqual(r["B"]["meets_tvar_margin"], 0)
        self.assertIsNone(r["B"]["max_bid_brl"])

    def test_no_viable_quote_and_no_margin_feasible_choice(self):
        r = case(option("none", 0, 0, 1000, base=-100, budget=4000),
                 option("A", 10, 20, 100, base=-100, budget=4000))
        self.assertEqual(r["A"]["value_rank"], 1)
        self.assertEqual(r["A"]["nonnegative_value"], 0)
        self.assertEqual(r["A"]["ceiling_vs_best_rival_brl"], 1.10)
        self.assertIsNone(r["A"]["max_bid_brl"])
        self.assertTrue(all(not row["best_with_margin_and_hurdle"] for row in r.values()))

    def test_ties_zero_capital_and_floor_to_a_whole_cent(self):
        r = case(option("none", 0, 0, 5001), option("A", 500, 0, 1), option("B", 600, 0, 0))
        self.assertEqual([r["none"]["value_rank"], r["A"]["value_rank"]], [1, 1])
        self.assertIsNone(r["B"]["raroc_pct"])
        self.assertIsNone(r["B"]["raroc_rank"])
        self.assertEqual(r["B"]["max_bid_brl"], 5.00)
        self.assertEqual(r["A"]["best_with_margin_and_hurdle"], 1)

    def test_missing_baseline_rejected(self):
        with self.assertRaisesRegex(ValueError, "no cover"):
            case(option("A", 100, 200, 150))


class PublishedValues(unittest.TestCase):
    def test_all_decisions_using_independent_decimal_arithmetic(self):
        rows = model.read_csv("reinsurance_value_2024.csv")
        budgets = {itemgetter(*model.BOOK)(r): D(r["target_budget_brl"])
                   for r in model.read_csv("tail_capital_2024.csv")}
        headroom = {}
        for layer in model.read_csv("reinsurance_2024.csv"):
            book = itemgetter(*model.BOOK)(layer)
            name = f"{int(layer['limit_brl']) // 10**6} above {int(layer['attachment_brl']) // 10**6}"
            headroom[book, name] = budgets[book] - D(layer["retained_tvar_brl"])
        keys = model.BOOK + ("cost_of_capital_pct",)
        self.assertEqual(len(rows), 1008)
        for key, grouped in groupby(rows, key=itemgetter(*keys)):
            book = list(grouped)
            self.assertEqual(len(book), 7)
            base = next(r for r in book if r["cover"] == "none")
            h = D(key[-1]) / 100
            B = D(base["expected_profit_brl"])
            risk = {r["cover"]: D(r["capital_brl"]) for r in book}
            value = {r["cover"]: B + D(r["expected_recovery_brl"]) - D(r["premium_brl"])
                     - h * risk[r["cover"]] for r in book}
            feasible = {r["cover"] for r in book if int(r["meets_tvar_margin"])}
            for r in book:
                name = r["cover"]
                before = value[name] + D(r["premium_brl"])
                profit = value[name] + h * risk[name]
                self.assertEqual(profit, D(r["expected_profit_brl"]))
                self.assertLessEqual(abs(value[name] - D(r["economic_profit_brl"])), D(".005001"))
                self.assertEqual(value[name] == max(value.values()), r["value_rank"] == "1")
                self.assertLess(abs(100 * profit / risk[name] - D(r["raroc_pct"])), D(".0000006"))
                qualified = name in feasible and value[name] == max([D(0)] + [value[j] for j in feasible])
                self.assertEqual(qualified, r["best_with_margin_and_hurdle"] == "1")
                if name == "none":
                    continue
                rival = max(v for j, v in value.items() if j != name)
                other = max([D(0)] + [value[j] for j in feasible if j != name])
                ceiling = min(before - other, headroom[key[:3], name])
                if ceiling < 0:
                    self.assertEqual(r["max_bid_with_margin_brl"], "")
                else:
                    self.assertEqual(D(r["max_bid_with_margin_brl"]),
                                     ceiling.quantize(D("0.01"), rounding=ROUND_FLOOR))
                for field, hurdle in [("max_bid_brl", max(rival, 0)),
                                      ("ceiling_vs_no_cover_brl", value["none"]),
                                      ("ceiling_vs_best_rival_brl", rival),
                                      ("ceiling_for_raroc_hurdle_brl", 0)]:
                    cap = before - hurdle
                    if cap < 0:
                        self.assertEqual(r[field], "")
                    else:
                        self.assertEqual(D(r[field]), cap.quantize(D("0.01"), rounding=ROUND_FLOOR))

    def test_sql_reproduces_public_files(self):
        rows = model.evaluate(model.options())
        summary = list(model.decisions(rows))
        self.assertEqual(len(summary), 144)
        for name, generated in [("reinsurance_value_2024.csv", rows),
                                ("reinsurance_decisions_2024.csv", summary)]:
            stored = model.read_csv(name)
            self.assertEqual(len(stored), len(generated))
            for saved, current in zip(stored, generated):
                for k, v in current.items():
                    if isinstance(v, float):
                        self.assertAlmostEqual(v, float(saved[k]), delta=.010001 if k.endswith("_brl") else .000002)
                    else:
                        self.assertEqual("" if v is None else str(v), saved[k])
