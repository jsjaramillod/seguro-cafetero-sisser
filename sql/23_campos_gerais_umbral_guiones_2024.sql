-- Brasilseg, café, Campos Gerais (3111606), cohorte de contratación 2024.
-- :pago_medio_brl añade un supuesto propio. :ver_limites = 1 muestra la media máxima para cada conteo.
WITH RECURSIVE cartera AS (
    SELECT anio, codigo_municipio, prima_centavos, indemnizacion_centavos, indemnizacion_original
    FROM polizas_cafe WHERE aseguradora='BRASILSEG COMPANHIA DE SEGUROS'
      AND uf='MG' AND anio BETWEEN 2021 AND 2024
),
base AS (
    SELECT count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           count(*) FILTER (WHERE indemnizacion_original='-') AS guiones,
           sum(prima_centavos) AS primas_ct, sum(indemnizacion_centavos) AS conocidos_ct
    FROM cartera WHERE anio=2024 AND codigo_municipio='3111606'
),
presupuesto AS (
    -- El 70 % queda para indemnizaciones tras 15 % de gastos, 10 % de comisiones y 5 % de margen.
    -- La unidad interna es la décima de centavo. El presupuesto puede tener tres decimales en reales.
    SELECT *, 7*primas_ct - 10*conocidos_ct AS cupo_tc FROM base
),
conteos(k) AS (
    VALUES (0) UNION ALL SELECT k+1 FROM conteos WHERE k < (SELECT guiones FROM base)
),
positivos AS (
    SELECT 'campos_gerais' AS zona, anio, indemnizacion_centavos AS importe_ct
    FROM cartera WHERE codigo_municipio='3111606' AND indemnizacion_centavos > 0
    UNION ALL
    SELECT 'minas_gerais', anio, indemnizacion_centavos
    FROM cartera WHERE anio < 2024 AND indemnizacion_centavos > 0
),
-- Las medias publicadas se redondean solo al mostrar. Para el umbral se usa suma / número de positivos.
medias(zona, periodo, n_fuente, suma_ct, divisor, k_objetivo, propia) AS (
    SELECT zona, cast(anio AS TEXT), count(*), sum(importe_ct), count(*), NULL, NULL
    FROM positivos WHERE coalesce(:ver_limites,0)=0 GROUP BY zona, anio
    UNION ALL
    SELECT zona, '2021-2023', count(*), sum(importe_ct), count(*), NULL, NULL
    FROM positivos WHERE anio<2024 AND coalesce(:ver_limites,0)=0 GROUP BY zona
    UNION ALL
    SELECT 'personalizado', 'supuesto', NULL, NULL, NULL, NULL, :pago_medio_brl
    WHERE :pago_medio_brl IS NOT NULL AND coalesce(:ver_limites,0)=0
    UNION ALL
    -- División entera: mayor importe en centavos que permite al menos k pagos sin perder el objetivo.
    SELECT 'limite_por_conteo', '2024', NULL, cupo_tc / (10*k), 1, k, NULL
    FROM presupuesto CROSS JOIN conteos WHERE :ver_limites=1 AND k>0 AND cupo_tc>=0
),
escenarios AS (
    SELECT b.*, m.*, CASE WHEN zona='personalizado' THEN propia ELSE suma_ct / (100.0*divisor) END AS media_brl,
           CASE WHEN zona='personalizado' AND (typeof(propia) NOT IN ('integer','real')
                       OR propia<=0 OR propia>1.7976931348623157e308)
                THEN 'Usa un pago medio positivo y finito en reales.'
                WHEN cupo_tc<0 THEN 'Los pagos conocidos ya consumen el margen objetivo.'
                ELSE 'OK' END AS estado
    FROM presupuesto b CROSS JOIN medias m
),
umbrales AS (
    SELECT e.*, (SELECT max(k) FROM conteos
         WHERE e.estado='OK' AND (k=0
           OR (e.zona='personalizado' AND e.media_brl <= e.cupo_tc / (1000.0*nullif(k,0)))
           OR (e.zona<>'personalizado' AND 10*k*e.suma_ct <= e.cupo_tc*e.divisor))
    ) AS k_max
    FROM escenarios e
),
resultado AS (
    SELECT *, CASE WHEN k_max<guiones THEN k_max+1 END AS k_siguiente FROM umbrales
)
SELECT zona, periodo, n_fuente AS pagos_positivos_fuente, k_objetivo AS conteo_evaluado,
       estado, polizas, informadas, positivas, guiones, primas_ct/100.0 AS prima_liquida_brl,
       conocidos_ct/100.0 AS pagos_conocidos_brl, cupo_tc/1000.0 AS presupuesto_guiones_brl,
       CASE WHEN estado='OK' AND zona='personalizado' THEN media_brl
            WHEN estado='OK' THEN round(media_brl,2) END AS pago_medio_brl,
       k_max AS max_guiones_con_pago, round(100.0*k_max/nullif(guiones,0),2) AS pct_guiones_con_pago,
       round(75.0-((conocidos_ct/100.0+k_max*media_brl)/(primas_ct/100.0))*100,4) AS margen_con_maximo_pct,
       k_siguiente AS primer_conteo_bajo_objetivo,
       round(75.0-((conocidos_ct/100.0+k_siguiente*media_brl)/(primas_ct/100.0))*100,4) AS margen_con_uno_mas_pct
FROM resultado
ORDER BY CASE zona WHEN 'personalizado' THEN 1 WHEN 'campos_gerais' THEN 2 WHEN 'minas_gerais' THEN 3 ELSE 4 END,
         k_objetivo, CASE WHEN periodo='2021-2023' THEN 0 ELSE 1 END, periodo;
