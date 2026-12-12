-- Seguro de café de Brasilseg, Minas Gerais, cohorte 2024. Cada ejecución devuelve una cotización.
-- En un editor de SQLite puedes sustituir la línea VALUES por VALUES (30, NULL, 15, 10, 5).
-- Orden: % de guiones con pago, R$ medios si paga, % gastos, % comisiones, % margen objetivo.
-- NULL conserva el supuesto de referencia de esa columna. Los tres porcentajes comerciales son sobre el precio final.
WITH entrada(f, s, g, c, m) AS (
    VALUES (:frecuencia_pct, :pago_medio_brl, :gastos_pct, :comisiones_pct, :margen_pct)
),
base AS (
    SELECT b.polizas, b.guiones, b.pagos_conocidos_brl AS conocidos, b.primas_liquidas_brl AS registradas,
           coalesce(e.f,b.frecuencia_guiones_pct) AS frecuencia, coalesce(e.s,b.pago_medio_comun_brl) AS media,
           coalesce(e.g,15.0) AS gastos, coalesce(e.c,10.0) AS comisiones, coalesce(e.m,5.0) AS objetivo
    FROM prima_por_regla_brasilseg_mg_2024 AS b CROSS JOIN entrada AS e WHERE b.regla='ultimo_anio'
),
control AS (
    SELECT *, round(gastos+comisiones+objetivo,12) AS carga_total,
           CASE WHEN typeof(frecuencia) NOT IN ('integer','real') OR frecuencia NOT BETWEEN 0 AND 100
                    THEN 'La frecuencia debe ser un número entre 0 y 100.'
                WHEN typeof(media) NOT IN ('integer','real') OR media NOT BETWEEN 0 AND 1.7976931348623157e308
                    THEN 'El pago medio debe ser un importe finito mayor o igual que cero.'
                WHEN typeof(gastos) NOT IN ('integer','real') OR gastos NOT BETWEEN 0 AND 100
                    THEN 'Los gastos deben ser un porcentaje entre 0 y 100.'
                WHEN typeof(comisiones) NOT IN ('integer','real') OR comisiones NOT BETWEEN 0 AND 100
                    THEN 'Las comisiones deben ser un porcentaje entre 0 y 100.'
                WHEN typeof(objetivo) NOT IN ('integer','real') OR objetivo NOT BETWEEN 0 AND 100
                    THEN 'El margen objetivo debe ser un porcentaje entre 0 y 100.'
                WHEN round(gastos+comisiones+objetivo,12)>=100
                    THEN 'La suma de gastos, comisiones y margen debe ser inferior al 100 %.'
                WHEN polizas<=0 OR registradas<=0 THEN 'Falta exposición o prima registrada positiva.'
                ELSE 'OK' END AS control_entrada
    FROM base
),
costos AS (
    SELECT *, CASE WHEN control_entrada='OK' THEN conocidos+guiones*(frecuencia/100.0)*media END AS indemnizaciones
    FROM control
),
medidas AS (
    SELECT *, indemnizaciones / polizas AS pura, registradas / polizas AS precio_registrado,
           (100.0-carga_total)/100.0 AS fraccion_para_pagos,
           100.0-gastos-comisiones-(indemnizaciones/registradas)*100.0 AS margen_estimado
    FROM costos
),
cotizacion AS (
    SELECT *, pura/nullif(fraccion_para_pagos,0) AS comercial
    FROM medidas
),
salida AS (
    SELECT *, CASE WHEN control_entrada<>'OK' THEN control_entrada
                   WHEN comercial IS NULL OR comercial>1.7976931348623157e308 OR indemnizaciones>1.7976931348623157e308
                     THEN 'El importe excede el rango de cálculo.'
                   ELSE 'OK' END AS estado
    FROM cotizacion
)
SELECT estado,
       CASE WHEN estado='OK' THEN round(pura,2) END AS prima_pura_brl,
       CASE WHEN estado='OK' THEN round(comercial,2) END AS prima_comercial_brl,
       round(precio_registrado,2) AS prima_registrada_brl,
       CASE WHEN estado='OK' THEN round(comercial-precio_registrado,2) END AS brecha_precio_brl,
       CASE WHEN estado='OK' THEN round(margen_estimado,4) END AS margen_al_precio_registrado_pct,
       CASE WHEN estado='OK' THEN indemnizaciones<=registradas*fraccion_para_pagos END AS cumple_objetivo,
       frecuencia AS frecuencia_guiones_pct, media AS pago_medio_brl,
       gastos AS gastos_pct, comisiones AS comisiones_pct, objetivo AS margen_objetivo_pct,
       polizas, guiones, conocidos AS pagos_conocidos_brl,
       CASE WHEN estado='OK' THEN round(indemnizaciones,2) END AS indemnizaciones_esperadas_brl
FROM salida;
