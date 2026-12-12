-- Brasilseg, café, Minas Gerais. Un registro por código del predio y un total estatal de control.
-- Los municipios conservan sus primas y pagos observados. Solo se imputan importes a los guiones.
WITH entrada(g, c, m) AS (VALUES (:gastos_pct, :comisiones_pct, :margen_pct)),
cargas AS (
    SELECT coalesce(g,15.0) AS gastos, coalesce(c,10.0) AS comisiones, coalesce(m,5.0) AS objetivo FROM entrada
),
control AS (
    SELECT *, CASE
        WHEN typeof(gastos) NOT IN ('real','integer') OR gastos NOT BETWEEN 0 AND 100
          OR typeof(comisiones) NOT IN ('real','integer') OR comisiones NOT BETWEEN 0 AND 100
          OR typeof(objetivo) NOT IN ('real','integer') OR objetivo NOT BETWEEN 0 AND 100
            THEN 'Usa porcentajes numéricos entre 0 y 100.'
        WHEN round(gastos+comisiones+objetivo,12) >= 100 THEN 'La suma de cargas debe ser menor que 100 %.'
        ELSE 'OK' END AS validacion
    FROM cargas
),
localidad AS (
    SELECT CASE WHEN codigo_municipio IS NULL THEN 'sin_codigo' ELSE 'municipio' END AS nivel,
           codigo_municipio, coalesce(group_concat(DISTINCT municipio), 'Sin nombre') AS nombre,
           count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones,
           sum(prima_centavos) AS primas_ct, coalesce(sum(indemnizacion_centavos),0) AS pagos_conocidos_ct
    FROM polizas_cafe
    WHERE anio = 2024 AND uf = 'MG' AND aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS'
    GROUP BY codigo_municipio
),
ambitos AS (
    SELECT * FROM localidad
    UNION ALL
    SELECT 'estado', NULL, 'TOTAL MINAS GERAIS', sum(polizas), sum(informadas), sum(positivas),
           sum(guiones), sum(primas_ct), sum(pagos_conocidos_ct) FROM localidad
),
reglas AS (
    SELECT max(CASE WHEN regla='ultimo_anio' THEN frecuencia_guiones_pct END) AS frecuencia_ref,
           max(CASE WHEN regla='historico_acumulado' THEN frecuencia_guiones_pct END) AS frecuencia_acum,
           max(CASE WHEN regla='ultimo_anio' THEN pago_medio_comun_brl END) AS media_comun
    FROM prima_por_regla_brasilseg_mg_2024
),
costos AS (
    SELECT a.*, v.*, r.*,
           primas_ct/100.0 AS primas, pagos_conocidos_ct/100.0 AS conocidos,
           guiones * (frecuencia_ref/100.0) * media_comun AS imputado_ref,
           guiones * (frecuencia_acum/100.0) * media_comun AS imputado_acum
    FROM ambitos AS a CROSS JOIN control AS v CROSS JOIN reglas AS r
),
balance AS (
    SELECT *, CASE WHEN validacion='OK'
               THEN primas*((100.0-round(gastos+comisiones+objetivo,12))/100.0) - conocidos END AS antes_guiones,
           CASE WHEN validacion='OK' THEN 100.0-gastos-comisiones END AS pct_tras_gastos
    FROM costos
),
salida AS (
    SELECT *, antes_guiones - imputado_ref AS holgura_ref, antes_guiones - imputado_acum AS holgura_acum
    FROM balance
)
SELECT nivel, codigo_municipio, nombre, validacion, polizas, informadas, positivas, guiones,
       round(100.0*guiones/polizas,2) AS guiones_pct, primas AS prima_liquida_registrada_brl,
       conocidos AS pagos_conocidos_brl, gastos AS gastos_pct, comisiones AS comisiones_pct, objetivo AS margen_objetivo_pct,
       round(frecuencia_ref,4) AS frecuencia_referencia_pct, round(frecuencia_acum,4) AS frecuencia_acumulada_pct,
       round(media_comun,2) AS pago_medio_comun_brl, round(antes_guiones,2) AS holgura_antes_de_guiones_brl,
       round(imputado_ref,2) AS imputado_referencia_brl, round(imputado_acum,2) AS imputado_acumulado_brl,
       round(holgura_ref,2) AS holgura_referencia_brl, round(holgura_acum,2) AS holgura_acumulado_brl,
       round(imputado_acum-imputado_ref,2) AS reduccion_holgura_brl,
       round(pct_tras_gastos-100.0*(conocidos+imputado_ref)/nullif(primas,0),4) AS margen_referencia_pct,
       round(pct_tras_gastos-100.0*(conocidos+imputado_acum)/nullif(primas,0),4) AS margen_acumulado_pct,
       CASE WHEN validacion='OK' THEN holgura_ref >= 0 END AS cumple_referencia,
       CASE WHEN validacion='OK' THEN holgura_acum >= 0 END AS cumple_acumulado
FROM salida
-- El filtro opcional mantiene el total de la cartera sin recalcularlo sobre el municipio elegido.
WHERE :codigo_municipio IS NULL OR nivel='estado' OR codigo_municipio=cast(:codigo_municipio AS TEXT)
ORDER BY (nivel='estado') DESC, holgura_acum, codigo_municipio;
