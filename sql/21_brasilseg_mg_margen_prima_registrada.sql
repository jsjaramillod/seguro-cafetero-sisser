-- Café, Brasilseg, Minas Gerais. Las cuatro filas usan la misma prima líquida media de la cohorte 2024.
-- Se puede editar la fila VALUES o vincular los parámetros. NULL conserva la carga ilustrativa respectiva.
WITH entrada(g, c, m) AS (
    VALUES (:gastos_pct, :comisiones_pct, :margen_pct)
),
cargas AS (
    SELECT coalesce(g, 15.0) AS gastos, coalesce(c, 10.0) AS comisiones, coalesce(m, 5.0) AS objetivo
    FROM entrada
),
control AS (
    SELECT *, round(gastos + comisiones + objetivo, 12) AS carga_total,
           CASE WHEN typeof(gastos) NOT IN ('real','integer') OR gastos NOT BETWEEN 0 AND 100
                  OR typeof(comisiones) NOT IN ('real','integer') OR comisiones NOT BETWEEN 0 AND 100
                  OR typeof(objetivo) NOT IN ('real','integer') OR objetivo NOT BETWEEN 0 AND 100
                    THEN 'Usa porcentajes numéricos entre 0 y 100.'
                WHEN round(gastos + comisiones + objetivo, 12) >= 100
                    THEN 'La suma de gastos, comisiones y margen objetivo debe ser menor que 100 %.'
                ELSE 'OK' END AS estado
    FROM cargas
),
base AS (
    SELECT polizas, guiones, pagos_informados_ct / 100.0 AS conocidos, primas_ct / 100.0 AS registradas
    FROM base_prima_pura_brasilseg_mg_2024
),
-- Los importes de escenario proceden de las vistas anteriores y conservan su precisión.
reglas AS (
    SELECT regla, frecuencia_guiones_pct, pago_medio_comun_brl, indemnizaciones_esperadas_brl
    FROM prima_por_regla_brasilseg_mg_2024
),
escenarios(orden, escenario, frecuencia, media, indemnizaciones) AS (
    SELECT 1, 'piso_sin_pagos', 0.0, r.pago_medio_comun_brl, b.conocidos
    FROM base AS b CROSS JOIN reglas AS r WHERE r.regla = 'ultimo_anio'
    UNION ALL
    SELECT 2, 'referencia_2023', frecuencia_guiones_pct, pago_medio_comun_brl, indemnizaciones_esperadas_brl
    FROM reglas WHERE regla = 'ultimo_anio'
    UNION ALL
    SELECT 3, 'historico_acumulado', frecuencia_guiones_pct, pago_medio_comun_brl, indemnizaciones_esperadas_brl
    FROM reglas WHERE regla = 'historico_acumulado'
    UNION ALL
    SELECT 4, 'estres_2021', frecuencia_ref_pct, pago_medio_positivo_ref_brl, indemnizaciones_totales_esperadas_brl
    FROM referencias_historicas_brasilseg_mg_2024 WHERE anio_referencia = 2021
),
cartera AS (
    SELECT e.*, b.*, v.*, b.registradas / nullif(b.polizas, 0) AS precio,
           e.indemnizaciones / nullif(b.polizas, 0) AS pura,
           CASE WHEN estado = 'OK' THEN (100.0 - carga_total) / 100.0 END AS fraccion_para_pagos,
           CASE WHEN estado = 'OK' THEN b.registradas * (1 - (gastos + comisiones) / 100.0) - e.indemnizaciones
                END AS margen_cartera
    FROM escenarios AS e CROSS JOIN base AS b CROSS JOIN control AS v
),
comparacion AS (
    SELECT *, pura / nullif(fraccion_para_pagos, 0) AS requerida,
           registradas * fraccion_para_pagos AS pagos_maximos
    FROM cartera
),
umbrales AS (
    SELECT *, CASE WHEN pagos_maximos >= conocidos AND guiones > 0 AND media > 0
                   THEN min(1.0 * guiones, (pagos_maximos - conocidos) / media) END AS pagos_guiones_maximos
    FROM comparacion
)
SELECT escenario, estado, polizas, guiones, round(precio, 2) AS prima_liquida_registrada_brl_por_poliza,
       round(pura, 2) AS prima_pura_brl_por_poliza, gastos AS gastos_pct, comisiones AS comisiones_pct,
       objetivo AS margen_objetivo_pct, round(requerida, 2) AS prima_comercial_requerida_brl_por_poliza,
       round(requerida - precio, 2) AS requerida_menos_registrada_brl_por_poliza,
       round(margen_cartera / nullif(polizas, 0), 2) AS margen_escenario_brl_por_poliza,
       round(100.0 * margen_cartera / nullif(registradas, 0), 4) AS margen_escenario_pct,
       CASE WHEN estado = 'OK' THEN indemnizaciones <= pagos_maximos END AS cumple_objetivo,
       round(pagos_maximos / nullif(polizas, 0), 2) AS prima_pura_maxima_para_objetivo_brl_por_poliza,
       round(pagos_maximos - conocidos, 2) AS presupuesto_para_guiones_brl,
       round(frecuencia, 4) AS frecuencia_escenario_pct, round(media, 2) AS pago_medio_si_paga_brl,
       round(100.0 * pagos_guiones_maximos / nullif(guiones, 0), 4) AS frecuencia_maxima_para_objetivo_pct,
       cast(pagos_guiones_maximos AS integer) AS max_polizas_con_guion_que_pagan
FROM umbrales
ORDER BY orden;
