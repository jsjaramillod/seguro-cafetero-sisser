-- Desde la raíz del proyecto, con la vista de referencias anuales del hito anterior:
-- sqlite3 datos/derivados/cafe.sqlite < sql/14_brasilseg_mg_cruce_frecuencia_pago_medio.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS cruce_frecuencia_pago_medio_brasilseg_mg_2024;
CREATE VIEW cruce_frecuencia_pago_medio_brasilseg_mg_2024 AS
WITH cruces AS (
    -- Cada fila de f fija la frecuencia entre informadas. Cada fila de m
    -- fija el pago medio entre positivas. Tres años por tres años dan nueve pares.
    SELECT f.anio_referencia AS anio_frecuencia, m.anio_referencia AS anio_pago_medio,
           f.frecuencia_ref_pct, m.pago_medio_positivo_ref_brl,
           f.guiones_2024, f.guiones_con_pago_esperados, m.guiones_requeridos_a_esa_media,
           f.indemnizaciones_informadas_2024_brl, f.primas_liquidas_2024_brl,
           f.guiones_con_pago_esperados * m.pago_medio_positivo_ref_brl AS pago_esperado_guiones_brl
    FROM referencias_historicas_brasilseg_mg_2024 AS f
    CROSS JOIN referencias_historicas_brasilseg_mg_2024 AS m
), totales AS (
    -- Los pagos informados de 2024 se suman una sola vez en cada escenario.
    SELECT cruces.*, indemnizaciones_informadas_2024_brl + pago_esperado_guiones_brl
                      AS indemnizaciones_totales_esperadas_brl
    FROM cruces
)
SELECT totales.*,
       indemnizaciones_totales_esperadas_brl - primas_liquidas_2024_brl AS diferencia_sobre_primas_brl,
       100.0 * indemnizaciones_totales_esperadas_brl / nullif(primas_liquidas_2024_brl, 0)
           AS indemnizaciones_sobre_primas_pct,
       indemnizaciones_totales_esperadas_brl >= primas_liquidas_2024_brl AS alcanza_primas
FROM totales;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_cruce_frecuencia_pago_medio_2024.csv
SELECT anio_frecuencia, anio_pago_medio,
       round(frecuencia_ref_pct, 4) AS frecuencia_ref_pct,
       round(pago_medio_positivo_ref_brl, 2) AS pago_medio_positivo_ref_brl,
       guiones_2024, round(guiones_con_pago_esperados, 4) AS guiones_con_pago_esperados,
       guiones_requeridos_a_esa_media, indemnizaciones_informadas_2024_brl,
       round(pago_esperado_guiones_brl, 2) AS pago_esperado_guiones_brl,
       round(indemnizaciones_totales_esperadas_brl, 2) AS indemnizaciones_totales_esperadas_brl,
       primas_liquidas_2024_brl, round(diferencia_sobre_primas_brl, 2) AS diferencia_sobre_primas_brl,
       round(indemnizaciones_sobre_primas_pct, 4) AS indemnizaciones_sobre_primas_pct, alcanza_primas
FROM cruce_frecuencia_pago_medio_brasilseg_mg_2024
ORDER BY anio_frecuencia, anio_pago_medio;
