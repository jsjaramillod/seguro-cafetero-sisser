-- Fuente oficial SISSER, versión del 3 de septiembre de 2025.
-- Desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/00_cargar_cafe.sql
-- SHA-256 del CSV original (sin comprimir):
-- 9948d9b9be80036142ca022c47409df89ad545557e7ff3615f91f720f5fb9095
.bail on
.mode csv
.separator ";"
.import --schema temp "|gzip -dc datos/originales/sisser_2016_2024.csv.gz | iconv -f ISO-8859-1 -t UTF-8" sisser

-- 1. Proyectar los campos para café y validar que los importes informados sean numéricos.
-- La importación completa, incluidos los campos del productor, es temporal.
CREATE TEMP TABLE cafe_fuente (
    id_propuesta TEXT, aseguradora TEXT, numero_poliza TEXT, anio INTEGER,
    uf TEXT, prima_brl REAL NOT NULL, suma_asegurada_brl REAL NOT NULL CHECK (suma_asegurada_brl > 0),
    indemnizacion_original TEXT,
    pago_brl REAL CHECK (pago_brl >= 0), causa TEXT,
    codigo_municipio TEXT, municipio TEXT
) STRICT;

INSERT INTO cafe_fuente
SELECT trim(ID_PROPOSTA), trim(NM_RAZAO_SOCIAL), trim(NR_APOLICE), trim(ANO_APOLICE),
       trim(SG_UF_PROPRIEDADE), replace(trim(VL_PREMIO_LIQUIDO), ',', '.'),
       replace(trim(VL_LIMITE_GARANTIA), ',', '.'),
       trim("VALOR_INDENIZAÇÃO"),
       replace(nullif(nullif(trim("VALOR_INDENIZAÇÃO"), '-'), ''), ',', '.'),
       nullif(nullif(trim(replace(EVENTO_PREPONDERANTE, char(160), ' '), char(9,10,13,32)), '-'), ''),
       nullif(nullif(trim(CD_GEOCMU), '-'), ''), nullif(nullif(trim(NM_MUNICIPIO_PROPRIEDADE), '-'), '')
FROM temp.sisser
WHERE trim(NM_CULTURA_GLOBAL) = 'Café' AND trim(ANO_APOLICE) BETWEEN '2016' AND '2024';
DROP TABLE temp.sisser;

-- 2. Conservar el importe original para poder consultar específicamente el guion.
-- En causa, NULL agrupa guion y vacío. Se conserva la categoría genérica DEMAIS CAUSAS.
BEGIN;
-- Esta tabla derivada se regenera desde la fuente, también para bases de versiones anteriores.
DROP TABLE IF EXISTS polizas_cafe;
CREATE TABLE polizas_cafe (
    id_propuesta TEXT PRIMARY KEY CHECK (id_propuesta <> ''),
    aseguradora TEXT NOT NULL CHECK (aseguradora <> ''),
    numero_poliza TEXT NOT NULL CHECK (numero_poliza <> ''),
    anio INTEGER NOT NULL, uf TEXT NOT NULL CHECK (length(uf) = 2),
    prima_centavos INTEGER NOT NULL, suma_asegurada_centavos INTEGER NOT NULL CHECK (suma_asegurada_centavos > 0),
    indemnizacion_original TEXT,
    indemnizacion_centavos INTEGER, causa TEXT,
    codigo_municipio TEXT CHECK (length(codigo_municipio) = 7 AND codigo_municipio NOT GLOB '*[^0-9]*'),
    municipio TEXT,
    UNIQUE (anio, aseguradora, numero_poliza)
) STRICT;
INSERT INTO polizas_cafe
SELECT id_propuesta, aseguradora, numero_poliza, anio, uf,
       CAST(round(prima_brl * 100) AS INTEGER),
       CAST(round(suma_asegurada_brl * 100) AS INTEGER), indemnizacion_original,
       CAST(round(pago_brl * 100) AS INTEGER), causa, codigo_municipio, municipio
FROM cafe_fuente;
COMMIT;
DROP TABLE temp.cafe_fuente;
