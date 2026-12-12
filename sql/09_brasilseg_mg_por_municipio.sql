-- Desde la raíz del proyecto, sobre la base generada por la carga 00 actualizada:
-- sqlite3 datos/derivados/cafe.sqlite < sql/09_brasilseg_mg_por_municipio.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS brasilseg_mg_por_municipio_2021_2024;
CREATE VIEW brasilseg_mg_por_municipio_2021_2024 AS
WITH cartera AS (
    SELECT anio, codigo_municipio, municipio, indemnizacion_centavos
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG'
      AND anio IN (2021, 2024)
), nombres AS (
    -- Agrupar por el código del predio. Mostrar todos sus nombres en el extracto,
    -- empezando por el más usado, evita dividir un municipio cuando hay variantes.
    SELECT codigo_municipio, group_concat(municipio, ' / ') AS nombres_sisser
    FROM (
        SELECT codigo_municipio, municipio, count(*) AS usos
        FROM cartera
        GROUP BY codigo_municipio, municipio
        ORDER BY codigo_municipio, usos DESC, municipio
    )
    GROUP BY codigo_municipio
), conteos AS (
    SELECT codigo_municipio,
           count(*) FILTER (WHERE anio = 2021) AS polizas_2021,
           count(indemnizacion_centavos) FILTER (WHERE anio = 2021) AS informadas_2021,
           count(*) FILTER (WHERE anio = 2021 AND indemnizacion_centavos > 0) AS positivas_2021,
           count(*) FILTER (WHERE anio = 2024) AS polizas_2024,
           count(indemnizacion_centavos) FILTER (WHERE anio = 2024) AS informadas_2024,
           count(*) FILTER (WHERE anio = 2024 AND indemnizacion_centavos > 0) AS positivas_2024
    FROM cartera
    GROUP BY codigo_municipio
), totales AS (
    -- Incluir todas las informadas del estado en cada denominador, incluso sin código.
    SELECT conteos.*,
           sum(informadas_2021) OVER () AS total_2021,
           sum(informadas_2024) OVER () AS total_2024
    FROM conteos
), tasas AS (
    SELECT totales.*,
           1.0 * informadas_2021 / total_2021 AS w21, 1.0 * informadas_2024 / total_2024 AS w24,
           100.0 * positivas_2021 / nullif(informadas_2021, 0) AS f21,
           100.0 * positivas_2024 / nullif(informadas_2024, 0) AS f24,
           100.0 * positivas_2024 / total_2024 - 100.0 * positivas_2021 / total_2021 AS cambio_pp,
           CASE WHEN informadas_2021 > 0 AND informadas_2024 > 0 THEN 'ambos'
                WHEN informadas_2021 > 0 THEN 'solo_2021'
                WHEN informadas_2024 > 0 THEN 'solo_2024'
                ELSE 'ninguno' END AS anios_con_importe
    FROM totales
), aportes AS (
    -- Con dos tasas, actualizar primero las frecuencias a pesos de 2021, como en el hito 08.
    -- Sin dos tasas, conservar el aporte observado en una partida separada.
    SELECT tasas.*,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'ambos'
                THEN w21 * (f24 - f21) END AS efecto_frecuencia_pp,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'ambos'
                THEN (w24 - w21) * f24 END AS efecto_mezcla_pp,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'solo_2024'
                THEN cambio_pp ELSE 0.0 END AS entrada_pp,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'solo_2021'
                THEN cambio_pp ELSE 0.0 END AS salida_pp,
           CASE WHEN codigo_municipio IS NULL THEN cambio_pp ELSE 0.0 END AS sin_codigo_pp,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'ambos'
                THEN (w21 + w24) / 2.0 * (f24 - f21) END AS efecto_frecuencia_simetrico_pp,
           CASE WHEN codigo_municipio IS NOT NULL AND anios_con_importe = 'ambos'
                THEN (w24 - w21) * (f24 + f21) / 2.0 END AS efecto_mezcla_simetrico_pp
    FROM tasas
)
SELECT CASE WHEN a.codigo_municipio IS NULL THEN 'sin_codigo' ELSE 'municipio' END AS nivel,
       a.codigo_municipio, n.nombres_sisser, a.anios_con_importe,
       polizas_2021, informadas_2021, positivas_2021, polizas_2024, informadas_2024, positivas_2024,
       100.0 * w21 AS peso_2021_pct, 100.0 * w24 AS peso_2024_pct,
       f21 AS frecuencia_2021_pct, f24 AS frecuencia_2024_pct,
       efecto_frecuencia_pp, efecto_mezcla_pp, entrada_pp, salida_pp, sin_codigo_pp,
       cambio_pp AS cambio_observado_pp, efecto_frecuencia_simetrico_pp, efecto_mezcla_simetrico_pp
FROM aportes a JOIN nombres n ON n.codigo_municipio IS a.codigo_municipio
UNION ALL
-- Recalcular la variación estatal desde los conteos, independientemente de los efectos.
SELECT 'estado', NULL, 'TOTAL MINAS GERAIS', NULL,
       sum(polizas_2021), sum(informadas_2021), sum(positivas_2021),
       sum(polizas_2024), sum(informadas_2024), sum(positivas_2024),
       sum(w21) * 100.0, sum(w24) * 100.0,
       100.0 * sum(positivas_2021) / sum(informadas_2021),
       100.0 * sum(positivas_2024) / sum(informadas_2024),
       sum(efecto_frecuencia_pp), sum(efecto_mezcla_pp), sum(entrada_pp), sum(salida_pp), sum(sin_codigo_pp),
       100.0 * sum(positivas_2024) / sum(informadas_2024)
         - 100.0 * sum(positivas_2021) / sum(informadas_2021),
       sum(efecto_frecuencia_simetrico_pp), sum(efecto_mezcla_simetrico_pp)
FROM aportes;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_por_municipio_2021_2024.csv
SELECT nivel, codigo_municipio, nombres_sisser, anios_con_importe,
       polizas_2021, informadas_2021, positivas_2021, polizas_2024, informadas_2024, positivas_2024,
       round(peso_2021_pct, 4) AS peso_2021_pct, round(peso_2024_pct, 4) AS peso_2024_pct,
       round(frecuencia_2021_pct, 4) AS frecuencia_2021_pct,
       round(frecuencia_2024_pct, 4) AS frecuencia_2024_pct,
       round(efecto_frecuencia_pp, 4) AS efecto_frecuencia_pp,
       round(efecto_mezcla_pp, 4) AS efecto_mezcla_pp,
       round(entrada_pp, 4) AS entrada_pp, round(salida_pp, 4) AS salida_pp,
       round(sin_codigo_pp, 4) AS sin_codigo_pp, round(cambio_observado_pp, 4) AS cambio_observado_pp,
       round(efecto_frecuencia_simetrico_pp, 4) AS efecto_frecuencia_simetrico_pp,
       round(efecto_mezcla_simetrico_pp, 4) AS efecto_mezcla_simetrico_pp
FROM brasilseg_mg_por_municipio_2021_2024
ORDER BY nivel = 'estado', nivel = 'sin_codigo', cambio_observado_pp, codigo_municipio;
