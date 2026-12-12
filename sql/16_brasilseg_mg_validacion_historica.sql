-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/16_brasilseg_mg_validacion_historica.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS validacion_historica_brasilseg_mg;
CREATE VIEW validacion_historica_brasilseg_mg AS
WITH cohortes AS (
    SELECT anio, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           sum(indemnizacion_centavos) AS pagos_ct
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG'
      AND anio BETWEEN 2021 AND 2024
    GROUP BY anio
), tasas AS (
    SELECT cohortes.*, 1.0 * positivas / nullif(informadas, 0) AS frecuencia,
           pagos_ct / (100.0 * nullif(positivas, 0)) AS media_brl
    FROM cohortes
), pares AS (
    -- Una referencia por fila. Solo las informadas de la cohorte posterior
    -- aportan exposición al cálculo del error, incluidos sus ceros explícitos.
    SELECT r.anio AS anio_referencia, e.anio AS anio_evaluado,
           r.polizas AS polizas_ref, r.informadas AS informadas_ref, r.positivas AS positivas_ref,
           e.polizas AS polizas_eval, e.informadas AS informadas_eval, e.positivas AS positivas_eval,
           100.0 * e.informadas / e.polizas AS cobertura_eval_pct,
           100.0 * r.frecuencia AS frecuencia_ref_pct, 100.0 * e.frecuencia AS frecuencia_eval_pct,
           r.media_brl AS media_ref_brl, e.media_brl AS media_eval_brl,
           r.frecuencia * e.informadas AS positivas_estimadas,
           -- Frecuencia por pago medio positivo = pagos de referencia / informadas de referencia.
           e.informadas * r.pagos_ct / (100.0 * nullif(r.informadas, 0)) AS pago_estimado_brl,
           e.pagos_ct / 100.0 AS pago_observado_brl
    FROM tasas r JOIN tasas e ON r.anio < e.anio
    WHERE e.informadas > 0
)
SELECT pares.*, frecuencia_ref_pct - frecuencia_eval_pct AS error_frecuencia_pp,
       media_ref_brl - media_eval_brl AS error_media_brl,
       pago_estimado_brl - pago_observado_brl AS error_total_brl,
       100.0 * (pago_estimado_brl - pago_observado_brl) / nullif(pago_observado_brl, 0) AS error_total_pct,
       -- Reparto simétrico del error monetario en las pólizas evaluadas.
       (positivas_estimadas - positivas_eval) * (media_ref_brl + media_eval_brl) / 2.0 AS aporte_frecuencia_brl,
       (media_ref_brl - media_eval_brl) * (positivas_estimadas + positivas_eval) / 2.0 AS aporte_media_brl
FROM pares;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_validacion_historica.csv
SELECT anio_referencia, anio_evaluado, polizas_ref, informadas_ref, positivas_ref,
       polizas_eval, informadas_eval, positivas_eval, round(cobertura_eval_pct, 4) AS cobertura_eval_pct,
       round(frecuencia_ref_pct, 4) AS frecuencia_ref_pct, round(frecuencia_eval_pct, 4) AS frecuencia_eval_pct,
       round(error_frecuencia_pp, 4) AS error_frecuencia_pp,
       round(media_ref_brl, 2) AS media_ref_brl, round(media_eval_brl, 2) AS media_eval_brl,
       round(error_media_brl, 2) AS error_media_brl, round(positivas_estimadas, 4) AS positivas_estimadas,
       round(pago_estimado_brl, 2) AS pago_estimado_brl, round(pago_observado_brl, 2) AS pago_observado_brl,
       round(error_total_brl, 2) AS error_total_brl, round(error_total_pct, 4) AS error_total_pct,
       round(aporte_frecuencia_brl, 2) AS aporte_frecuencia_brl, round(aporte_media_brl, 2) AS aporte_media_brl
FROM validacion_historica_brasilseg_mg
ORDER BY anio_evaluado, anio_referencia;
