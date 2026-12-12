"""Check the premium-to-output benchmark on a synthetic portfolio."""

from contextlib import closing
from pathlib import Path
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = ROOT / "sql/26_coffee_premium_burden.sql"
CAMPOS = "3111606"


class CoffeePremiumBurden(unittest.TestCase):
    def test_area_weighted_cost_and_release_specific_output(self):
        with TemporaryDirectory() as tmp:
            directory = Path(tmp)
            (directory / "results").mkdir()
            database = directory / "test.sqlite"
            with closing(sqlite3.connect(database)) as db:
                db.executescript("""
                    CREATE TABLE coffee_policies (
                        proposal_id TEXT PRIMARY KEY, premium_cents_per_policy INTEGER,
                        federal_subsidy_cents INTEGER, insured_area_ha REAL
                    );
                    CREATE TABLE economic_coverage_policy_2024 (
                        proposal_id TEXT PRIMARY KEY, policy_year INTEGER,
                        municipality_code TEXT, municipality TEXT, reference_year INTEGER,
                        harvested_area_ha INTEGER, production_tonnes INTEGER,
                        production_value_thousand_brl INTEGER, covered INTEGER
                    );
                """)
                # Same municipality, two PAM benchmarks: BRL 100/ha in 2022 and 50/ha in 2023.
                # The third policy uses the other municipality's BRL 1,000/ha benchmark.
                cases = [
                    ("early", 6000, 2000, 2, CAMPOS, "Campos Gerais", 2022, 100, 20, 10, 1),
                    ("late", 12000, 0, 8.25, CAMPOS, "Campos Gerais", 2023, 200, 35, 10, 1),
                    ("other", 8800, 4400, 4, "3103504", "Other", 2022, 100, 30, 100, 1),
                    ("zero-area", 100000, 1000, 0, CAMPOS, "Campos Gerais", 2022, 100, 20, 10, 1),
                    ("unknown-subsidy", 100000, None, 100, CAMPOS, "Campos Gerais", 2023, 200, 35, 10, 1),
                    ("zero-output", 100000, 1000, 100, "3146503", "Pains", 2023, 0, 0, 0, 0),
                ]
                for key, premium, subsidy, area, code, name, year, harvested, tonnes, value, covered in cases:
                    db.execute("INSERT INTO coffee_policies VALUES (?, ?, ?, ?)", (key, premium, subsidy, area))
                    db.execute(
                        "INSERT INTO economic_coverage_policy_2024 VALUES (?,2024,?,?,?,?,?,?,?)",
                        (key, code, name, year, harvested, tonnes, value, covered),
                    )
                db.commit()

            run = subprocess.run(
                ["sqlite3", "-bail", str(database)], input=SQL.read_text(encoding="utf-8"),
                cwd=directory, text=True, capture_output=True, timeout=15,
            )
            self.assertEqual(run.returncode, 0, run.stderr)
            with closing(sqlite3.connect(database)) as db:
                rows = db.execute("""
                    SELECT scope, municipality_code, total_policies, comparable_policies, comparable_area_ha,
                           premium_before_subsidy_per_ha_brl, after_subsidy_premium_per_ha_brl,
                           after_subsidy_share_of_output_pct
                    FROM coffee_premium_burden_2024 WHERE scope IN ('state', 'municipality')
                """).fetchall()
                releases = db.execute("""
                    SELECT reference_year, comparable_policies, reference_output_brl
                    FROM coffee_premium_burden_2024 WHERE scope = 'release' AND municipality_code = ?
                    ORDER BY reference_year
                """, (CAMPOS,)).fetchall()

        self.assertEqual(releases, [(2022, 1, 200), (2023, 1, 412.5)])

        by_scope = {(scope, code): values for scope, code, *values in rows}
        self.assertEqual(len(rows), len(by_scope))
        expected = [
            (("municipality", CAMPOS), 4, 2, 10.25, 180, 160, 2 * 100 + 8.25 * 50),
            (("state", None), 6, 3, 14.25, 268, 204, 2 * 100 + 8.25 * 50 + 4 * 1000),
        ]
        for group, total, matched, hectares, gross, after_subsidy, output in expected:
            with self.subTest(group=group):
                result = by_scope[group]
                self.assertEqual(result[:3], [total, matched, hectares])
                self.assertAlmostEqual(result[3], gross / hectares, delta=0.005)
                self.assertAlmostEqual(result[4], after_subsidy / hectares, delta=0.005)
                self.assertAlmostEqual(result[5], 100 * after_subsidy / output, delta=0.005)
        unavailable = by_scope[("municipality", "3146503")]
        self.assertEqual(unavailable[:2], [1, 0])
        self.assertEqual(unavailable[3:], [None, None, None])


if __name__ == "__main__":
    unittest.main()
