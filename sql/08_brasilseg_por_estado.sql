-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/08_brasilseg_por_estado.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS descomposicion_brasilseg_por_estado_2021_2024;
CREATE VIEW descomposicion_brasilseg_por_estado_2021_2024 AS
WITH conteos AS (
    -- 1. Una fila por estado del predio con pólizas en cualquiera de los extremos.
    -- COUNT(importe) incluye el cero explícito y excluye el guion, cargado como NULL.
    SELECT uf,
           count(*) FILTER (WHERE anio = 2021) AS polizas_2021,
           count(indemnizacion_centavos) FILTER (WHERE anio = 2021) AS informadas_2021,
           count(*) FILTER (WHERE anio = 2021 AND indemnizacion_centavos > 0) AS positivas_2021,
           count(*) FILTER (WHERE anio = 2024) AS polizas_2024,
           count(indemnizacion_centavos) FILTER (WHERE anio = 2024) AS informadas_2024,
           count(*) FILTER (WHERE anio = 2024 AND indemnizacion_centavos > 0) AS positivas_2024
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND anio IN (2021, 2024)
    GROUP BY uf
), totales AS (
    SELECT conteos.*,
           sum(informadas_2021) OVER () AS total_informadas_2021,
           sum(informadas_2024) OVER () AS total_informadas_2024
    FROM conteos
), tasas AS (
    -- 2. Los pesos se calculan sobre TODAS las informadas de Brasilseg de ese año.
    -- Una tasa estatal solo existe cuando el estado tiene al menos un importe informado.
    SELECT totales.*,
           1.0 * informadas_2021 / total_informadas_2021 AS w21,
           1.0 * informadas_2024 / total_informadas_2024 AS w24,
           100.0 * positivas_2021 / nullif(informadas_2021, 0) AS f21,
           100.0 * positivas_2024 / nullif(informadas_2024, 0) AS f24,
           100.0 * positivas_2024 / total_informadas_2024
             - 100.0 * positivas_2021 / total_informadas_2021 AS cambio_observado_pp,
           CASE WHEN informadas_2021 > 0 AND informadas_2024 > 0 THEN 'ambos'
                WHEN informadas_2021 > 0 THEN 'solo_2021'
                WHEN informadas_2024 > 0 THEN 'solo_2024'
                ELSE 'ninguno' END AS anios_con_importe
    FROM totales
), aportes AS (
    -- 3. Descomponer solo si se observan ambas frecuencias. Las entradas y salidas
    -- de la cartera informada conservan su contribución neta en una columna aparte.
    -- El cálculo simétrico promedia los dos órdenes en los estados comparables.
    SELECT tasas.*,
           CASE WHEN anios_con_importe = 'ambos' THEN w21 * (f24 - f21) END AS efecto_frecuencia_pp,
           CASE WHEN anios_con_importe = 'ambos' THEN (w24 - w21) * f24 END AS efecto_mezcla_pp,
           CASE WHEN anios_con_importe IN ('solo_2021', 'solo_2024')
                THEN cambio_observado_pp ELSE 0.0 END AS entrada_salida_pp,
           CASE WHEN anios_con_importe = 'ambos'
                THEN (w21 + w24) / 2.0 * (f24 - f21) END AS efecto_frecuencia_simetrico_pp,
           CASE WHEN anios_con_importe = 'ambos'
                THEN (w24 - w21) * (f21 + f24) / 2.0 END AS efecto_mezcla_simetrico_pp
    FROM tasas
)
SELECT 'estado' AS nivel, uf, anios_con_importe,
       polizas_2021, informadas_2021, positivas_2021, polizas_2024, informadas_2024, positivas_2024,
       100.0 * w21 AS peso_2021_pct, 100.0 * w24 AS peso_2024_pct,
       f21 AS frecuencia_2021_pct, f24 AS frecuencia_2024_pct,
       efecto_mezcla_pp, efecto_frecuencia_pp, entrada_salida_pp, cambio_observado_pp,
       efecto_mezcla_simetrico_pp, efecto_frecuencia_simetrico_pp
FROM aportes
UNION ALL
-- 4. Calcular el cambio de Brasilseg directamente con los conteos para contrastarlo
-- con la suma de los cambios por UF, incluidos los estados sin frecuencia comparable.
SELECT 'aseguradora', 'TOTAL BRASILSEG', NULL,
       sum(polizas_2021), sum(informadas_2021), sum(positivas_2021),
       sum(polizas_2024), sum(informadas_2024), sum(positivas_2024),
       sum(w21) * 100.0, sum(w24) * 100.0,
       100.0 * sum(positivas_2021) / sum(informadas_2021),
       100.0 * sum(positivas_2024) / sum(informadas_2024),
       sum(efecto_mezcla_pp), sum(efecto_frecuencia_pp), sum(entrada_salida_pp),
       100.0 * sum(positivas_2024) / sum(informadas_2024)
         - 100.0 * sum(positivas_2021) / sum(informadas_2021),
       sum(efecto_mezcla_simetrico_pp), sum(efecto_frecuencia_simetrico_pp)
FROM aportes;
COMMIT;

.headers on
.mode csv
.once resultados/descomposicion_brasilseg_por_estado_2021_2024.csv
SELECT nivel, uf, anios_con_importe,
       polizas_2021, informadas_2021, positivas_2021, polizas_2024, informadas_2024, positivas_2024,
       round(peso_2021_pct, 4) AS peso_2021_pct, round(peso_2024_pct, 4) AS peso_2024_pct,
       round(frecuencia_2021_pct, 4) AS frecuencia_2021_pct,
       round(frecuencia_2024_pct, 4) AS frecuencia_2024_pct,
       round(efecto_mezcla_pp, 4) AS efecto_mezcla_pp,
       round(efecto_frecuencia_pp, 4) AS efecto_frecuencia_pp,
       round(entrada_salida_pp, 4) AS entrada_salida_pp,
       round(cambio_observado_pp, 4) AS cambio_observado_pp,
       round(efecto_mezcla_simetrico_pp, 4) AS efecto_mezcla_simetrico_pp,
       round(efecto_frecuencia_simetrico_pp, 4) AS efecto_frecuencia_simetrico_pp
FROM descomposicion_brasilseg_por_estado_2021_2024
ORDER BY nivel = 'aseguradora', uf;
