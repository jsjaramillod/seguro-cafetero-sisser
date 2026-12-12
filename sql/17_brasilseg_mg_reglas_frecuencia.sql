-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/17_brasilseg_mg_reglas_frecuencia.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS reglas_frecuencia_brasilseg_mg;
CREATE VIEW reglas_frecuencia_brasilseg_mg AS
WITH cohortes AS (
    SELECT anio, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           sum(indemnizacion_centavos) AS pagos_ct
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG'
      AND anio BETWEEN 2021 AND 2024
    GROUP BY anio
), ajuste AS (
    -- Las dos ventanas terminan el año anterior al evaluado.
    SELECT cohortes.*,
           sum(informadas) OVER anterior AS informadas_anterior,
           sum(positivas) OVER anterior AS positivas_anterior,
           sum(informadas) OVER historico AS informadas_acumuladas,
           sum(positivas) OVER historico AS positivas_acumuladas,
           sum(pagos_ct) OVER historico AS pagos_acumulados_ct
    FROM cohortes
    WINDOW anterior  AS (ORDER BY anio RANGE BETWEEN 1 PRECEDING AND 1 PRECEDING),
           historico AS (ORDER BY anio RANGE BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)
), reglas(regla) AS (
    VALUES ('ultimo_anio'), ('historico_acumulado')
), muestras AS (
    SELECT anio AS anio_evaluado, regla, polizas, informadas, positivas, pagos_ct,
           CASE regla WHEN 'ultimo_anio' THEN informadas_anterior ELSE informadas_acumuladas END AS informadas_ajuste,
           CASE regla WHEN 'ultimo_anio' THEN positivas_anterior ELSE positivas_acumuladas END AS positivas_ajuste,
           -- Un mismo pago medio para ambas reglas en cada evaluación, ponderado por pagos positivos.
           pagos_acumulados_ct / (100.0 * nullif(positivas_acumuladas, 0)) AS pago_medio_comun_brl
    FROM ajuste CROSS JOIN reglas
    WHERE anio BETWEEN 2022 AND 2024
), frecuencias AS (
    SELECT muestras.*, 1.0 * positivas_ajuste / nullif(informadas_ajuste, 0) AS frecuencia_estimada,
           1.0 * positivas / nullif(informadas, 0) AS frecuencia_observada
    FROM muestras
), estimaciones AS (
    SELECT frecuencias.*, informadas * frecuencia_estimada AS positivas_estimadas,
           informadas * frecuencia_estimada * pago_medio_comun_brl AS importe_estimado_brl,
           pagos_ct / 100.0 AS importe_observado_brl
    FROM frecuencias
)
SELECT anio_evaluado, regla, informadas_ajuste, positivas_ajuste, polizas, informadas, positivas,
       100.0 * frecuencia_observada AS frecuencia_observada_pct, 100.0 * frecuencia_estimada AS frecuencia_estimada_pct,
       100.0 * (frecuencia_estimada - frecuencia_observada) AS error_frecuencia_pp,
       positivas_estimadas, positivas_estimadas - positivas AS error_numero_pagos,
       pago_medio_comun_brl, importe_estimado_brl, importe_observado_brl,
       importe_estimado_brl - importe_observado_brl AS error_importe_brl,
       -- Valora exclusivamente el error de conteo al pago medio común.
       (positivas_estimadas - positivas) * pago_medio_comun_brl AS error_solo_frecuencia_brl
FROM estimaciones;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_reglas_frecuencia_2022_2024.csv
SELECT anio_evaluado, regla, informadas_ajuste, positivas_ajuste, polizas, informadas, positivas,
       round(frecuencia_observada_pct, 4) AS frecuencia_observada_pct,
       round(frecuencia_estimada_pct, 4) AS frecuencia_estimada_pct,
       round(error_frecuencia_pp, 4) AS error_frecuencia_pp, round(positivas_estimadas, 4) AS positivas_estimadas,
       round(error_numero_pagos, 4) AS error_numero_pagos, round(pago_medio_comun_brl, 2) AS pago_medio_comun_brl,
       round(importe_estimado_brl, 2) AS importe_estimado_brl, round(importe_observado_brl, 2) AS importe_observado_brl,
       round(error_importe_brl, 2) AS error_importe_brl, round(error_solo_frecuencia_brl, 2) AS error_solo_frecuencia_brl
FROM reglas_frecuencia_brasilseg_mg
ORDER BY anio_evaluado, regla DESC;
