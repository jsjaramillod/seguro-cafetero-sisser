"""Comprueba los precios del caso desde la base SQLite del proyecto, en modo de lectura."""
from contextlib import closing
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
import sqlite3
import unittest

RAIZ = Path(__file__).resolve().parents[1]
BASE = (RAIZ / "datos/derivados/cafe.sqlite").as_uri() + "?mode=ro"
SQL = (RAIZ / "sql/20_brasilseg_mg_cotizador_comercial.sql").read_text(encoding="utf-8")
SQL_PURA = (RAIZ / "sql/19_brasilseg_mg_cotizador.sql").read_text(encoding="utf-8")
CENTAVO = Decimal("0.01")


def cotizar(**cambios):
    parametros = dict.fromkeys(("frecuencia_pct", "pago_medio_brl", "gastos_pct", "comisiones_pct", "margen_pct"))
    parametros.update(cambios)
    with closing(sqlite3.connect(BASE, uri=True)) as db:
        db.row_factory = sqlite3.Row
        return {r["escenario"]: r for r in db.execute(SQL, parametros)}


class CotizadorComercial(unittest.TestCase):
    def test_pasos_referencia(self):
        filas = cotizar()
        self.assertEqual(list(filas), ["sin_cargas", "solo_gastos", "gastos_y_comisiones", "cotizacion"])
        self.assertEqual([r["prima_comercial_brl_por_poliza"] for r in filas.values()],
                         [7921.52, 9319.43, 10562.02, 11316.45])
        r = filas["cotizacion"]
        self.assertEqual([r[c] for c in ("gastos_brl_por_poliza", "comisiones_brl_por_poliza", "margen_brl_por_poliza")],
                         [1697.47, 1131.65, 565.82])

    def test_precio_y_reparto_con_riesgo_personalizado(self):
        pura = (Decimal("16659675.34") + 865 * Decimal("0.1") * 100000) / 2688
        for g, c, m in ((0, 0, 0), (15, 10, 5), (0, 20, 10), (15, 10, 10), (12.5, 7.25, 2.5)):
            with self.subTest(g=g, c=c, m=m):
                r = cotizar(frecuencia_pct=10, pago_medio_brl=100000, gastos_pct=g, comisiones_pct=c, margen_pct=m)["cotizacion"]
                tasas = [Decimal(str(x)) / 100 for x in (g, c, m)]
                comercial = pura / (1 - sum(tasas))
                for col, esperado in zip(("prima_pura", "prima_comercial", "gastos", "comisiones", "margen", "recargo_total"),
                                         (pura, comercial, *(comercial * t for t in tasas), comercial - pura)):
                    self.assertEqual(Decimal(str(r[col + "_brl_por_poliza"])), esperado.quantize(CENTAVO, rounding=ROUND_HALF_UP))

    def test_compatibilidad_con_prima_pura(self):
        with closing(sqlite3.connect(BASE, uri=True)) as db:
            db.row_factory = sqlite3.Row
            for f, medio in ((None, None), (10, None), (None, 100000), (0, 1200), (100, 0), (100, 100000)):
                with self.subTest(f=f, medio=medio):
                    p = dict(frecuencia_pct=f, pago_medio_brl=medio)
                    previa = db.execute(SQL_PURA, p).fetchone()["prima_pura_brl_por_poliza"]
                    self.assertEqual(cotizar(**p)["cotizacion"]["prima_pura_brl_por_poliza"], previa)

    def test_limites_comerciales(self):
        for cambios in (dict(gastos_pct=-1), dict(comisiones_pct="diez"), dict(margen_pct=75),
                        dict(margen_pct=80), dict(comisiones_pct=float("inf")), dict(gastos_pct=33.3, comisiones_pct=33.3, margen_pct=33.4)):
            with self.subTest(cambios=cambios):
                r = cotizar(**cambios)["cotizacion"]
                self.assertNotEqual(r["estado"], "OK")
                self.assertEqual(r["prima_pura_brl_por_poliza"], 7921.52)
                self.assertIsNone(r["prima_comercial_brl_por_poliza"])
        self.assertEqual(cotizar(margen_pct=74.99)["cotizacion"]["estado"], "OK")
        self.assertEqual(cotizar(margen_pct=10)["cotizacion"]["prima_comercial_brl_por_poliza"], 12186.95)

    def test_riesgo_invalido_o_desbordamiento(self):
        for cambios in (dict(frecuencia_pct=101), dict(pago_medio_brl=-1), dict(frecuencia_pct=100, pago_medio_brl=1e308)):
            for r in cotizar(**cambios).values():
                self.assertNotEqual(r["estado"], "OK")
                self.assertIsNone(r["prima_pura_brl_por_poliza"])
                self.assertIsNone(r["prima_comercial_brl_por_poliza"])


if __name__ == "__main__":
    unittest.main()
