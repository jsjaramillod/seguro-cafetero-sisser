-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/06_mezcla_aseguradoras.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS frecuencia_pago_mezcla_fija_2021_2024;
DROP VIEW IF EXISTS frecuencia_pago_aseguradora_2021_2024;

-- 1. Cada aseguradora activa durante el período tiene una fila por año.
-- La frecuencia usa solo pólizas con importe. El porcentaje de guiones usa todas.
CREATE VIEW frecuencia_pago_aseguradora_2021_2024 AS
WITH calendario(anio) AS (VALUES (2021), (2022), (2023), (2024)),
conteos AS (
    SELECT anio, aseguradora, count(*) AS polizas,
           count(indemnizacion_centavos) AS informadas,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
           count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones
    FROM polizas_cafe
    WHERE anio BETWEEN 2021 AND 2024
    GROUP BY anio, aseguradora
), aseguradoras AS (
    SELECT DISTINCT aseguradora FROM conteos
), base_comun AS (
    -- Solo se puede calcular una frecuencia anual si hay al menos un importe.
    SELECT aseguradora,
           max(informadas) FILTER (WHERE anio = 2021) AS informadas_base,
           max(polizas) FILTER (WHERE anio = 2021) AS polizas_base
    FROM conteos
    GROUP BY aseguradora
    HAVING count(*) FILTER (WHERE informadas > 0) = (SELECT count(*) FROM calendario)
), pesos AS (
    SELECT aseguradora,
           1.0 * informadas_base / sum(informadas_base) OVER () AS peso_informadas_2021,
           1.0 * polizas_base / sum(polizas_base) OVER () AS peso_polizas_2021
    FROM base_comun
)
SELECT a.anio, s.aseguradora,
       coalesce(c.polizas, 0) AS polizas, coalesce(c.informadas, 0) AS informadas,
       coalesce(c.positivas, 0) AS positivas, coalesce(c.guiones, 0) AS guiones,
       100.0 * c.guiones / nullif(c.polizas, 0) AS guion_pct,
       100.0 * c.positivas / nullif(c.informadas, 0) AS frecuencia_pago_pct,
       p.aseguradora IS NOT NULL AS en_panel,
       p.peso_informadas_2021, p.peso_polizas_2021
FROM calendario a CROSS JOIN aseguradoras s
LEFT JOIN conteos c ON c.anio = a.anio AND c.aseguradora = s.aseguradora
LEFT JOIN pesos p ON p.aseguradora = s.aseguradora;

-- 2. Comparar la frecuencia bruta del mismo panel con la media ponderada
-- de sus frecuencias por compañía. Los pesos de 2021 se repiten en cada año.
CREATE VIEW frecuencia_pago_mezcla_fija_2021_2024 AS
WITH anual AS (
    SELECT anio, sum(polizas) AS polizas, sum(guiones) AS guiones,
           sum(informadas) AS informadas, sum(positivas) AS positivas,
           sum(en_panel) AS aseguradoras_panel,
           sum(informadas) FILTER (WHERE en_panel = 1) AS informadas_panel,
           sum(positivas) FILTER (WHERE en_panel = 1) AS positivas_panel,
           sum(peso_informadas_2021 * frecuencia_pago_pct) AS fija_pct,
           sum(peso_polizas_2021 * frecuencia_pago_pct) AS fija_peso_polizas_pct
    FROM frecuencia_pago_aseguradora_2021_2024
    GROUP BY anio
), tasas AS (
    SELECT anual.*,
           100.0 * positivas / nullif(informadas, 0) AS bruta_total_pct,
           100.0 * informadas_panel / nullif(informadas, 0) AS cobertura_panel_informadas_pct,
           100.0 * positivas_panel / nullif(informadas_panel, 0) AS bruta_panel_pct
    FROM anual
)
SELECT tasas.*,
       fija_pct - bruta_panel_pct AS fija_menos_bruta_panel_pp,
       fija_pct - max(fija_pct) FILTER (WHERE anio = 2021) OVER () AS cambio_fija_desde_2021_pp
FROM tasas;
COMMIT;

-- 3. Las vistas conservan la precisión completa. Los CSV redondean al final.
.headers on
.mode csv
.once resultados/frecuencia_pago_mezcla_fija_2021_2024.csv
SELECT anio, polizas, guiones, informadas, positivas, aseguradoras_panel, informadas_panel, positivas_panel,
       round(cobertura_panel_informadas_pct, 2) AS cobertura_panel_informadas_pct,
       round(bruta_total_pct, 2) AS bruta_total_pct, round(bruta_panel_pct, 2) AS bruta_panel_pct,
       round(fija_pct, 2) AS fija_pct, round(cambio_fija_desde_2021_pp, 2) AS cambio_fija_desde_2021_pp,
       round(fija_menos_bruta_panel_pp, 2) AS fija_menos_bruta_panel_pp,
       round(fija_peso_polizas_pct, 2) AS fija_peso_polizas_pct
FROM frecuencia_pago_mezcla_fija_2021_2024
ORDER BY anio;

-- 4. El porcentaje del período se calcula a partir de la suma de los conteos.
-- En los años sin pólizas los conteos son cero y los porcentajes quedan vacíos.
.once resultados/guiones_y_frecuencia_por_aseguradora_2021_2024.csv
WITH periodos AS (
    SELECT aseguradora, cast(anio AS TEXT) AS periodo, polizas, informadas, positivas, guiones,
           en_panel, peso_informadas_2021, peso_polizas_2021
    FROM frecuencia_pago_aseguradora_2021_2024
    UNION ALL
    SELECT aseguradora, '2021-2024', sum(polizas), sum(informadas), sum(positivas), sum(guiones),
           en_panel, peso_informadas_2021, peso_polizas_2021
    FROM frecuencia_pago_aseguradora_2021_2024
    GROUP BY aseguradora, en_panel, peso_informadas_2021, peso_polizas_2021
)
SELECT aseguradora, periodo, polizas, informadas, positivas, guiones,
       round(100.0 * guiones / nullif(polizas, 0), 2) AS guion_pct,
       round(100.0 * positivas / nullif(informadas, 0), 2) AS frecuencia_pago_pct,
       en_panel, round(100.0 * peso_informadas_2021, 4) AS peso_informadas_2021_pct,
       round(100.0 * peso_polizas_2021, 4) AS peso_polizas_2021_pct
FROM periodos
ORDER BY aseguradora, periodo = '2021-2024', periodo;
