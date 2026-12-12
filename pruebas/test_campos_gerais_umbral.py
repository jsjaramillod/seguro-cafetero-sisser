"""Pruebas de los máximos y del primer conteo que incumple el margen del 5 %."""
from decimal import Decimal as D
from pathlib import Path
import sqlite3
import unittest

RAIZ = Path(__file__).resolve().parents[1]
SQL = (RAIZ / "sql/23_campos_gerais_umbral_guiones_2024.sql").read_text(encoding="utf-8")
MUNICIPIOS = (RAIZ / "sql/22_brasilseg_mg_margen_por_municipio.sql").read_text(encoding="utf-8")


class UmbralCamposGerais(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect((RAIZ / "datos/derivados/cafe.sqlite").as_uri() + "?mode=ro", uri=True)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def consultar(self, pago=None, limites=0):
        return self.db.execute(SQL, dict(pago_medio_brl=pago, ver_limites=limites)).fetchall()

    def test_base_y_resultados_historicos(self):
        filas=self.consultar()
        self.assertEqual(len(filas), 9)
        anterior=self.db.execute(MUNICIPIOS, dict(gastos_pct=15, comisiones_pct=10, margen_pct=5, codigo_municipio='3111606')).fetchall()[-1]
        for r in filas:
            self.assertEqual((r['polizas'],r['informadas'],r['positivas'],r['guiones']), (50,25,5,25))
            self.assertEqual(round(r['presupuesto_guiones_brl'],2), anterior['holgura_antes_de_guiones_brl'])
            self.assertEqual(r['prima_liquida_brl'], anterior['prima_liquida_registrada_brl'])
            self.assertEqual(r['pagos_conocidos_brl'], anterior['pagos_conocidos_brl'])
            anos = (2021,2023) if r['periodo']=='2021-2023' else (int(r['periodo']),)*2
            suma,n=self.db.execute("""SELECT sum(indemnizacion_centavos), count(*) FROM polizas_cafe
                WHERE aseguradora='BRASILSEG COMPANHIA DE SEGUROS' AND uf='MG'
                AND (?='minas_gerais' OR codigo_municipio='3111606') AND anio BETWEEN ? AND ?
                AND indemnizacion_centavos>0""", (r['zona'],*anos)).fetchone()
            media=D(suma)/(100*n)
            maximo=r['max_guiones_con_pago']
            self.assertEqual(r['pagos_positivos_fuente'],n)
            self.assertLessEqual(maximo*media,D('271292.116'))
            self.assertGreater((1+maximo)*media,D('271292.116'))
            self.assertGreaterEqual(r['margen_con_maximo_pct'],5)
            self.assertLess(r['margen_con_uno_mas_pct'],5)
        x={(r['zona'],r['periodo']):r['max_guiones_con_pago'] for r in filas}
        self.assertEqual([x['campos_gerais','2021-2023'],x['campos_gerais','2024'],x['minas_gerais','2021-2023']], [3,4,1])

    def test_limites_para_todos_los_conteos(self):
        filas=self.consultar(limites=1)
        self.assertEqual([r['conteo_evaluado'] for r in filas],list(range(1,26)))
        for r in filas:
            k=r['conteo_evaluado']
            importe=D(str(r['pago_medio_brl']))
            self.assertLessEqual(k*importe,D('271292.116'))
            self.assertGreater(k*(importe+D('.01')),D('271292.116'))
            self.assertEqual(r['max_guiones_con_pago'],k)
        self.assertIsNone(filas[-1]['primer_conteo_bajo_objetivo'])
        self.assertIsNone(filas[-1]['margen_con_uno_mas_pct'])

    def test_pagos_personalizados_y_redondeo(self):
        for importe,k in ((.01,25),(10851.68,25),(10851.69,24),(54258.42,5),(54258.43,4),
                          (100000,2),(271292.11,1),(271292.116,1),(271292.12,0)):
            r=self.consultar(importe)[0]
            self.assertEqual(r['max_guiones_con_pago'],k)
            self.assertEqual(r['primer_conteo_bajo_objetivo'],k+1 if k<25 else None)
        for importe in (-1,0,'texto',float('inf')):
            r=self.consultar(importe)[0]
            self.assertNotEqual(r['estado'],'OK')
            self.assertIsNone(r['max_guiones_con_pago'])


if __name__ == "__main__":
    unittest.main()
