"""Verify the scenario premiums against the project database in read-only mode."""

from contextlib import closing
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[1]
DATABASE = (ROOT / "data/derived/coffee.sqlite").as_uri() + "?mode=ro"
SQL = (ROOT / "sql/20_brasilseg_mg_commercial_premium.sql").read_text(encoding="utf-8")
PURE_PREMIUM_SQL = (ROOT / "sql/19_brasilseg_mg_pure_premium_calculator.sql").read_text(
    encoding="utf-8"
)
CENT = Decimal("0.01")


def quote(**changes):
    parameters = dict.fromkeys(
        ("frequency_pct", "mean_payment_brl", "expenses_pct", "commissions_pct", "margin_pct")
    )
    parameters.update(changes)
    with closing(sqlite3.connect(DATABASE, uri=True)) as db:
        db.row_factory = sqlite3.Row
        return {r["scenario"]: r for r in db.execute(SQL, parameters)}


class CommercialPremium(unittest.TestCase):
    def test_incremental_baseline_loadings(self):
        rows = quote()
        self.assertEqual(
            list(rows), ["no_loads", "expenses_only", "expenses_and_commissions", "quote"]
        )
        self.assertEqual(
            [r["commercial_premium_brl_per_policy"] for r in rows.values()],
            [7921.52, 9319.43, 10562.02, 11316.45],
        )
        r = rows["quote"]
        self.assertEqual(
            [
                r[c]
                for c in (
                    "expenses_brl_per_policy",
                    "commissions_brl_per_policy",
                    "margin_brl_per_policy",
                )
            ],
            [1697.47, 1131.65, 565.82],
        )

    def test_price_and_components_with_custom_risk(self):
        pure = (Decimal("16659675.34") + 865 * Decimal("0.1") * 100000) / 2688
        for g, c, m in ((0, 0, 0), (15, 10, 5), (0, 20, 10), (15, 10, 10), (12.5, 7.25, 2.5)):
            with self.subTest(g=g, c=c, m=m):
                r = quote(
                    frequency_pct=10,
                    mean_payment_brl=100000,
                    expenses_pct=g,
                    commissions_pct=c,
                    margin_pct=m,
                )["quote"]
                rates = [Decimal(str(x)) / 100 for x in (g, c, m)]
                commercial = pure / (1 - sum(rates))
                for col, expected in zip(
                    (
                        "pure_premium_brl_per_policy",
                        "commercial_premium_brl_per_policy",
                        "expenses_brl_per_policy",
                        "commissions_brl_per_policy",
                        "margin_brl_per_policy",
                        "total_load_brl_per_policy",
                    ),
                    (pure, commercial, *(commercial * t for t in rates), commercial - pure),
                ):
                    self.assertEqual(
                        Decimal(str(r[col])), expected.quantize(CENT, rounding=ROUND_HALF_UP)
                    )

    def test_agreement_with_pure_premium_calculator(self):
        with closing(sqlite3.connect(DATABASE, uri=True)) as db:
            db.row_factory = sqlite3.Row
            for f, severity in (
                (None, None),
                (10, None),
                (None, 100000),
                (0, 1200),
                (100, 0),
                (100, 100000),
            ):
                with self.subTest(f=f, severity=severity):
                    p = dict(frequency_pct=f, mean_payment_brl=severity)
                    previous_row = db.execute(PURE_PREMIUM_SQL, p).fetchone()[
                        "pure_premium_brl_per_policy"
                    ]
                    self.assertEqual(
                        quote(**p)["quote"]["pure_premium_brl_per_policy"], previous_row
                    )

    def test_commercial_loading_limits(self):
        for changes in (
            dict(expenses_pct=-1),
            dict(commissions_pct="ten"),
            dict(margin_pct=75),
            dict(margin_pct=80),
            dict(commissions_pct=float("inf")),
            dict(expenses_pct=33.3, commissions_pct=33.3, margin_pct=33.4),
        ):
            with self.subTest(changes=changes):
                r = quote(**changes)["quote"]
                self.assertNotEqual(r["status"], "OK")
                self.assertEqual(r["pure_premium_brl_per_policy"], 7921.52)
                self.assertIsNone(r["commercial_premium_brl_per_policy"])
        self.assertEqual(quote(margin_pct=74.99)["quote"]["status"], "OK")
        self.assertEqual(
            quote(margin_pct=10)["quote"]["commercial_premium_brl_per_policy"], 12186.95
        )

    def test_invalid_risk_and_numeric_overflow(self):
        for changes in (
            dict(frequency_pct=101),
            dict(mean_payment_brl=-1),
            dict(frequency_pct=100, mean_payment_brl=1e308),
        ):
            for r in quote(**changes).values():
                self.assertNotEqual(r["status"], "OK")
                self.assertIsNone(r["pure_premium_brl_per_policy"])
                self.assertIsNone(r["commercial_premium_brl_per_policy"])


if __name__ == "__main__":
    unittest.main()
