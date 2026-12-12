-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/03_guiones_por_aseguradora.sql
-- Requiere la tabla histórica polizas_cafe creada por 00_cargar_cafe.sql.
.bail on
BEGIN;
DROP VIEW IF EXISTS guiones_por_aseguradora_anio;
CREATE VIEW guiones_por_aseguradora_anio AS
SELECT aseguradora,
       anio,
       count(*) AS polizas,
       count(*) FILTER (WHERE indemnizacion_original = '-') AS con_guion,
       count(*) FILTER (WHERE indemnizacion_original = '-' AND causa IS NOT NULL) AS guion_con_causa,
       count(*) FILTER (WHERE indemnizacion_original = '-' AND causa IS NULL) AS guion_sin_causa
FROM polizas_cafe
GROUP BY aseguradora, anio;
COMMIT;

-- El denominador incluye todas las pólizas de café de esa aseguradora y año.
-- La causa se normaliza al cargar el CSV. Un cero explícito queda fuera de con_guion.
.headers on
.mode csv
.once resultados/guiones_por_aseguradora_anio.csv
SELECT * FROM guiones_por_aseguradora_anio
ORDER BY aseguradora, anio;

-- Resumen para leer en pantalla. El CSV conserva cada año por separado.
.mode column
SELECT aseguradora, sum(con_guion) AS con_guion,
       sum(guion_con_causa) AS con_causa, sum(guion_sin_causa) AS sin_causa
FROM guiones_por_aseguradora_anio
WHERE con_guion > 0
GROUP BY aseguradora
ORDER BY con_guion DESC, aseguradora;
