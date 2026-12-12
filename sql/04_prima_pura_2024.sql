-- Prima pura de escenario en R$ por póliza de café contratada en 2024.
-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/04_prima_pura_2024.sql
-- En una base anterior a este hito, ejecutar primero sql/reconstruir.sql.
.bail on
BEGIN;
DROP VIEW IF EXISTS prima_pura_cafe_2024;
CREATE VIEW prima_pura_cafe_2024 AS
WITH estados AS (
    SELECT uf, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones,
           sum(indemnizacion_centavos) AS pagos_informados_ct,
           sum(suma_asegurada_centavos) AS capital_total_ct,
           sum(CASE WHEN indemnizacion_centavos > 0 THEN suma_asegurada_centavos ELSE 0 END) AS capital_positivas_ct,
           sum(CASE WHEN indemnizacion_original = '-' THEN suma_asegurada_centavos ELSE 0 END) AS capital_guiones_ct
    FROM polizas_cafe WHERE anio = 2024
    GROUP BY uf
), brasil AS (
    SELECT 'BRASIL' AS uf, sum(polizas) AS polizas, sum(informadas) AS informadas,
           sum(positivas) AS positivas, sum(guiones) AS guiones,
           sum(pagos_informados_ct) AS pagos_informados_ct, sum(capital_total_ct) AS capital_total_ct,
           sum(capital_positivas_ct) AS capital_positivas_ct, sum(capital_guiones_ct) AS capital_guiones_ct
    FROM estados HAVING count(*) > 0
), zonas AS (
    SELECT * FROM estados UNION ALL SELECT * FROM brasil
), factores(escenario, factor_frecuencia, factor_severidad) AS (
    -- Los factores multiplican las referencias nacionales de 2024 solo para los guiones.
    VALUES ('sin_pago_guiones',  0.0, 1.0),
           ('frecuencia_mitad', 0.5, 1.0),
           ('referencia',       1.0, 1.0),
           ('severidad_mas_25', 1.0, 1.25)
), supuestos AS (
    -- q: frecuencia de pago entre pólizas informadas. r: pago como fracción
    -- de la suma asegurada, ponderado por capital entre las pólizas positivas.
    SELECT escenario, factor_frecuencia * positivas / nullif(informadas, 0) AS q,
           factor_severidad * pagos_informados_ct / nullif(capital_positivas_ct, 0) AS r
    FROM factores CROSS JOIN brasil
), costos AS (
    SELECT zonas.*, escenario, q, r,
           CASE WHEN q = 0 OR guiones = 0 THEN 0.0
                ELSE q * r * capital_guiones_ct END AS pago_sup_guiones_ct
    FROM zonas CROSS JOIN supuestos
)
SELECT uf, escenario, polizas, informadas, positivas, guiones,
       100.0 * informadas / polizas AS porcentaje_con_importe,
       pagos_informados_ct / 100.0 AS pagos_informados_brl,
       capital_total_ct / 100.0 AS suma_asegurada_brl,
       capital_guiones_ct / 100.0 AS suma_asegurada_guiones_brl,
       q AS probabilidad_pago_guion, r AS fraccion_capital_si_paga,
       pago_sup_guiones_ct / 100.0 AS pago_sup_guiones_brl,
       -- Si ninguna póliza informa un importe, pagos_informados_brl conserva NULL.
       -- La suma de contribuciones observadas a la cuenta del escenario parte de cero.
       (coalesce(pagos_informados_ct, 0) + pago_sup_guiones_ct) / (100.0 * polizas) AS prima_pura_brl_por_poliza,
       100.0 * (coalesce(pagos_informados_ct, 0) + pago_sup_guiones_ct) / capital_total_ct AS tasa_pura_pct_suma_asegurada,
       pago_sup_guiones_ct / (100.0 * polizas) AS aumento_sobre_piso_brl_por_poliza
FROM costos;
COMMIT;

-- Comparación en una fila por estado. El total nacional usa las 9.527 pólizas.
-- La vista conserva los parámetros y los cálculos sin redondear.
.headers on
.mode csv
.once resultados/prima_pura_cafe_2024_por_estado.csv
SELECT uf, polizas, informadas, positivas, guiones, round(porcentaje_con_importe, 2) AS pct_con_importe,
       round(pagos_informados_brl, 2) AS pagos_informados_brl,
       round(suma_asegurada_guiones_brl, 2) AS suma_asegurada_guiones_brl,
       round(max(prima_pura_brl_por_poliza) FILTER (WHERE escenario = 'sin_pago_guiones'), 2) AS sin_pago_brl_por_poliza,
       round(max(prima_pura_brl_por_poliza) FILTER (WHERE escenario = 'frecuencia_mitad'), 2) AS frecuencia_mitad_brl_por_poliza,
       round(max(prima_pura_brl_por_poliza) FILTER (WHERE escenario = 'referencia'), 2) AS referencia_brl_por_poliza,
       round(max(prima_pura_brl_por_poliza) FILTER (WHERE escenario = 'severidad_mas_25'), 2) AS severidad_mas_25_brl_por_poliza,
       round(max(aumento_sobre_piso_brl_por_poliza) FILTER (WHERE escenario = 'referencia'), 2) AS aumento_referencia_sobre_piso_brl_por_poliza
FROM prima_pura_cafe_2024
GROUP BY uf, polizas, informadas, positivas, guiones, porcentaje_con_importe, pagos_informados_brl, suma_asegurada_guiones_brl
ORDER BY uf = 'BRASIL', polizas DESC, uf;
