"""Reproduce el caso con las cuatro cohortes que se distribuyen en el repositorio."""
from contextlib import closing
from pathlib import Path
import sqlite3
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
SEMILLA = (ROOT / "datos/demo.sql").read_text(encoding="utf-8")
COTIZADOR = (ROOT / "sql/24_cotizador_unificado.sql").read_text(encoding="utf-8")


class DemoPublica(unittest.TestCase):
    def test_dos_decisiones_con_los_datos_distribuidos(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.row_factory = sqlite3.Row
            db.executescript(SEMILLA)
            for frecuencia, esperados in ((None, (7921.52, 11316.45, 44.4683, 1)),
                                         (30, (21319.52, 30456.45, -7.1714, 0))):
                entradas = dict(frecuencia_pct=frecuencia, pago_medio_brl=None,
                                gastos_pct=None, comisiones_pct=None, margen_pct=None)
                fila = db.execute(COTIZADOR, entradas).fetchone()
                self.assertEqual(fila["estado"], "OK")
                self.assertEqual((fila["polizas"], fila["guiones"], fila["prima_registrada_brl"]), (2688, 865, 25945.18))
                campos = ("prima_pura_brl", "prima_comercial_brl", "margen_al_precio_registrado_pct", "cumple_objetivo")
                self.assertEqual(tuple(fila[c] for c in campos), esperados)

    def test_lanzador_en_una_copia_del_proyecto(self):
        salida = subprocess.run([sys.executable, "-B", str(ROOT / "app/cotizador.py")],
                                input="1\n30\nq\n", text=True, capture_output=True,
                                check=True, timeout=15).stdout
        self.assertIn("R$ 11.316,45", salida)
        self.assertIn("R$ 30.456,45", salida)
        self.assertIn("R$ 4.511,27", salida)


if __name__ == "__main__":
    unittest.main()
