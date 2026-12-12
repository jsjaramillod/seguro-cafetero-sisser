# Una cotización en cinco minutos

**Seguro de café · Brasilseg · Minas Gerais · Cohorte 2024**

Para compartir la decisión con el equipo de suscripción, usa la [ficha comercial de una página](ficha_comercial_brasilseg_mg_2024.pdf).

**Pregunta de suscripción.** ¿Qué prima por póliza cubriría las indemnizaciones esperadas y dejaría un margen del 5 %? ¿Seguiría alcanzando la prima registrada si más pólizas con indemnización desconocida hubieran tenido pago?

## 1. Abre la cotización de referencia

En Finder, abre la carpeta del proyecto en el escritorio y haz doble clic en **[Abrir cotizador.command](../Abrir%20cotizador.command)**. Se abre una ventana de Terminal con la cotización lista. Funciona localmente con Python 3 y la base SQLite del proyecto.

En 2024 hubo **2.688 pólizas**, con **R$ 16.659.675,34** en indemnizaciones conocidas. Otras **865 pólizas** tenían un guion. La referencia supone que entre esos guiones hubo pago con la frecuencia observada en 2023 (33 de 965 pólizas informadas) y que su importe medio fue el de los 533 pagos positivos de 2021 a 2023. Los porcentajes de gastos, comisiones y margen son ilustrativos y se aplican al precio comercial.

| Supuesto o resultado | Referencia | Cambiando solo la frecuencia |
|---|---:|---:|
| Frecuencia de pago entre los guiones | 3,42 % | 30,00 % |
| Pago medio si hubo pago | R$ 156.636,56 | R$ 156.636,56 |
| Gastos / comisiones / margen objetivo | 15 % / 10 % / 5 % | 15 % / 10 % / 5 % |
| Prima pura por póliza | R$ 7.921,52 | R$ 21.319,52 |
| Prima comercial requerida por póliza | R$ 11.316,45 | R$ 30.456,45 |
| Prima líquida registrada por póliza | R$ 25.945,18 | R$ 25.945,18 |
| Margen estimado al precio registrado | 44,47 % | −7,17 % |
| ¿Se alcanza el objetivo al precio registrado? | Sí | No |

## 2. Cambia un supuesto y toma una decisión

Elige **1**, escribe **30** y pulsa Intro. La prima comercial requerida pasa a R$ 30.456,45. Faltarían **R$ 4.511,27 por póliza** para sostener el objetivo al precio registrado. El 30 % es una prueba de sensibilidad cercana a la frecuencia histórica acumulada del 29,24 %. No expresa una probabilidad observada entre los guiones. Pulsa **r** para volver a la referencia o **q** para salir. Los cinco supuestos pueden modificarse por separado.

## Guion para una entrevista de cinco minutos

| Tiempo | Qué mostrar | Qué decir |
|---|---|---|
| 0:00–1:00 | La pregunta de la ficha | «Quise saber si la prima de la cartera de café de Brasilseg en 2024 habría cubierto los pagos y dejado un margen del 5 %. El primer problema fue decidir qué hacer con 865 pólizas cuya indemnización figuraba con un guion». |
| 1:00–2:00 | La cotización inicial | «Tomé como referencia la frecuencia del año anterior. Fue la que mejor aproximó los pagos informados en las dos cohortes donde podía distinguirla del histórico acumulado. Con ese supuesto, calculé R$ 7.921,52 de costo esperado y R$ 11.316,45 de precio requerido por póliza». |
| 2:00–3:30 | Edita la frecuencia con **1**, introduce **30** y pulsa Intro | «Elegí el 30 % porque el acumulado histórico era cercano, un 29,24 %. Al subir la frecuencia, la prima comercial requerida supera en R$ 4.511,27 a la registrada. El margen al precio registrado pasa de 44,47 % a −7,17 %». |
| 3:30–5:00 | El cruce en el gráfico y la decisión | «Con el pago medio histórico, el punto de cambio está cerca del 23,74 %. Con hasta 205 pagos entre las 865 pólizas aún se alcanza el objetivo. Con 206 ya se pierde. Pediría las liquidaciones y los expedientes abiertos para decidir qué supuesto revisar». |

Si te preguntan por una renovación, explica que el ejercicio usa la cohorte 2024 y reales nominales por póliza y por vigencia. Para cotizar la próxima vigencia contrastarías la prima devengada y los costos reales, y actualizarías la severidad, la exposición y las condiciones de cobertura.

## 3. Comprueba el cálculo

La [consulta unificada](../sql/24_cotizador_unificado.sql) calcula una sola fila con los cinco supuestos. La prima pura reparte los pagos conocidos más el costo esperado de los guiones entre todas las pólizas. La comercial divide la pura por la fracción del precio disponible para indemnizaciones. El margen al precio registrado descuenta gastos, comisiones e indemnizaciones esperadas. La brecha es la prima comercial requerida menos la registrada. Una brecha positiva indica que la registrada no alcanza el objetivo. La comparación utiliza cifras sin redondear.

Desde la raíz del proyecto, este comando reproduce la misma demostración directamente en SQLite.

```sh
sqlite3 -line :memory: \
  ".read datos/demo.sql" \
  ".parameter set :frecuencia_pct 30" \
  ".read sql/24_cotizador_unificado.sql"
```

Si omites la línea del parámetro, obtendrás la referencia. También puedes editar la única fila `VALUES` de la consulta. Un parámetro `NULL` conserva su referencia y un cero explícito se usa como cero. [Resultado de referencia en CSV](../resultados/cotizador_unificado_referencia_2024.csv) · [Origen y validación de los supuestos](caso_cotizacion_brasilseg_mg_2024.md).
