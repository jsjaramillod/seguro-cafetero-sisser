-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/18_brasilseg_mg_prima_por_regla.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS prima_por_regla_brasilseg_mg_2024;
CREATE VIEW prima_por_regla_brasilseg_mg_2024 AS
WITH supuestos AS (
    -- La vista de validación calcula ambas frecuencias y la media con datos anteriores a 2024.
    -- En este hito solo se estima el importe de los guiones. Los pagos conocidos se suman después.
    SELECT r.regla, r.informadas_ajuste, r.positivas_ajuste,
           b.polizas, b.informadas, b.guiones, b.pagos_informados_ct / 100.0 AS pagos_conocidos_brl,
           b.primas_ct / 100.0 AS primas_liquidas_brl, r.pago_medio_comun_brl,
           1.0 * r.positivas_ajuste / nullif(r.informadas_ajuste, 0) AS frecuencia
    FROM reglas_frecuencia_brasilseg_mg AS r CROSS JOIN base_prima_pura_brasilseg_mg_2024 AS b
    WHERE r.anio_evaluado = 2024
), conteos AS (
    SELECT supuestos.*, guiones * frecuencia AS guiones_con_pago_esperados,
           max(0.0, primas_liquidas_brl - pagos_conocidos_brl) AS brecha_inicial_brl
    FROM supuestos
), costos AS (
    SELECT conteos.*, guiones_con_pago_esperados * pago_medio_comun_brl AS pago_esperado_guiones_brl,
           CASE WHEN brecha_inicial_brl = 0 THEN 0.0
                ELSE brecha_inicial_brl / nullif(pago_medio_comun_brl, 0) END AS umbral_continuo
    FROM conteos
), totales AS (
    SELECT costos.*, pagos_conocidos_brl + pago_esperado_guiones_brl AS indemnizaciones_esperadas_brl,
           -- Primer número entero de pagos suficiente para cubrir las primas.
           cast(umbral_continuo AS INTEGER) + (umbral_continuo > cast(umbral_continuo AS INTEGER))
               AS guiones_requeridos
    FROM costos
)
SELECT regla, polizas, informadas, guiones, positivas_ajuste, informadas_ajuste,
       100.0 * frecuencia AS frecuencia_guiones_pct, pago_medio_comun_brl, guiones_con_pago_esperados,
       pagos_conocidos_brl, pago_esperado_guiones_brl, indemnizaciones_esperadas_brl, primas_liquidas_brl,
       indemnizaciones_esperadas_brl / nullif(polizas, 0) AS prima_pura_brl_por_poliza,
       100.0 * indemnizaciones_esperadas_brl / nullif(primas_liquidas_brl, 0) AS indemnizaciones_sobre_primas_pct,
       indemnizaciones_esperadas_brl - primas_liquidas_brl AS diferencia_sobre_primas_brl,
       indemnizaciones_esperadas_brl >= primas_liquidas_brl AS alcanza_primas,
       guiones_requeridos, 100.0 * guiones_requeridos / nullif(guiones, 0) AS pct_guiones_requeridos,
       brecha_inicial_brl / nullif(guiones_con_pago_esperados, 0) AS pago_medio_equilibrio_brl
FROM totales;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_prima_por_regla_2024.csv
SELECT regla, polizas, informadas, guiones, positivas_ajuste, informadas_ajuste,
       round(frecuencia_guiones_pct, 4) AS frecuencia_guiones_pct, round(pago_medio_comun_brl, 2) AS pago_medio_comun_brl,
       round(guiones_con_pago_esperados, 4) AS guiones_con_pago_esperados, pagos_conocidos_brl,
       round(pago_esperado_guiones_brl, 2) AS pago_esperado_guiones_brl,
       round(indemnizaciones_esperadas_brl, 2) AS indemnizaciones_esperadas_brl, primas_liquidas_brl,
       round(prima_pura_brl_por_poliza, 2) AS prima_pura_brl_por_poliza,
       round(indemnizaciones_sobre_primas_pct, 4) AS indemnizaciones_sobre_primas_pct,
       round(diferencia_sobre_primas_brl, 2) AS diferencia_sobre_primas_brl,
       alcanza_primas, guiones_requeridos, round(pct_guiones_requeridos, 4) AS pct_guiones_requeridos,
       round(pago_medio_equilibrio_brl, 2) AS pago_medio_equilibrio_brl
FROM prima_por_regla_brasilseg_mg_2024
ORDER BY frecuencia_guiones_pct;
