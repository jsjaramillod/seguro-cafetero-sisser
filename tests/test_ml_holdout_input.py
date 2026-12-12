"""Exercise the annual SISSER import and feature join with fictional policy records."""

import csv
import gzip
from pathlib import Path
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
import unittest

SQL = Path(__file__).resolve().parents[1] / "sql"


class AnnualSnapshot(unittest.TestCase):
    def test_target_cohort_and_missing_payment_markers(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            for path in ("data/raw", "sql", "results"):
                (root / path).mkdir(parents=True)
            shared = "payment_frequency_feature_rows.sql"
            (root / "sql" / shared).write_bytes((SQL / shared).read_bytes())
            fields = ["ID_PROPOSTA", "NR_APOLICE", "DT_PROPOSTA", "DT_APOLICE", "DT_FIM_VIGENCIA",
                      "CD_GEOCMU", "NR_AREA_TOTAL", "VL_LIMITE_GARANTIA", "VALOR_INDENIZAÇÃO",
                      "ANO_APOLICE", "NM_CULTURA_GLOBAL", "SG_UF_PROPRIEDADE", "NM_RAZAO_SOCIAL"]
            with gzip.open(root / "data/raw/sisser_2025.csv.gz", "wt", encoding="latin1", newline="") as raw:
                writer = csv.writer(raw, delimiter=";")
                writer.writerow(fields)
                for key, amount, crop in (("A", "-", "Café"), ("B", "0,00", "Café"),
                                          ("C", "42,10", "Café"), ("D", "-", "Soja")):
                    writer.writerow((key, key, "30/12/2024", "02/01/2025", "30/12/2025",
                                     "3111606", "2,5", "12500,00", amount, "2025", crop,
                                     "MG", "BRASILSEG COMPANHIA DE SEGUROS"))

            with sqlite3.connect(root / "test.sqlite") as db:
                db.executescript("""
                    CREATE TABLE pam_release_calendar(reference_year INTEGER, published_on TEXT);
                    INSERT INTO pam_release_calendar VALUES (2023, '2024-09-12');
                    CREATE TABLE pam_coffee_mg(municipality_code TEXT, reference_year INTEGER,
                        harvested_area_ha INTEGER, production_tonnes INTEGER, production_value_thousand_brl INTEGER);
                    INSERT INTO pam_coffee_mg VALUES ('3111606', 2023, 100, 200, 900);
                """)
            subprocess.run(["sqlite3", "-bail", "test.sqlite"], cwd=root,
                           input=(SQL / "28_payment_frequency_2025.sql").read_text(), text=True,
                           capture_output=True, check=True)
            with sqlite3.connect(root / "test.sqlite") as db:
                features = db.execute("""
                    SELECT paid, proposal_date, pam_reference_year, sum_insured_per_ha_brl,
                           municipal_yield_tonnes_per_ha, municipal_unit_value_brl_per_tonne
                    FROM ml_payment_features_2025 ORDER BY proposal_id
                """).fetchall()
                self.assertEqual(features, [(paid, "2024-12-30", 2023, 5000, 2, 4500) for paid in (None, 0, 1)])
                self.assertEqual(db.execute("""
                    SELECT national_file_rows, cohort_policies, cohort_dash_rows, reported_zero_amounts,
                           reported_positive_amounts FROM ml_2025_source_audit
                """).fetchone(), (4, 3, 1, 1, 1))
