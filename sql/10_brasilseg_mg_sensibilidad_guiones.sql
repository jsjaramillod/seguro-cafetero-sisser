-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/10_brasilseg_mg_sensibilidad_guiones.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS umbral_guiones_brasilseg_mg_2021_2024;
DROP VIEW IF EXISTS frecuencia_y_cotas_brasilseg_mg;
CREATE VIEW frecuencia_y_cotas_brasilseg_mg AS
WITH conteos AS (
    SELECT anio, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           count(*) FILTER (WHERE indemnizacion_centavos = 0) AS ceros,
           count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG' AND anio BETWEEN 2021 AND 2024
    GROUP BY anio
)
-- Las cotas permiten desde cero pagos hasta un pago positivo por cada póliza sin etiqueta.
SELECT conteos.*, polizas - informadas - guiones AS otros_sin_importe,
       100.0 * informadas / polizas AS cobertura_pct,
       100.0 * positivas / nullif(informadas, 0) AS frecuencia_informadas_pct,
       100.0 * positivas / polizas AS cota_inferior_cartera_pct,
       100.0 * (positivas + polizas - informadas) / polizas AS cota_superior_cartera_pct
FROM conteos;

CREATE VIEW umbral_guiones_brasilseg_mg_2021_2024 AS
WITH RECURSIVE extremos AS (
    SELECT a.polizas AS n21, a.positivas AS p21, a.guiones AS g21,
           b.polizas AS n24, b.positivas AS p24, b.guiones AS g24
    FROM frecuencia_y_cotas_brasilseg_mg a CROSS JOIN frecuencia_y_cotas_brasilseg_mg b
    WHERE a.anio = 2021 AND b.anio = 2024 AND a.otros_sin_importe = 0 AND b.otros_sin_importe = 0
), supuestos(pagos_guion_2021) AS (
    -- Enumerar cada número entero posible de pólizas con guion y pago en 2021.
    VALUES (0)
    UNION ALL
    SELECT pagos_guion_2021 + 1 FROM supuestos
    WHERE pagos_guion_2021 < (SELECT g21 FROM extremos)
), comparacion AS (
    SELECT extremos.*, pagos_guion_2021,
           1.0 * pagos_guion_2021 / nullif(g21, 0) AS tasa_guion_2021,
           100.0 * (p21 + pagos_guion_2021) / n21 AS frecuencia_2021_pct,
           -- Para que (p24 + x24) / n24 >= (p21 + x21) / n21
           -- se necesita n21 * x24 >= n24 * (p21 + x21) - n21 * p24.
           n24 * (p21 + pagos_guion_2021) - n21 * p24 AS diferencia
    FROM supuestos CROSS JOIN extremos
), umbrales AS (
    SELECT comparacion.*,
           -- Techo de la división entera. Si la meta ya se cumple, bastan cero pagos.
           (max(0, diferencia) + n21 - 1) / n21 AS minimo_entero,
           100.0 * (p24 + tasa_guion_2021 * g24) / n24 AS frecuencia_2024_tasa_comun_pct
    FROM comparacion
)
SELECT pagos_guion_2021, g21 AS guiones_2021, 100.0 * tasa_guion_2021 AS tasa_guion_2021_pct,
       frecuencia_2021_pct, g24 AS guiones_2024,
       minimo_entero <= g24 AS alcanzable,
       CASE WHEN minimo_entero <= g24 THEN minimo_entero END AS pagos_guion_2024_minimos,
       CASE WHEN minimo_entero <= g24 THEN 100.0 * minimo_entero / nullif(g24, 0) END AS tasa_guion_2024_minima_pct,
       frecuencia_2024_tasa_comun_pct,
       frecuencia_2024_tasa_comun_pct - frecuencia_2021_pct AS cambio_tasa_comun_pp
FROM umbrales;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_cotas_frecuencia.csv
SELECT anio, polizas, informadas, positivas, ceros, guiones, otros_sin_importe,
       round(cobertura_pct, 4) AS cobertura_pct, round(frecuencia_informadas_pct, 4) AS frecuencia_informadas_pct,
       round(cota_inferior_cartera_pct, 4) AS cota_inferior_cartera_pct,
       round(cota_superior_cartera_pct, 4) AS cota_superior_cartera_pct
FROM frecuencia_y_cotas_brasilseg_mg ORDER BY anio;

.once resultados/brasilseg_mg_umbral_guiones_2021_2024.csv
SELECT pagos_guion_2021, guiones_2021, round(tasa_guion_2021_pct, 4) AS tasa_guion_2021_pct,
       round(frecuencia_2021_pct, 4) AS frecuencia_2021_pct, guiones_2024, alcanzable,
       pagos_guion_2024_minimos, round(tasa_guion_2024_minima_pct, 4) AS tasa_guion_2024_minima_pct,
       round(frecuencia_2024_tasa_comun_pct, 4) AS frecuencia_2024_tasa_comun_pct,
       round(cambio_tasa_comun_pp, 4) AS cambio_tasa_comun_pp
FROM umbral_guiones_brasilseg_mg_2021_2024 ORDER BY pagos_guion_2021;
