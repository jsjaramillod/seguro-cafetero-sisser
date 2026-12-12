-- ¿Qué proporción de la cohorte tiene un importe de indemnización informado?
-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/02_calidad_indemnizaciones.sql
.bail on
-- COUNT(indemnizacion_centavos) incluye los ceros. Su denominador es la cohorte completa.
.headers on
.mode csv
.once resultados/calidad_indemnizaciones_por_anio.csv
SELECT anio,
       count(*) AS polizas,
       count(*) FILTER (WHERE indemnizacion_centavos > 0) AS con_pago_positivo,
       count(*) FILTER (WHERE indemnizacion_centavos = 0) AS con_cero_explicito,
       count(*) FILTER (WHERE indemnizacion_centavos IS NULL) AS sin_importe,
       round(100.0 * count(indemnizacion_centavos) / count(*), 2) AS porcentaje_con_importe
FROM polizas_cafe
GROUP BY anio
ORDER BY anio;
