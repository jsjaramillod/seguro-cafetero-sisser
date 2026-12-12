-- Prima comercial por póliza y vigencia. Brasilseg, café, Minas Gerais, cohorte 2024.
-- En un editor se pueden sustituir las dos filas VALUES por (NULL, NULL) y (15, 10, 5).
-- Usar 15 para un 15 %. Los tres porcentajes se aplican a la prima comercial.
WITH riesgo_entrada(frecuencia_pct, pago_medio_brl) AS (
    VALUES (:frecuencia_pct, :pago_medio_brl)
),
cargas_entrada(gastos_pct, comisiones_pct, margen_pct) AS (
    VALUES (:gastos_pct, :comisiones_pct, :margen_pct)
),
riesgo AS (
    -- La misma exposición, indemnización conocida y referencia histórica que en el cotizador de prima pura.
    SELECT b.polizas, b.guiones, b.pagos_conocidos_brl,
           coalesce(e.frecuencia_pct, b.frecuencia_guiones_pct) AS frecuencia,
           coalesce(e.pago_medio_brl, b.pago_medio_comun_brl) AS media
    FROM prima_por_regla_brasilseg_mg_2024 AS b CROSS JOIN riesgo_entrada AS e
    WHERE b.regla = 'ultimo_anio'
),
costos AS (
    SELECT *, CASE
               WHEN typeof(frecuencia) NOT IN ('integer','real') OR frecuencia NOT BETWEEN 0 AND 100
                   THEN 'Frecuencia inválida. Usa un porcentaje entre 0 y 100.'
               WHEN typeof(media) NOT IN ('integer','real') OR media NOT BETWEEN 0 AND 1.7976931348623157e308
                   THEN 'Pago medio inválido. Usa un importe finito mayor o igual que cero.'
               ELSE 'OK' END AS estado_riesgo,
           pagos_conocidos_brl + (guiones * (frecuencia / 100.0)) * media AS indemnizaciones
    FROM riesgo
),
pura AS (
    SELECT *, CASE WHEN estado_riesgo = 'OK' AND indemnizaciones <= 1.7976931348623157e308
                   THEN indemnizaciones / nullif(polizas, 0) END AS prima_pura
    FROM costos
),
cargas AS (
    -- Estos tres valores iniciales son ilustrativos. Un cero explícito desactiva la carga.
    SELECT coalesce(gastos_pct, 15.0) AS g, coalesce(comisiones_pct, 10.0) AS c, coalesce(margen_pct, 5.0) AS m
    FROM cargas_entrada
),
pasos(orden, escenario, gastos, comisiones, margen) AS (
    SELECT 1, 'sin_cargas',           0.0, 0.0, 0.0
    UNION ALL SELECT 2, 'solo_gastos',         g, 0.0, 0.0 FROM cargas
    UNION ALL SELECT 3, 'gastos_y_comisiones', g,   c, 0.0 FROM cargas
    UNION ALL SELECT 4, 'cotizacion',          g,   c,   m FROM cargas
),
validacion AS (
    SELECT p.*, s.*, round(gastos + comisiones + margen, 12) AS carga_total,
           CASE
               WHEN estado_riesgo <> 'OK' THEN estado_riesgo
               WHEN prima_pura IS NULL THEN 'No se pudo calcular una prima pura finita.'
               WHEN typeof(gastos) NOT IN ('integer','real') OR gastos NOT BETWEEN 0 AND 100
                   THEN 'Gastos inválidos. Usa un porcentaje entre 0 y 100.'
               WHEN typeof(comisiones) NOT IN ('integer','real') OR comisiones NOT BETWEEN 0 AND 100
                   THEN 'Comisiones inválidas. Usa un porcentaje entre 0 y 100.'
               WHEN typeof(margen) NOT IN ('integer','real') OR margen NOT BETWEEN 0 AND 100
                   THEN 'Margen inválido. Usa un porcentaje entre 0 y 100.'
               WHEN round(gastos + comisiones + margen, 12) >= 100
                   THEN 'La suma de gastos, comisiones y margen debe ser menor que 100 %.'
               ELSE 'OK'
           END AS estado_base
    FROM pura AS p CROSS JOIN pasos AS s
),
precio AS (
    SELECT *, CASE WHEN estado_base = 'OK' THEN prima_pura / ((100.0 - carga_total) / 100.0) END AS comercial
    FROM validacion
),
salida AS (
    SELECT *, CASE WHEN comercial > 1.7976931348623157e308 THEN 'La prima comercial excede el rango de SQLite.'
                   ELSE estado_base END AS estado
    FROM precio
)
SELECT escenario, estado, round(prima_pura, 2) AS prima_pura_brl_por_poliza,
       gastos AS gastos_pct, comisiones AS comisiones_pct, margen AS margen_pct,
       CASE WHEN estado = 'OK' THEN round(comercial, 2) END AS prima_comercial_brl_por_poliza,
       CASE WHEN estado = 'OK' THEN round(comercial * (gastos / 100.0), 2) END AS gastos_brl_por_poliza,
       CASE WHEN estado = 'OK' THEN round(comercial * (comisiones / 100.0), 2) END AS comisiones_brl_por_poliza,
       CASE WHEN estado = 'OK' THEN round(comercial * (margen / 100.0), 2) END AS margen_brl_por_poliza,
       CASE WHEN estado = 'OK' THEN round(comercial - prima_pura, 2) END AS recargo_total_brl_por_poliza,
       frecuencia AS frecuencia_guiones_pct, media AS pago_medio_si_paga_brl
FROM salida
ORDER BY orden;
