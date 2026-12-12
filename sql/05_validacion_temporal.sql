-- Comparación retrospectiva entre cohortes. Ejecutar desde la raíz:
-- sqlite3 datos/derivados/cafe.sqlite < sql/05_validacion_temporal.sql
-- Unidad de evaluación: suma de pagos registrados de pólizas con importe informado.
.bail on
BEGIN;
DROP VIEW IF EXISTS validacion_temporal_cafe;
CREATE VIEW validacion_temporal_cafe AS
WITH por_estado AS (
    SELECT anio, uf, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           sum(indemnizacion_centavos) AS pagos_ct,
           sum(suma_asegurada_centavos) FILTER (WHERE indemnizacion_centavos IS NOT NULL) AS capital_informadas_ct,
           sum(suma_asegurada_centavos) FILTER (WHERE indemnizacion_centavos > 0) AS capital_positivas_ct
    FROM polizas_cafe
    WHERE anio BETWEEN 2021 AND 2024
    GROUP BY anio, uf
), por_anio AS (
    SELECT anio, 'BRASIL' AS uf, sum(polizas) AS polizas, sum(informadas) AS informadas,
           sum(positivas) AS positivas, sum(pagos_ct) AS pagos_ct,
           sum(capital_informadas_ct) AS capital_informadas_ct,
           sum(capital_positivas_ct) AS capital_positivas_ct
    FROM por_estado GROUP BY anio
), ajuste AS (
    -- Para probar el año t, combinar las observaciones de 2021 hasta t-1.
    -- Ambos métodos se ajustan en Brasil y se aplican también a cada estado.
    SELECT prueba.anio, min(hist.anio) AS primer_anio_ajuste, max(hist.anio) AS ultimo_anio_ajuste,
           sum(hist.informadas) AS informadas_ajuste,
           1.0 * sum(hist.pagos_ct) / nullif(sum(hist.informadas), 0) AS fijo_ct,
           1.0 * sum(hist.positivas) / nullif(sum(hist.informadas), 0) AS q,
           1.0 * sum(hist.pagos_ct) / nullif(sum(hist.capital_positivas_ct), 0) AS r
    FROM por_anio AS prueba JOIN por_anio AS hist ON hist.anio < prueba.anio
    GROUP BY prueba.anio
), zonas AS (
    SELECT * FROM por_estado UNION ALL SELECT * FROM por_anio
), comparacion AS (
    -- Solo se evalúan predicciones en contratos con resultado observable.
    -- Sin etiquetas, incluso el total estimado para la comparación queda NULL.
    SELECT z.*, a.primer_anio_ajuste, a.ultimo_anio_ajuste, a.informadas_ajuste, a.q, a.r, a.fijo_ct,
           CASE WHEN z.informadas > 0 THEN a.fijo_ct * z.informadas END AS estimado_fijo_ct,
           a.q * a.r * z.capital_informadas_ct AS estimado_capital_ct
    FROM zonas z JOIN ajuste a ON a.anio = z.anio
)
SELECT anio, uf, primer_anio_ajuste, ultimo_anio_ajuste, informadas_ajuste,
       polizas, informadas, positivas, 100.0 * informadas / polizas AS cobertura_pct,
       fijo_ct / 100.0 AS fijo_ajuste_brl_por_poliza,
       q AS frecuencia_ajuste, r AS severidad_ajuste_sobre_capital,
       1.0 * positivas / nullif(informadas, 0) AS frecuencia_observada,
       1.0 * pagos_ct / nullif(capital_positivas_ct, 0) AS severidad_observada_sobre_capital,
       pagos_ct / 100.0 AS observado_brl, estimado_fijo_ct / 100.0 AS estimado_fijo_brl,
       estimado_capital_ct / 100.0 AS estimado_capital_brl,
       (estimado_fijo_ct - pagos_ct) / 100.0 AS error_fijo_brl,
       (estimado_capital_ct - pagos_ct) / 100.0 AS error_capital_brl,
       100.0 * (estimado_fijo_ct - pagos_ct) / nullif(pagos_ct, 0) AS error_fijo_pct,
       100.0 * (estimado_capital_ct - pagos_ct) / nullif(pagos_ct, 0) AS error_capital_pct
FROM comparacion;
COMMIT;

.headers on
.mode csv
.once resultados/validacion_temporal_cafe.csv
SELECT anio, uf, primer_anio_ajuste, ultimo_anio_ajuste, informadas_ajuste, polizas, informadas, positivas,
       round(cobertura_pct, 2) AS cobertura_pct,
       round(100 * frecuencia_ajuste, 2) AS frecuencia_ajuste_pct,
       round(100 * frecuencia_observada, 2) AS frecuencia_observada_pct,
       round(100 * severidad_ajuste_sobre_capital, 2) AS severidad_ajuste_pct_capital,
       round(100 * severidad_observada_sobre_capital, 2) AS severidad_observada_pct_capital,
       round(observado_brl, 2) AS observado_brl,
       round(estimado_fijo_brl, 2) AS estimado_fijo_brl, round(estimado_capital_brl, 2) AS estimado_capital_brl,
       round(error_fijo_brl, 2) AS error_fijo_brl, round(error_capital_brl, 2) AS error_capital_brl,
       round(error_fijo_pct, 2) AS error_fijo_pct, round(error_capital_pct, 2) AS error_capital_pct
FROM validacion_temporal_cafe
ORDER BY uf <> 'BRASIL', anio, uf;
