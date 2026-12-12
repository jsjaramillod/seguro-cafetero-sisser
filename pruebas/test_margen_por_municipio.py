"""Valida el reparto geográfico contra los registros y el comparativo estatal."""
import sqlite3
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
SQL = (RAIZ / "sql/22_brasilseg_mg_margen_por_municipio.sql").read_text(encoding="utf-8")
ESTATAL = (RAIZ / "sql/21_brasilseg_mg_margen_prima_registrada.sql").read_text(encoding="utf-8")


class MargenMunicipal(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect((RAIZ / "datos/derivados/cafe.sqlite").as_uri() + "?mode=ro", uri=True)
        self.db.row_factory = sqlite3.Row
        self.addCleanup(self.db.close)

    def consultar(self, codigo=None, g=15, c=10, m=5):
        return self.db.execute(SQL, dict(codigo_municipio=codigo, gastos_pct=g, comisiones_pct=c, margen_pct=m)).fetchall()

    def test_additividad_y_origen(self):
        total, *detalle = self.consultar()
        self.assertEqual(total['nivel'], 'estado')
        self.assertEqual(len({r['codigo_municipio'] for r in detalle}), 232)
        self.assertEqual(len(detalle), 232)
        for campo in ('polizas', 'informadas', 'positivas', 'guiones'):
            self.assertEqual(total[campo], sum(r[campo] for r in detalle))
        self.assertEqual([total[k] for k in ('polizas','informadas','positivas','guiones')], [2688,1823,199,865])
        self.assertTrue(all(r['informadas']+r['guiones']==r['polizas'] for r in detalle))
        self.assertEqual((total['prima_liquida_registrada_brl'],total['pagos_conocidos_brl']), (69740638.24,16659675.34))
        for campo in ('holgura_referencia_brl','holgura_acumulado_brl','imputado_referencia_brl','imputado_acumulado_brl'):
            self.assertAlmostEqual(sum(r[campo] for r in detalle),total[campo],delta=len(detalle)*.005+.005)

    def test_conciliacion_con_sql_estatal(self):
        for g,c,m in ((15,10,5),(0,0,0),(12,5,10)):
            total=self.consultar(g=g,c=c,m=m)[0]
            anterior={r['escenario']:r for r in self.db.execute(ESTATAL,dict(gastos_pct=g,comisiones_pct=c,margen_pct=m))}
            for sufijo,regla in (('referencia','referencia_2023'),('acumulado','historico_acumulado')):
                self.assertEqual(total['margen_'+sufijo+'_pct'],anterior[regla]['margen_escenario_pct'])
                self.assertEqual(total['cumple_'+sufijo],anterior[regla]['cumple_objetivo'])
            self.assertEqual(total['holgura_antes_de_guiones_brl'],anterior['referencia_2023']['presupuesto_para_guiones_brl'])

    def test_diagnosticos(self):
        total,*d=self.consultar()
        self.assertEqual([sum(not r[k] for r in d) for k in ('cumple_referencia','cumple_acumulado')], [34,120])
        self.assertEqual(sum(r['holgura_antes_de_guiones_brl']<0 for r in d),27)
        self.assertEqual(sum(r['polizas']<10 for r in d),153)
        self.assertEqual(sum(r['informadas']==0 for r in d),15)
        self.assertEqual(sum(r['guiones']==0 for r in d),58)
        self.assertTrue(all(r['reduccion_holgura_brl']==0 for r in d if r['guiones']==0))
        self.assertEqual([total['holgura_referencia_brl'], total['holgura_acumulado_brl']],[27525413.39,-7455326.89])
        municipio=self.consultar(codigo='3111606')
        self.assertEqual(len(municipio),2)
        self.assertEqual(dict(municipio[0]),dict(total))
        self.assertEqual(municipio[1]['nombre'],'Campos Gerais')
        self.assertEqual([municipio[1][k] for k in ('holgura_referencia_brl','holgura_acumulado_brl')],[137380.03,-873624.02])
        for r in self.consultar(codigo='3111606',m=75):
            self.assertNotEqual(r['validacion'],'OK')
            self.assertIsNone(r['cumple_referencia'])
            self.assertIsNone(r['holgura_acumulado_brl'])


if __name__ == "__main__":
    unittest.main()
