-- Agregados anuales de las pólizas de café de Brasilseg en Minas Gerais.
-- Los conteos y las sumas en centavos salen de la consulta documentada en datos/README.md.
CREATE TEMP TABLE cohortes_demo (
    anio INTEGER PRIMARY KEY,
    polizas INTEGER, informadas INTEGER, positivas INTEGER, guiones INTEGER,
    primas_ct INTEGER, pagos_ct INTEGER
);
INSERT INTO cohortes_demo VALUES
    (2021, 3642, 706, 414, 2936, 4490772134, 7063160067),
    (2022, 1574, 152, 86, 1422, 3354271427, 1020255973),
    (2023, 1410, 965, 33, 445, 4039936278, 265312426),
    (2024, 2688, 1823, 199, 865, 6974063824, 1665967534);

-- Reúne los mismos campos de la referencia histórica que consume el cotizador unificado.
CREATE TEMP VIEW prima_por_regla_brasilseg_mg_2024 AS
SELECT 'ultimo_anio' AS regla, actual.polizas, actual.guiones,
       actual.pagos_ct / 100.0 AS pagos_conocidos_brl,
       actual.primas_ct / 100.0 AS primas_liquidas_brl,
       100.0 * (1.0 * anterior.positivas / anterior.informadas) AS frecuencia_guiones_pct,
       (SELECT sum(pagos_ct) / (100.0 * sum(positivas))
        FROM cohortes_demo WHERE anio BETWEEN 2021 AND 2023) AS pago_medio_comun_brl
FROM cohortes_demo AS actual CROSS JOIN cohortes_demo AS anterior
WHERE actual.anio = 2024 AND anterior.anio = 2023;
