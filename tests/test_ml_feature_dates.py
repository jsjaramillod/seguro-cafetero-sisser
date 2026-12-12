"""Check that the payment model's SQL uses only economic releases eligible on the proposal day."""

from contextlib import closing
from pathlib import Path
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
import unittest

SQL = Path(__file__).resolve().parents[1] / "sql/27_payment_frequency_features.sql"
INSURER = "BRASILSEG COMPANHIA DE SEGUROS"


class FrequencyFeatures(unittest.TestCase):
    def test_publication_cutoff_targets_and_feature_units(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "sql").mkdir()
            (root / "sql/payment_frequency_feature_rows.sql").write_bytes((SQL.parent / "payment_frequency_feature_rows.sql").read_bytes())
            inputs = root / "data/ibge"
            inputs.mkdir(parents=True)
            (inputs / "pam_release_dates.csv").write_text(
                "reference_year,published_on\n2021,2022-09-15\n2022,2023-09-14\n2023,2024-09-12\n",
                encoding="utf-8",
            )
            (inputs / "pam_coffee_mg_history.csv").write_text(
                "municipality_code,reference_year,harvested_area_ha,production_tonnes,production_value_thousand_brl\n"
                "3111606,2021,100,300,2100\n3103504,2021,20,40,50\n",
                encoding="utf-8",
            )
            database = root / "test.sqlite"
            with closing(sqlite3.connect(database)) as db:
                db.executescript("""
                    CREATE TABLE coffee_policies (
                        proposal_id TEXT PRIMARY KEY, year INTEGER, proposal_date TEXT, indemnity_cents INTEGER,
                        insured_area_ha REAL, sum_insured_cents INTEGER, municipality_code TEXT,
                        state_code TEXT, insurer TEXT
                    );
                    CREATE TABLE pam_coffee_mg (
                        municipality_code TEXT, reference_year INTEGER, harvested_area_ha INTEGER,
                        production_tonnes INTEGER, production_value_thousand_brl INTEGER
                    );
                    INSERT INTO pam_coffee_mg VALUES ('3111606', 2022, 100, 200, 1000);
                    INSERT INTO pam_coffee_mg VALUES ('3111606', 2023, 1, 999, 999999);
                """)
                # Numeric NULL is how the SISSER import retains a dash in the indemnity field.
                cases = [
                    ("before", "2023-09-13", 50, "3111606"), ("on", "2023-09-14", 0, "3111606"),
                    ("after", "2023-09-15", None, "3111606"), ("older_only", "2023-09-15", 0, "3103504"),
                    ("no_municipality", "2023-09-15", None, None),
                    ("no_eligible_release", "2022-08-01", 0, "3111606"),
                ]
                db.executemany(
                    "INSERT INTO coffee_policies VALUES (?, 2023, ?, ?, 2.5, 1250000, ?, 'MG', ?)",
                    [(*case, INSURER) for case in cases],
                )
                db.commit()
            run = subprocess.run(
                ["sqlite3", "-bail", str(database)], input=SQL.read_text(encoding="utf-8"),
                cwd=root, text=True, capture_output=True, timeout=15,
            )
            self.assertEqual(run.returncode, 0, run.stderr)
            with closing(sqlite3.connect(database)) as db:
                features = db.execute("""
                    SELECT proposal_id, paid, sum_insured_per_ha_brl, pam_reference_year, pam_published_on,
                           municipal_yield_tonnes_per_ha, municipal_unit_value_brl_per_tonne
                    FROM ml_payment_features
                """).fetchall()

        by_id = {row[0]: row[1:] for row in features}
        self.assertEqual(len(features), len(cases))
        self.assertEqual(by_id["before"], (1, 5000, 2021, "2022-09-15", 3, 7000))
        self.assertEqual(by_id["on"], (0, 5000, 2021, "2022-09-15", 3, 7000))
        self.assertEqual(by_id["after"], (None, 5000, 2022, "2023-09-14", 2, 5000))
        self.assertEqual(by_id["older_only"], (0, 5000, 2022, "2023-09-14", None, None))
        self.assertEqual(by_id["no_municipality"], (None, 5000, 2022, "2023-09-14", None, None))
        self.assertEqual(by_id["no_eligible_release"], (0, 5000, None, None, None, None))


if __name__ == "__main__":
    unittest.main()
