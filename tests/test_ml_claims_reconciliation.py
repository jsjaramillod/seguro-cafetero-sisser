"""Exercise the SISSER release comparison on six fictional coffee policies."""

from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory
import unittest


INSURER = "BRASILSEG COMPANHIA DE SEGUROS"


class ClaimsReconciliation(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            from ml.claims_reconciliation import reconcile
        except ModuleNotFoundError as exc:
            if exc.name in {"numpy", "sklearn"}:
                raise unittest.SkipTest("Install the ML dependencies to run reconciliation tests") from exc
            raise
        cls.reconcile = staticmethod(reconcile)

    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.policies = root / "policies.csv"
        self.claims = root / "claims.csv"
        self.scenarios = root / "scenarios.csv"
        self.predictions = root / "predictions.csv"

        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.row_factory = sqlite3.Row
        self.db.execute("""
            CREATE TABLE coffee_policies (
                proposal_id TEXT PRIMARY KEY, policy_number TEXT, year INTEGER, insurer TEXT,
                state_code TEXT, original_indemnity TEXT, indemnity_cents INTEGER
            )
        """)
        original = [None, None, None, 3000, 0, 2000]
        with self.policies.open("w", encoding="utf-8") as stream:
            stream.write("NM_RAZAO_SOCIAL;ANO_APOLICE;SG_UF_PROPRIEDADE;NM_CULTURA_GLOBAL;ID_PROPOSTA;NR_APOLICE\n")
            for i, cents in enumerate(original, 1):
                raw = "-" if cents is None else f"{cents / 100:.2f}"
                self.db.execute("INSERT INTO coffee_policies VALUES (?, ?, 2024, ?, 'MG', ?, ?)",
                                (str(i), f"00{i}", INSURER, raw, cents))
                stream.write(f"{INSURER};2024;MG;Café;{i};00{i}\n")

        self.claims.write_text(
            "NM_RAZAO_SOCIAL,ANO_APOLICE,ID_PROPOSTA,NR_APOLICE,VALOR_INDENIZAÇÃO\n"
            f"{INSURER},2024,1,001,125.43\n{INSURER},2024,2,002,0.00\n"
            f"{INSURER},2024,5,005,7.31\n{INSURER},2024,6,006,0.00\n", encoding="utf-8-sig")
        self.scenarios.write_text(
            "scenario,portfolio_policies,reported_2024,dash_policies,reported_2023,paid_2023,"
            "payment_probability,expected_paid_dashes,mean_positive_payment_brl,recorded_indemnities_brl,"
            "expected_dash_indemnities_brl,expected_portfolio_indemnities_brl\n"
            "calculator_reference,6,3,3,4,1,0.25,0.75,80,50,60,110\n"
            "prior_year_mean,6,3,3,4,1,0.25,0.75,60,50,45,95\n"
            "policy_gamma,6,3,3,4,1,0.25,0.75,100,50,75,125\n", encoding="utf-8")
        # The unmatched policy carries BRL 55 of the total BRL 75 Gamma forecast.
        self.predictions.write_text(
            "proposal_id,payment_probability,conditional_positive_payment_brl,expected_indemnity_brl\n"
            "3,0.25,220,55\n1,0.25,20,5\n2,0.25,60,15\n", encoding="utf-8")

    def run_comparison(self):
        return self.reconcile(self.db, self.policies, self.claims, self.scenarios, self.predictions)

    def test_absences_reversals_and_frozen_policy_forecasts(self):
        _, comparisons, detail = self.run_comparison()
        self.assertEqual(len(detail), 6)
        rows = {row["proposal_id"]: row for row in detail}
        expected = {
            "1": ("dash", "positive"), "2": ("dash", "zero"), "3": ("dash", "absent"),
            "4": ("positive", "absent"), "5": ("zero", "positive"), "6": ("positive", "zero"),
        }
        self.assertEqual({k: (r["original_status"], r["new_status"]) for k, r in rows.items()}, expected)
        self.assertIsNone(rows["3"]["new_amount_brl"])
        self.assertIsNone(rows["4"]["new_amount_brl"])
        self.assertEqual(rows["2"]["new_amount_brl"], 0)

        by_key = {(r["scope"], r["scenario"]): r for r in comparisons}
        for model, full, matched in (("calculator_reference", 60, 40), ("prior_year_mean", 45, 30),
                                     ("policy_gamma", 75, 20)):
            for scope, forecast in (("all_dashes", full), ("matched_dashes", matched)):
                with self.subTest(scope=scope, model=model):
                    row = by_key[scope, model]
                    self.assertAlmostEqual(float(row["expected_indemnities_brl"]), forecast)
                    self.assertAlmostEqual(float(row["published_indemnities_brl"]), 125.43)

    def test_new_policy_stays_out_of_the_archived_dash_cohort(self):
        with self.policies.open("a", encoding="utf-8") as stream:
            stream.write(f"{INSURER};2024;MG;Café;7;007\n")
        with self.claims.open("a", encoding="utf-8") as stream:
            stream.write(f"{INSURER},2024,7,007,500.00\n")
        transitions, comparisons, _ = self.run_comparison()
        added = next(r for r in transitions if r["original_status"] == "added")
        self.assertEqual((added["policies"], added["new_amount_brl"]), (1, 500))
        self.assertTrue(all(r["published_indemnities_brl"] == 125.43 for r in comparisons))

    def test_incomplete_frozen_predictions_fail_before_comparison(self):
        lines = self.predictions.read_text().splitlines()
        self.predictions.write_text("\n".join(lines[:-1]) + "\n")
        with self.assertRaisesRegex(ValueError, "exactly the original dashes"):
            self.run_comparison()

    def test_duplicate_payment_row_cannot_double_the_subtotal(self):
        with self.claims.open("a", encoding="utf-8") as stream:
            stream.write(f"{INSURER},2024,1,001,125.43\n")
        with self.assertRaises((ValueError, sqlite3.IntegrityError)):
            self.run_comparison()

    def test_matching_proposal_requires_matching_policy_number(self):
        original = self.claims.read_text(encoding="utf-8-sig")
        self.claims.write_text(original.replace(",001,", ",1,"), encoding="utf-8-sig")
        with self.assertRaises((ValueError, sqlite3.IntegrityError)):
            self.run_comparison()


if __name__ == "__main__":
    unittest.main()
