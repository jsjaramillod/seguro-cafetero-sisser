-- Pólizas de café contratadas en 2024, por estado del predio.
-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/01_cafe_2024.sql
-- La carga común en 00_cargar_cafe.sql conserva ceros y ausentes y convierte reales a centavos.
.bail on

-- 1. Seleccionar las pólizas de la cohorte de 2024.
BEGIN;
DROP TABLE IF EXISTS cafe_2024_por_estado;
DROP TABLE IF EXISTS polizas_cafe_2024;
CREATE TABLE polizas_cafe_2024 (
    id_propuesta TEXT NOT NULL PRIMARY KEY CHECK (id_propuesta <> ''),
    aseguradora TEXT NOT NULL CHECK (aseguradora <> ''),
    numero_poliza TEXT NOT NULL CHECK (numero_poliza <> ''),
    uf TEXT NOT NULL CHECK (length(uf) = 2),
    prima_centavos INTEGER NOT NULL,
    indemnizacion_centavos INTEGER,
    UNIQUE (aseguradora, numero_poliza)
);

INSERT INTO polizas_cafe_2024
SELECT id_propuesta, aseguradora, numero_poliza, uf, prima_centavos, indemnizacion_centavos
FROM polizas_cafe WHERE anio = 2024;

-- 2. Una fila por estado. SUM omite los NULL y conserva un total NULL cuando
-- todo el grupo carece de importes. COUNT(*) incluye todas las pólizas emitidas.
CREATE TABLE cafe_2024_por_estado AS
SELECT uf,
       count(*) AS polizas,
       sum(prima_centavos) / 100.0 AS primas_brl,
       sum(indemnizacion_centavos) / 100.0 AS indemnizaciones_reportadas_brl,
       count(*) - count(indemnizacion_centavos) AS polizas_sin_importe_indemnizacion
FROM polizas_cafe_2024
GROUP BY uf;
COMMIT;

-- 3. Exportar el resumen en reales brasileños, con dos decimales.
.headers on
.mode csv
.once resultados/cafe_2024_por_estado.csv
SELECT uf, polizas,
       printf('%.2f', primas_brl) AS primas_brl,
       CASE WHEN indemnizaciones_reportadas_brl IS NOT NULL
            THEN printf('%.2f', indemnizaciones_reportadas_brl)
       END AS indemnizaciones_reportadas_brl,
       polizas_sin_importe_indemnizacion
FROM cafe_2024_por_estado
ORDER BY polizas DESC, uf;

-- 4. Leer el total nacional a partir del detalle para cotejar el resumen.
-- Control del CSV: 9.527 pólizas, R$ 179.836.083,98 de primas,
-- R$ 52.396.647,30 de pagos informados y 6.144 pólizas sin importe de pago.
-- El informe PSR (05-01-2025) registró 9.625 pólizas y R$ 180.607.919 de primas.
.mode column
SELECT count(*) AS polizas,
       sum(prima_centavos) / 100.0 AS primas_brl,
       sum(indemnizacion_centavos) / 100.0 AS indemnizaciones_reportadas_brl,
       count(*) - count(indemnizacion_centavos) AS sin_importe
FROM polizas_cafe_2024;
