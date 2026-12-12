# Cotizador actuarial de seguro de café en Brasil

**¿Qué prima habría cubierto las indemnizaciones de Brasilseg en Minas Gerais en 2024 y dejado un margen del 5 %?** Construí un cotizador en SQL y Python para responder esa pregunta sobre 2.688 pólizas. En 865, SISSER registró un guion en la indemnización. El modelo conserva los pagos conocidos y permite cambiar qué porcentaje de esas 865 pólizas habría tenido pago y cuánto habría recibido en promedio. [Ficha del caso en una página (PDF)](portafolio/ficha_comercial_brasilseg_mg_2024.pdf)

| Resultado por póliza | Frecuencia de referencia (3,42 %) | Frecuencia supuesta del 30 % |
|---|---:|---:|
| Prima pura | R$ 7.921,52 | R$ 21.319,52 |
| Prima comercial requerida | R$ 11.316,45 | R$ 30.456,45 |
| Prima líquida registrada en promedio | R$ 25.945,18 | R$ 25.945,18 |
| Margen estimado al precio registrado | 44,47 % | −7,17 % |

La decisión cambia al variar un solo supuesto. Con la referencia, la prima registrada cubre el objetivo. Si hubiera pagado el 30 % de los guiones, se necesitarían **R$ 4.511,27 más por póliza**. Ambos escenarios utilizan R$ 156.636,56 por pago positivo y reservan el 15 % del precio para gastos, el 10 % para comisiones y el 5 % para margen. Son supuestos comerciales ilustrativos de un ejercicio retrospectivo. [Supuestos, validación y decisión actuarial](portafolio/caso_cotizacion_brasilseg_mg_2024.md)

## Ejecutar la demo

Desde una copia del repositorio, con Python 3 y su biblioteca estándar, ejecuta lo siguiente.

```sh
python3 app/cotizador.py
```

Verás el caso de referencia. Elige `1`, escribe `30` y pulsa Intro para reproducir la segunda columna de resultados numéricos. Con `r` vuelves a la referencia y con `q` sales. También puedes ajustar el pago medio, los gastos, las comisiones y el margen objetivo. En macOS puedes abrir el lanzador desde Finder. [Guía de cinco minutos](portafolio/guia_cotizador.md) · [Lanzador para Mac](Abrir%20cotizador.command)

## Qué se puede comprobar

| Pregunta | Evidencia |
|---|---|
| ¿Cómo se pasa de pólizas a un precio? | [Carga y limpieza de SISSER](sql/00_cargar_cafe.sql) · [SQL del cotizador](sql/24_cotizador_unificado.sql) |
| ¿Por qué modelar los guiones y cómo se eligió la frecuencia? | [Tratamiento de datos faltantes](docs/tratamiento_guion_indemnizacion.md) · [Prueba histórica de las dos reglas](resultados/brasilseg_mg_reglas_frecuencia_2022_2024.csv) |
| ¿De dónde salen los datos y cómo repetir el análisis? | [Fuente, versión y reconstrucción](datos/README.md) · [Agregados anuales que usa la demo](datos/demo.sql) |
| ¿Cuándo cambia la decisión y cómo se verifica? | [Comparación de márgenes por escenario](resultados/brasilseg_mg_margen_prima_registrada_2024.csv) · [Pruebas del cotizador](pruebas/test_demo_publica.py) |

La demo trabaja con cuatro cohortes anuales agregadas y ejecuta la consulta SQL en memoria. Si existe la base completa en `datos/derivados/cafe.sqlite`, el mismo lanzador la abre en modo de lectura. Para probar los dos escenarios desde cualquier copia del repositorio, ejecuta el siguiente comando. El flujo de GitHub Actions también lo ejecuta con cada actualización de código. [Flujo de verificación](.github/workflows/verificar.yml)

```sh
python3 -B -m unittest discover -s pruebas -p 'test_demo_publica.py'
```
