"""Comprueba en la base local la pantalla de cotización y la conciliación con los análisis."""
from pathlib import Path
import sqlite3
import subprocess
import unittest

RAIZ = Path(__file__).resolve().parents[1]
ENTRADAS = dict.fromkeys(("frecuencia_pct", "pago_medio_brl", "gastos_pct", "comisiones_pct", "margen_pct"))


def sql(nombre):
    return (RAIZ / "sql" / nombre).read_text(encoding="utf-8")


class CotizacionUnificada(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect((RAIZ / "datos/derivados/cafe.sqlite").as_uri() + "?mode=ro", uri=True)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def cotizar(self, **cambios):
        filas = self.db.execute(sql("24_cotizador_unificado.sql"), dict(ENTRADAS, **cambios)).fetchall()
        self.assertEqual(len(filas), 1)
        return filas[0]

    def test_concilia_los_cuatro_escenarios_del_caso(self):
        previas=self.db.execute(sql("21_brasilseg_mg_margen_prima_registrada.sql"),ENTRADAS).fetchall()
        acum, = self.db.execute("""SELECT frecuencia_guiones_pct FROM prima_por_regla_brasilseg_mg_2024
                                   WHERE regla='historico_acumulado'""").fetchone()
        f21,s21 = self.db.execute("""SELECT frecuencia_ref_pct,pago_medio_positivo_ref_brl
                                     FROM referencias_historicas_brasilseg_mg_2024 WHERE anio_referencia=2021""").fetchone()
        for previa, (f,sev) in zip(previas, ((0,None),(None,None),(acum,None),(f21,s21))):
            with self.subTest(escenario=previa['escenario']):
                r = self.cotizar(frecuencia_pct=f, pago_medio_brl=sev)
                for campo, anterior in (('prima_pura_brl','prima_pura_brl_por_poliza'),
                       ('prima_comercial_brl','prima_comercial_requerida_brl_por_poliza'),
                       ('prima_registrada_brl','prima_liquida_registrada_brl_por_poliza'),
                       ('brecha_precio_brl','requerida_menos_registrada_brl_por_poliza'),
                       ('margen_al_precio_registrado_pct','margen_escenario_pct'),('cumple_objetivo','cumple_objetivo')):
                    self.assertEqual(r[campo],previa[anterior])

    def test_modificar_los_cinco_parametros(self):
        for f,s,g,c,m in ((10,100000,15,10,5),(10,100000,7,3,2),(30,None,15,10,5),(100,0,0,0,0)):
            p=dict(frecuencia_pct=f,pago_medio_brl=s,gastos_pct=g,comisiones_pct=c,margen_pct=m)
            r=self.cotizar(**p)
            pura=self.db.execute(sql("19_brasilseg_mg_cotizador.sql"),p).fetchone()
            com=self.db.execute(sql("20_brasilseg_mg_cotizador_comercial.sql"),p).fetchall()[-1]
            self.assertEqual(r['prima_pura_brl'],pura['prima_pura_brl_por_poliza'])
            self.assertEqual(r['indemnizaciones_esperadas_brl'],pura['indemnizaciones_esperadas_brl'])
            self.assertEqual(r['prima_comercial_brl'],com['prima_comercial_brl_por_poliza'])
        self.assertEqual(self.cotizar()['margen_al_precio_registrado_pct'],self.cotizar(margen_pct=0)['margen_al_precio_registrado_pct'])
        self.assertEqual(self.cotizar(frecuencia_pct=30)['cumple_objetivo'],0)
        self.assertEqual(self.cotizar()['cumple_objetivo'],1)

    def test_entradas_fuera_de_rango(self):
        for args in (dict(frecuencia_pct=-1),dict(frecuencia_pct=101),dict(pago_medio_brl=-1),
                     dict(gastos_pct='texto'),dict(comisiones_pct=-1),dict(margen_pct=75),
                     dict(margen_pct=float('inf')),dict(frecuencia_pct=100,pago_medio_brl=1e308)):
            r=self.cotizar(**args)
            self.assertNotEqual(r['estado'],'OK')
            self.assertIsNone(r['prima_comercial_brl'])
            self.assertIsNone(r['cumple_objetivo'])

    def test_lanzador_demo_error_y_reinicio(self):
        flujo="1\n30\n3\n95\n2\ntexto\n2\n100000,50\nr\nq\n"
        log=subprocess.run([str(RAIZ/"Abrir cotizador.command")],input=flujo,text=True,capture_output=True,
                           cwd=RAIZ.parent,check=True,timeout=15).stdout
        self.assertIn('R$ 30.456,45',log)
        self.assertIn('R$ 100.000,50',log)
        self.assertIn('Se conserva tu escenario.',log)
        self.assertEqual(log.count('R$ 11.316,45'),2)


if __name__ == "__main__":
    unittest.main()
