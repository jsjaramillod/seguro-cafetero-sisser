-- Desde la raíz del proyecto:
-- sqlite3 datos/derivados/cafe.sqlite < sql/11_brasilseg_mg_prima_pura_2024.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS prima_pura_brasilseg_mg_2024;
DROP VIEW IF EXISTS base_prima_pura_brasilseg_mg_2024;
CREATE VIEW base_prima_pura_brasilseg_mg_2024 AS
-- 1. Sumar los pagos registrados en centavos. El cero es un importe informado.
-- La severidad de referencia se calcula solo entre las pólizas con pago positivo.
SELECT count(*) AS polizas,
       count(indemnizacion_centavos) AS informadas,
       count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
       count(*) FILTER (WHERE indemnizacion_centavos = 0) AS ceros,
       count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones,
       sum(indemnizacion_centavos) AS pagos_informados_ct,
       avg(indemnizacion_centavos) FILTER (WHERE indemnizacion_centavos > 0) AS media_positivas_ct,
       sum(prima_centavos) AS primas_ct
FROM polizas_cafe
WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG' AND anio = 2024;

CREATE VIEW prima_pura_brasilseg_mg_2024 AS
WITH RECURSIVE conteos(guiones_con_pago) AS (
    -- 2. Cada entero desde cero hasta el número de guiones de la cohorte.
    VALUES (0)
    UNION ALL
    SELECT guiones_con_pago + 1 FROM conteos
    WHERE guiones_con_pago < (SELECT guiones FROM base_prima_pura_brasilseg_mg_2024)
), factores(factor_pago_medio) AS (
    VALUES (0.5), (1.0), (1.5)
), escenarios AS (
    SELECT b.*, c.guiones_con_pago, f.factor_pago_medio,
           f.factor_pago_medio * b.media_positivas_ct AS pago_medio_supuesto_ct
    FROM base_prima_pura_brasilseg_mg_2024 b CROSS JOIN conteos c CROSS JOIN factores f
), costos AS (
    -- 3. El supuesto afecta solo a los guiones que pagan en cada escenario.
    SELECT escenarios.*,
           CASE WHEN guiones_con_pago = 0 THEN 0.0
                ELSE guiones_con_pago * pago_medio_supuesto_ct END AS pago_guiones_ct
    FROM escenarios
)
SELECT polizas, informadas, positivas, ceros, guiones, pagos_informados_ct / 100.0 AS pagos_informados_brl,
       guiones_con_pago, 100.0 * guiones_con_pago / nullif(guiones, 0) AS pct_guiones_con_pago,
       factor_pago_medio, pago_medio_supuesto_ct / 100.0 AS pago_medio_si_paga_brl,
       pago_guiones_ct / 100.0 AS pago_supuesto_guiones_brl,
       (pagos_informados_ct + pago_guiones_ct) / 100.0 AS pagos_totales_escenario_brl,
       pago_guiones_ct / (100.0 * polizas) AS aumento_sobre_piso_brl_por_poliza,
       (pagos_informados_ct + pago_guiones_ct) / (100.0 * polizas) AS prima_pura_brl_por_poliza
FROM costos;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_prima_pura_2024.csv
SELECT polizas, informadas, positivas, ceros, guiones, pagos_informados_brl,
       guiones_con_pago, round(pct_guiones_con_pago, 4) AS pct_guiones_con_pago,
       factor_pago_medio, round(pago_medio_si_paga_brl, 6) AS pago_medio_si_paga_brl,
       round(pago_supuesto_guiones_brl, 2) AS pago_supuesto_guiones_brl,
       round(pagos_totales_escenario_brl, 2) AS pagos_totales_escenario_brl,
       round(aumento_sobre_piso_brl_por_poliza, 2) AS aumento_sobre_piso_brl_por_poliza,
       round(prima_pura_brl_por_poliza, 2) AS prima_pura_brl_por_poliza
FROM prima_pura_brasilseg_mg_2024
ORDER BY guiones_con_pago, factor_pago_medio;
