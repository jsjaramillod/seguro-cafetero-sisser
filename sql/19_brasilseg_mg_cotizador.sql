-- Cotizador de prima pura por póliza y vigencia. Café, Brasilseg, Minas Gerais, cohorte 2024.
-- Para incluir gastos, comisiones y margen, abrir sql/20_brasilseg_mg_cotizador_comercial.sql.
-- En SQLite puedes vincular los dos parámetros o editar únicamente la fila VALUES.
-- Por ejemplo, VALUES (10.0, 100000.0) supone un 10 % de pagos y R$ 100.000 por pago.
-- NULL en cualquiera de las dos posiciones conserva el supuesto histórico de esa columna.
WITH entrada(frecuencia_pct, pago_medio_brl) AS (
    VALUES (:frecuencia_pct, :pago_medio_brl)
),
reglas AS (
    SELECT regla, frecuencia_guiones_pct, pago_medio_comun_brl, prima_pura_brl_por_poliza
    FROM prima_por_regla_brasilseg_mg_2024
),
referencia AS (
    SELECT * FROM reglas WHERE regla = 'ultimo_anio'
),
escenarios(orden, escenario, frecuencia, media) AS (
    SELECT 1, 'personalizado', coalesce(e.frecuencia_pct, r.frecuencia_guiones_pct),
           coalesce(e.pago_medio_brl, r.pago_medio_comun_brl)
    FROM entrada AS e CROSS JOIN referencia AS r
    UNION ALL
    SELECT 2, 'referencia_2023', frecuencia_guiones_pct, pago_medio_comun_brl FROM referencia
    UNION ALL
    SELECT 3, 'piso_sin_pagos', 0.0, pago_medio_comun_brl FROM referencia
    UNION ALL
    SELECT 4, 'historico_acumulado', frecuencia_guiones_pct, pago_medio_comun_brl
    FROM reglas WHERE regla = 'historico_acumulado'
    UNION ALL
    SELECT 5, 'estres_2021', frecuencia_ref_pct, pago_medio_positivo_ref_brl
    FROM referencias_historicas_brasilseg_mg_2024 WHERE anio_referencia = 2021
),
base AS (
    SELECT e.*, b.polizas, b.guiones, b.pagos_informados_ct / 100.0 AS conocidos,
           r.prima_pura_brl_por_poliza AS prima_referencia,
           CASE
               WHEN typeof(frecuencia) NOT IN ('integer', 'real') OR frecuencia NOT BETWEEN 0 AND 100
                   THEN 'Error de frecuencia. Usa un número entre 0 y 100.'
               WHEN typeof(media) NOT IN ('integer', 'real') OR media NOT BETWEEN 0 AND 1.7976931348623157e308
                   THEN 'Error de pago medio. Usa un importe numérico finito mayor o igual que cero.'
               ELSE 'OK'
           END AS validacion
    FROM escenarios AS e CROSS JOIN base_prima_pura_brasilseg_mg_2024 AS b CROSS JOIN referencia AS r
),
costos AS (
    SELECT *, CASE WHEN validacion = 'OK' THEN guiones * (frecuencia / 100.0) END AS pagos_esperados
    FROM base
),
totales AS (
    SELECT *, pagos_esperados * media AS costo_guiones,
           conocidos + pagos_esperados * media AS costo_total
    FROM costos
),
cotizacion AS (
    SELECT *, CASE WHEN costo_total > 1.7976931348623157e308 THEN 'El importe excede el rango de SQLite.'
                   ELSE validacion END AS estado,
           costo_total / nullif(polizas, 0) AS prima
    FROM totales
)
-- Conservar la precisión histórica hasta la presentación, incluso en el número esperado de pagos.
SELECT escenario, estado, frecuencia AS frecuencia_guiones_pct, media AS pago_medio_si_paga_brl,
       polizas, guiones, conocidos AS pagos_conocidos_brl,
       CASE WHEN estado = 'OK' THEN round(pagos_esperados, 4) END AS guiones_con_pago_esperados,
       CASE WHEN estado = 'OK' THEN round(costo_guiones, 2) END AS pagos_esperados_guiones_brl,
       CASE WHEN estado = 'OK' THEN round(costo_total, 2) END AS indemnizaciones_esperadas_brl,
       CASE WHEN estado = 'OK' THEN round(prima, 2) END AS prima_pura_brl_por_poliza,
       CASE WHEN estado = 'OK' THEN round(prima - prima_referencia, 2) END AS cambio_vs_referencia_brl_por_poliza
FROM cotizacion
ORDER BY orden;
