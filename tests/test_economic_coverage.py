"""Exercise the municipal economic-data join on a small, public-data-free portfolio."""

from contextlib import closing
import csv
from pathlib import Path
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = ROOT / "sql/25_economic_coverage.sql"
INSURER = "BRASILSEG COMPANHIA DE SEGUROS"
CAMPOS = "3111606"


class EconomicCoverage(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.database = self.root / "test.sqlite"
        self.pam_file = self.root / "data/ibge/pam_coffee_mg.csv"
        self.pam_file.parent.mkdir(parents=True)
        (self.root / "results").mkdir()
        with self.pam_file.open("w", newline="", encoding="utf-8") as file:
            writer = csv.writer(file)
            writer.writerow([
                "municipality_code", "reference_year", "harvested_area_ha",
                "production_tonnes", "production_value_thousand_brl",
            ])
            writer.writerows([
                (CAMPOS, 2022, 10, 20, 30), (CAMPOS, 2023, 15, 25, 35),
                ("3103504", 2022, 8, 9, 10),  # Published for the earlier vintage only.
                ("3109506", 2023, 0, 4, 5),   # Zero is reported, but area is unusable.
                ("3108107", 2023, 4, "", 5),  # The source does not report a quantity.
            ])

        samples = [
            ("prior", CAMPOS, "2024-09-11", 100),
            ("release_day", CAMPOS, "2024-09-12", 200),
            ("next_day", CAMPOS, "2024-09-13", 300),
            ("before_calendar", CAMPOS, "2023-09-14", 400),
            ("older_only", "3103504", "2024-10-01", 500),
            ("unusable", "3109506", "2024-10-01", 600),
            ("missing_code", None, "2024-09-11", 700),
            ("missing_date", "3103504", None, 800),
            ("missing_indicator", "3108107", "2024-10-01", 900),
        ]
        columns = """proposal_id, municipality_code, proposal_date, sum_insured_cents,
                     year, state_code, insurer, municipality, original_indemnity"""
        with closing(sqlite3.connect(self.database)) as db:
            db.execute("""CREATE TABLE coffee_policies (
                proposal_id TEXT PRIMARY KEY, municipality_code TEXT, proposal_date TEXT,
                sum_insured_cents INTEGER, year INTEGER, state_code TEXT, insurer TEXT,
                municipality TEXT, original_indemnity TEXT
            )""")
            rows = [
                (*sample, 2024, "MG", INSURER, "Campos Gerais" if sample[1] == CAMPOS else "Other", "-")
                for sample in samples
            ]
            for key, year, state, insurer in (
                ("other_year", 2023, "MG", INSURER),
                ("other_state", 2024, "SP", INSURER),
                ("other_insurer", 2024, "MG", "Other insurer"),
            ):
                rows.append((key, CAMPOS, "2024-10-01", 900, year, state, insurer, "Other", "-"))
            db.executemany(f"INSERT INTO coffee_policies ({columns}) VALUES (?,?,?,?,?,?,?,?,?)", rows)
            db.commit()

    def run_analysis(self, check=True):
        return subprocess.run(
            ["sqlite3", "-bail", str(self.database)],
            input=SQL.read_text(encoding="utf-8"),
            cwd=self.root, text=True, capture_output=True, check=check, timeout=15,
        )

    def test_release_cutoff_and_coverage_denominators(self):
        self.run_analysis()
        with closing(sqlite3.connect(self.database)) as db:
            results = db.execute("""
                SELECT proposal_id, reference_year, has_reported_data, covered, coverage_status
                FROM economic_coverage_policy_2024
            """).fetchall()
            expected = {
                "prior": (2022, 1, 1, "Usable indicators"),
                "release_day": (2022, 1, 1, "Usable indicators"),
                "next_day": (2023, 1, 1, "Usable indicators"),
                "before_calendar": (None, 0, 0, "No eligible release"),
                "older_only": (2023, 0, 0, "No municipal observation"),
                "unusable": (2023, 1, 0, "Reported zero"),
                "missing_code": (2022, 0, 0, "Missing municipality code"),
                "missing_date": (None, 0, 0, "Missing proposal date"),
                "missing_indicator": (2023, 0, 0, "Incomplete indicators"),
            }
            self.assertEqual(len(results), len(expected))
            self.assertEqual({row[0]: row[1:] for row in results}, expected)

            fields = """total_policies, reported_policies, covered_policies, total_sum_insured_cents,
                        reported_sum_insured_cents, covered_sum_insured_cents, reported_policy_pct,
                        reported_insured_value_pct, policy_coverage_pct, insured_value_coverage_pct"""
            state = db.execute(
                f"SELECT {fields} FROM economic_coverage_2024 WHERE scope='state' AND municipality_code IS NULL"
            ).fetchall()
            self.assertEqual(len(state), 1)
            self.assertEqual(state[0][:6], (9, 4, 3, 4500, 1200, 600))
            for actual, fraction in zip(state[0][6:], [4 / 9, 1200 / 4500, 3 / 9, 600 / 4500]):
                self.assertAlmostEqual(actual, fraction * 100)
            campos = db.execute(
                f"SELECT {fields} FROM economic_coverage_2024 WHERE scope='municipality' AND municipality_code=?",
                (CAMPOS,),
            ).fetchall()
            self.assertEqual(campos, [(4, 3, 3, 1000, 600, 600, 75, 60, 75, 60)])

    def test_duplicate_economic_rows_are_rejected(self):
        self.run_analysis()
        with self.pam_file.open("a", newline="", encoding="utf-8") as file:
            csv.writer(file).writerow((CAMPOS, 2023, 15, 25, 35))
        result = self.run_analysis(check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertRegex(result.stderr.lower(), r"unique|duplicate|primary key")
        with closing(sqlite3.connect(self.database)) as db:
            counts = db.execute("SELECT count(*), sum(covered) FROM economic_coverage_policy_2024").fetchone()
            self.assertEqual(counts, (9, 3))


if __name__ == "__main__":
    unittest.main()
