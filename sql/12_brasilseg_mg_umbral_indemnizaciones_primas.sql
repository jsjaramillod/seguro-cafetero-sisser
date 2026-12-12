-- Base del hito 11 con la suma de VL_PREMIO_LIQUIDO. Desde la raíz:
-- sqlite3 datos/derivados/cafe.sqlite < sql/reconstruir.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS umbral_indemnizaciones_brasilseg_mg_2024;
CREATE VIEW umbral_indemnizaciones_brasilseg_mg_2024 AS
WITH base AS (
    SELECT polizas, positivas, guiones, primas_ct, pagos_informados_ct,
           max(0, primas_ct - pagos_informados_ct) AS faltante_ct
    FROM base_prima_pura_brasilseg_mg_2024
), factores(escenario, numerador, denominador) AS (
    VALUES ('mitad_media_observada', 1, 2),
           ('media_observada', 1, 1),
           ('una_vez_y_media', 3, 2)
), severidades(escenario, numerador_ct, denominador) AS (
    -- Los tres promedios se conservan como fracciones de centavo hasta la exportación.
    SELECT escenario, pagos_informados_ct * numerador, positivas * denominador
    FROM base CROSS JOIN factores WHERE positivas > 0
    UNION ALL
    -- Menor media expresada en centavos que cierra la brecha si pagan todos los guiones.
    SELECT 'minima_con_todos', (faltante_ct + guiones - 1) / guiones, 1
    FROM base WHERE guiones > 0 AND faltante_ct > 0
), umbrales AS (
    -- k es el menor entero tal que k * numerador_ct >= faltante_ct * denominador.
    SELECT base.*, s.*, (faltante_ct * denominador + numerador_ct - 1) / numerador_ct
                           AS guiones_requeridos
    FROM base CROSS JOIN severidades s
), resultado AS (
    SELECT umbrales.*, guiones_requeridos <= guiones AS alcanzable,
           1.0 * numerador_ct / denominador AS pago_medio_ct
    FROM umbrales
)
SELECT escenario, polizas, positivas, guiones,
       primas_ct / 100.0 AS primas_liquidas_brl,
       pagos_informados_ct / 100.0 AS pagos_informados_brl,
       faltante_ct / 100.0 AS faltante_brl,
       pago_medio_ct / 100.0 AS pago_medio_brl,
       guiones_requeridos, alcanzable,
       CASE WHEN alcanzable THEN 100.0 * guiones_requeridos / nullif(guiones, 0) END AS pct_guiones_requeridos,
       CASE WHEN alcanzable AND guiones_requeridos > 0
            THEN (pagos_informados_ct + (guiones_requeridos - 1) * pago_medio_ct) / 100.0
            END AS indemnizaciones_con_un_pago_menos_brl,
       CASE WHEN alcanzable THEN (pagos_informados_ct + guiones_requeridos * pago_medio_ct) / 100.0
            END AS indemnizaciones_en_umbral_brl,
       (pagos_informados_ct + guiones * pago_medio_ct) / 100.0 AS indemnizaciones_si_todos_pagan_brl
FROM resultado;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_umbral_indemnizaciones_primas_2024.csv
SELECT escenario, polizas, positivas AS positivas_informadas, guiones, primas_liquidas_brl,
       pagos_informados_brl, faltante_brl, round(pago_medio_brl, 6) AS pago_medio_brl,
       guiones_requeridos, alcanzable, round(pct_guiones_requeridos, 2) AS pct_guiones_requeridos,
       round(indemnizaciones_con_un_pago_menos_brl, 2) AS indemnizaciones_con_un_pago_menos_brl,
       round(indemnizaciones_en_umbral_brl, 2) AS indemnizaciones_en_umbral_brl,
       round(indemnizaciones_si_todos_pagan_brl, 2) AS indemnizaciones_si_todos_pagan_brl
FROM umbral_indemnizaciones_brasilseg_mg_2024 ORDER BY pago_medio_brl, escenario;
