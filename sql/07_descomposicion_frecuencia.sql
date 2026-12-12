-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/07_descomposicion_frecuencia.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS descomposicion_frecuencia_2021_2024;
CREATE VIEW descomposicion_frecuencia_2021_2024 AS
WITH extremos AS (
    -- 1. Reutilizar el panel del hito 06. Los pesos suman uno en cada año.
    -- El peso es una fracción y la frecuencia está en porcentaje.
    SELECT anio, aseguradora, informadas, positivas, frecuencia_pago_pct,
           1.0 * informadas / sum(informadas) OVER (PARTITION BY anio) AS peso
    FROM frecuencia_pago_aseguradora_2021_2024
    WHERE en_panel = 1 AND anio IN (2021, 2024)
), pares AS (
    SELECT a.aseguradora,
           a.informadas AS informadas_2021, b.informadas AS informadas_2024,
           a.positivas AS positivas_2021, b.positivas AS positivas_2024,
           a.peso AS w21, b.peso AS w24,
           a.frecuencia_pago_pct AS f21, b.frecuencia_pago_pct AS f24
    FROM extremos a JOIN extremos b ON a.aseguradora = b.aseguradora
    WHERE a.anio = 2021 AND b.anio = 2024
), aportes AS (
    -- 2. Pasar primero de f21 a f24 con pesos de 2021. Después pasar de w21
    -- a w24 con las frecuencias de 2024. Cada aporte está en puntos porcentuales.
    SELECT pares.*,
           w21 * (f24 - f21) AS efecto_frecuencia_pp,
           (w24 - w21) * f24 AS efecto_peso_pp,
           w24 * f24 - w21 * f21 AS cambio_observado_pp,
           -- La alternativa simétrica promedia los dos órdenes posibles.
           (w21 + w24) / 2.0 * (f24 - f21) AS efecto_frecuencia_simetrico_pp,
           (w24 - w21) * (f21 + f24) / 2.0 AS efecto_peso_simetrico_pp
    FROM pares
)
SELECT 'aseguradora' AS nivel, aseguradora, informadas_2021, positivas_2021,
       informadas_2024, positivas_2024,
       100.0 * w21 AS peso_2021_pct, 100.0 * w24 AS peso_2024_pct,
       f21 AS frecuencia_2021_pct, f24 AS frecuencia_2024_pct,
       efecto_peso_pp, efecto_frecuencia_pp, cambio_observado_pp,
       efecto_peso_simetrico_pp, efecto_frecuencia_simetrico_pp
FROM aportes
UNION ALL
-- 3. En el total del panel, recalcular las tasas a partir de los conteos.
-- Su diferencia sirve para comprobar la suma de los aportes de las compañías.
SELECT 'panel', 'TOTAL PANEL', sum(informadas_2021), sum(positivas_2021),
       sum(informadas_2024), sum(positivas_2024),
       100.0 * sum(w21), 100.0 * sum(w24),
       100.0 * sum(positivas_2021) / sum(informadas_2021),
       100.0 * sum(positivas_2024) / sum(informadas_2024),
       sum(efecto_peso_pp), sum(efecto_frecuencia_pp),
       100.0 * sum(positivas_2024) / sum(informadas_2024)
         - 100.0 * sum(positivas_2021) / sum(informadas_2021),
       sum(efecto_peso_simetrico_pp), sum(efecto_frecuencia_simetrico_pp)
FROM aportes;
COMMIT;

.headers on
.mode csv
.once resultados/descomposicion_frecuencia_2021_2024.csv
SELECT nivel, aseguradora, informadas_2021, positivas_2021, informadas_2024, positivas_2024,
       round(peso_2021_pct, 4) AS peso_2021_pct, round(peso_2024_pct, 4) AS peso_2024_pct,
       round(frecuencia_2021_pct, 4) AS frecuencia_2021_pct,
       round(frecuencia_2024_pct, 4) AS frecuencia_2024_pct,
       round(efecto_peso_pp, 4) AS efecto_peso_pp,
       round(efecto_frecuencia_pp, 4) AS efecto_frecuencia_pp,
       round(cambio_observado_pp, 4) AS cambio_observado_pp,
       round(efecto_peso_simetrico_pp, 4) AS efecto_peso_simetrico_pp,
       round(efecto_frecuencia_simetrico_pp, 4) AS efecto_frecuencia_simetrico_pp
FROM descomposicion_frecuencia_2021_2024
ORDER BY nivel = 'panel', cambio_observado_pp, aseguradora;
