-- Desde la raíz del proyecto y con la base del hito de prima pura:
-- sqlite3 datos/derivados/cafe.sqlite < sql/13_brasilseg_mg_referencias_historicas.sql
.bail on
BEGIN;
DROP VIEW IF EXISTS referencias_historicas_brasilseg_mg_2024;
CREATE VIEW referencias_historicas_brasilseg_mg_2024 AS
WITH historico AS (
    -- 1. Usar las pólizas de café de la misma aseguradora y estado. El cero
    -- explícito entra en informadas. Cada año aporta su propio par de supuestos.
    SELECT anio AS anio_referencia, count(*) AS polizas_ref,
           count(indemnizacion_centavos) AS informadas_ref,
           count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas_ref,
           sum(indemnizacion_centavos) AS pagos_ref_ct
    FROM polizas_cafe
    WHERE aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS' AND uf = 'MG'
      AND anio BETWEEN 2021 AND 2023
    GROUP BY anio
), escenarios AS (
    -- 2. El costo esperado de un guion es frecuencia por pago medio positivo:
    -- (positivas / informadas) * (pagos / positivas) = pagos / informadas.
    -- Conservar la fracción en centavos evita redondear conteos o importes.
    SELECT h.*, b.guiones AS guiones_2024, b.pagos_informados_ct, b.primas_ct,
           b.guiones * h.pagos_ref_ct AS numerador_pago_guiones,
           b.pagos_informados_ct * h.informadas_ref + b.guiones * h.pagos_ref_ct AS numerador_total
    FROM historico h CROSS JOIN base_prima_pura_brasilseg_mg_2024 b
)
SELECT anio_referencia, polizas_ref, informadas_ref, positivas_ref,
       100.0 * informadas_ref / polizas_ref AS cobertura_ref_pct,
       100.0 * positivas_ref / nullif(informadas_ref, 0) AS frecuencia_ref_pct,
       pagos_ref_ct / (100.0 * nullif(positivas_ref, 0)) AS pago_medio_positivo_ref_brl,
       guiones_2024, 1.0 * guiones_2024 * positivas_ref / nullif(informadas_ref, 0) AS guiones_con_pago_esperados,
       -- Mínimo entero del hito anterior, esta vez con la media de cada año.
       CASE WHEN pagos_informados_ct >= primas_ct THEN 0
            WHEN pagos_ref_ct > 0 THEN ((primas_ct - pagos_informados_ct) * positivas_ref + pagos_ref_ct - 1)
                                       / pagos_ref_ct END AS guiones_requeridos_a_esa_media,
       pagos_informados_ct / 100.0 AS indemnizaciones_informadas_2024_brl,
       numerador_pago_guiones / (100.0 * nullif(informadas_ref, 0)) AS pago_esperado_guiones_brl,
       numerador_total / (100.0 * nullif(informadas_ref, 0)) AS indemnizaciones_totales_esperadas_brl,
       primas_ct / 100.0 AS primas_liquidas_2024_brl,
       (numerador_total - primas_ct * informadas_ref) / (100.0 * nullif(informadas_ref, 0)) AS diferencia_sobre_primas_brl,
       100.0 * numerador_total / nullif(primas_ct * informadas_ref, 0) AS indemnizaciones_sobre_primas_pct,
       numerador_total >= primas_ct * informadas_ref AS alcanza_primas
FROM escenarios;
COMMIT;

.headers on
.mode csv
.once resultados/brasilseg_mg_referencias_historicas_2024.csv
SELECT anio_referencia, polizas_ref, informadas_ref, positivas_ref,
       round(cobertura_ref_pct, 4) AS cobertura_ref_pct, round(frecuencia_ref_pct, 4) AS frecuencia_ref_pct,
       round(pago_medio_positivo_ref_brl, 2) AS pago_medio_positivo_ref_brl, guiones_2024,
       round(guiones_con_pago_esperados, 4) AS guiones_con_pago_esperados, guiones_requeridos_a_esa_media,
       indemnizaciones_informadas_2024_brl, round(pago_esperado_guiones_brl, 2) AS pago_esperado_guiones_brl,
       round(indemnizaciones_totales_esperadas_brl, 2) AS indemnizaciones_totales_esperadas_brl,
       primas_liquidas_2024_brl, round(diferencia_sobre_primas_brl, 2) AS diferencia_sobre_primas_brl,
       round(indemnizaciones_sobre_primas_pct, 4) AS indemnizaciones_sobre_primas_pct, alcanza_primas
FROM referencias_historicas_brasilseg_mg_2024
ORDER BY anio_referencia;
