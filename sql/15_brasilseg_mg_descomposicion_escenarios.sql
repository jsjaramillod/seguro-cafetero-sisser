-- Desde la raíz del proyecto con la matriz del hito anterior ya creada:
-- sqlite3 datos/derivados/cafe.sqlite < sql/15_brasilseg_mg_descomposicion_escenarios.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS descomposicion_escenarios_brasilseg_mg_2024;
CREATE VIEW descomposicion_escenarios_brasilseg_mg_2024 AS
WITH cruces AS (
    -- Cada importe es un total esperado sobre la misma cartera de 2024.
    -- El primer año de cada cruce selecciona la frecuencia y el segundo, el pago medio.
    SELECT max(indemnizaciones_totales_esperadas_brl)
               FILTER (WHERE anio_frecuencia = 2021 AND anio_pago_medio = 2021) AS total_2021_brl,
           max(indemnizaciones_totales_esperadas_brl)
               FILTER (WHERE anio_frecuencia = 2023 AND anio_pago_medio = 2021) AS solo_frecuencia_2023_brl,
           max(indemnizaciones_totales_esperadas_brl)
               FILTER (WHERE anio_frecuencia = 2021 AND anio_pago_medio = 2023) AS solo_media_2023_brl,
           max(indemnizaciones_totales_esperadas_brl)
               FILTER (WHERE anio_frecuencia = 2023 AND anio_pago_medio = 2023) AS total_2023_brl
    FROM cruce_frecuencia_pago_medio_brasilseg_mg_2024
    WHERE anio_frecuencia IN (2021, 2023) AND anio_pago_medio IN (2021, 2023)
), ordenes AS (
    SELECT 'frecuencia_primero' AS metodo,
           solo_frecuencia_2023_brl - total_2021_brl AS efecto_frecuencia_brl,
           total_2023_brl - solo_frecuencia_2023_brl AS efecto_pago_medio_brl
    FROM cruces
    UNION ALL
    SELECT 'pago_medio_primero',
           total_2023_brl - solo_media_2023_brl,
           solo_media_2023_brl - total_2021_brl
    FROM cruces
), metodos AS (
    SELECT metodo, efecto_frecuencia_brl, efecto_pago_medio_brl FROM ordenes
    UNION ALL
    -- Repartir por igual la interacción promediando, para cada factor, sus dos aportes.
    SELECT 'simetrico', avg(efecto_frecuencia_brl), avg(efecto_pago_medio_brl) FROM ordenes
), comparacion AS (
    SELECT total_2021_brl, total_2023_brl, total_2023_brl - total_2021_brl AS cambio_total_brl
    FROM cruces
)
SELECT metodo, total_2021_brl, total_2023_brl, cambio_total_brl,
       efecto_frecuencia_brl, efecto_pago_medio_brl,
       100.0 * efecto_frecuencia_brl / nullif(cambio_total_brl, 0) AS frecuencia_pct_del_cambio,
       100.0 * efecto_pago_medio_brl / nullif(cambio_total_brl, 0) AS pago_medio_pct_del_cambio
FROM metodos CROSS JOIN comparacion;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_descomposicion_escenarios_2021_2023.csv
SELECT metodo, round(total_2021_brl, 2) AS total_2021_brl,
       round(total_2023_brl, 2) AS total_2023_brl, round(cambio_total_brl, 2) AS cambio_total_brl,
       round(efecto_frecuencia_brl, 2) AS efecto_frecuencia_brl,
       round(efecto_pago_medio_brl, 2) AS efecto_pago_medio_brl,
       round(frecuencia_pct_del_cambio, 4) AS frecuencia_pct_del_cambio,
       round(pago_medio_pct_del_cambio, 4) AS pago_medio_pct_del_cambio
FROM descomposicion_escenarios_brasilseg_mg_2024
ORDER BY metodo <> 'simetrico', metodo;
