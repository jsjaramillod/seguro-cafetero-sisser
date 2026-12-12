"""Contrasta el margen de escenario con la fuente de pólizas y el cotizador comercial."""
from decimal import Decimal as D
from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[1]
DB = (ROOT / "datos/derivados/cafe.sqlite").as_uri() + "?mode=ro"
CONSULTA = (ROOT / "sql/21_brasilseg_mg_margen_prima_registrada.sql").read_text(encoding="utf-8")
COMERCIAL = (ROOT / "sql/20_brasilseg_mg_cotizador_comercial.sql").read_text(encoding="utf-8")


class Suficiencia(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(DB, uri=True)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def filas(self, g=15, c=10, m=5):
        return list(self.db.execute(CONSULTA, dict(gastos_pct=g, comisiones_pct=c, margen_pct=m)))

    def test_reconcilia_emision_y_cotizador(self):
        n, p = self.db.execute("""SELECT count(*), sum(prima_centavos) FROM polizas_cafe
            WHERE anio = 2024 AND uf = 'MG' AND aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS'""").fetchone()
        self.assertEqual((n, p), (2688, 6974063824))
        comercial = self.db.execute(COMERCIAL, dict.fromkeys(("frecuencia_pct", "pago_medio_brl", "gastos_pct",
                                                             "comisiones_pct", "margen_pct"))).fetchall()[-1]
        r = self.filas()[1]
        self.assertEqual(r["prima_comercial_requerida_brl_por_poliza"], comercial["prima_comercial_brl_por_poliza"])
        self.assertEqual(r["prima_liquida_registrada_brl_por_poliza"], round(p / (n * 100), 2))

    def test_cuatro_escenarios(self):
        filas = self.filas()
        self.assertEqual([r["cumple_objetivo"] for r in filas], [1, 1, 0, 0])
        self.assertEqual([round(r["margen_escenario_pct"], 2) for r in filas], [51.11, 44.47, -5.69, -72.97])
        self.assertEqual([r["prima_comercial_requerida_brl_por_poliza"] for r in filas],
                         [8853.99, 11316.45, 29907.41, 54846.08])

    def test_umbral_discreto_con_datos_historicos(self):
        for i, fin in ((1, 2023), (3, 2021)):
            suma_ct, n = self.db.execute("""SELECT sum(indemnizacion_centavos), count(*) FROM polizas_cafe
                WHERE anio BETWEEN 2021 AND ? AND uf='MG' AND aseguradora='BRASILSEG COMPANHIA DE SEGUROS'
                AND indemnizacion_centavos > 0""", (fin,)).fetchone()
            media = D(suma_ct) / (100 * n)
            cupo = D('69740638.24') * D('.70') - D('16659675.34')
            r = self.filas()[i]
            limite = r["max_polizas_con_guion_que_pagan"]
            self.assertLessEqual(limite * media, cupo)
            self.assertGreater((limite + 1) * media, cupo)
            self.assertEqual(r["presupuesto_para_guiones_brl"], float(round(cupo, 2)))

    def test_cambios_y_limites(self):
        for inicial, nuevo in zip(self.filas(), self.filas(m=10)):
            self.assertEqual(inicial["margen_escenario_pct"], nuevo["margen_escenario_pct"])
            self.assertLess(nuevo["prima_pura_maxima_para_objetivo_brl_por_poliza"], inicial["prima_pura_maxima_para_objetivo_brl_por_poliza"])
        for r in self.filas(0, 0, 0):
            self.assertEqual(r["prima_pura_brl_por_poliza"], r["prima_comercial_requerida_brl_por_poliza"])
        for r in self.filas(70, 20, 5):
            self.assertEqual(r["cumple_objetivo"], 0)
            self.assertLess(r["presupuesto_para_guiones_brl"], 0)
            self.assertIsNone(r["max_polizas_con_guion_que_pagan"])
        for g,c,m in ((15,10,75),(-1,10,5),("texto",10,5)):
            for r in self.filas(g,c,m):
                self.assertNotEqual(r["estado"], "OK")
                self.assertIsNone(r["margen_escenario_pct"])
                self.assertIsNone(r["cumple_objetivo"])


if __name__ == "__main__":
    unittest.main()
