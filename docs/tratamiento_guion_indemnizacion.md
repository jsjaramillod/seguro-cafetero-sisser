# Tratamiento de las pólizas con guion en la indemnización

**Decisión del 30 de noviembre de 2026.** En el cotizador, una póliza con `VALOR_INDENIZAÇÃO = '-'` forma parte de la cartera y tiene **resultado de pago desconocido**. Conservamos el guion original y representamos como `NULL` el importe y la etiqueta de pago positivo. Esta decisión se aplica a las pólizas de café de 2016–2024 del extracto SISSER publicado el 3 de septiembre de 2025. [Ficha oficial del archivo](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4).

## Qué aclaran las fuentes oficiales

- **Diccionario de SISSER, página 2.** Define `VALOR_INDENIZAÇÃO` como el importe pagado en caso de siniestro y `EVENTO_PREPONDERANTE` como la causa predominante. El diccionario no especifica qué valor de origen se exporta como guion. [Diccionario de campos](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf#page=2).
- **Resolución CGSR 73/2020, artículo 2 y anexo, puntos 1.1 y 1.2.** Desde enero de 2021 prevé el envío de los avisos y sus actualizaciones. El procedimiento distingue un aviso abierto en actualización (`A`), un cierre con pago (`I`) y un cierre sin pago (`S`). El CSV utilizado carece de ese campo de estado. Por tanto, un importe cero puede coexistir con un siniestro y el guion no permite asignar ninguno de esos estados. [Diário Oficial da União, 23 de junio de 2020, sección 1, página 3](https://pesquisa.in.gov.br/imprensa/servlet/INPDFViewer?captchafield=firstAccess&data=23%2F06%2F2020&jornal=515&pagina=3#page=1).
- **Nota metodológica del Atlas del Seguro Rural, sección 10 y página 22.** La versión de 2022 describe una recopilación de pagos con corte propio para el panel de indemnizaciones. El indicador de pólizas indemnizadas excluye los importes cero. Esa regla de cálculo no establece una equivalencia entre el guion del CSV y el cero. [Origen y corte de los pagos, p. 18](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/nota-metodologica-atlas-do-seguro-rural.docx/@@download/file/Nota%20Metodol%C3%B3gica%20-%20Atlas%20do%20Seguro%20Rural.pdf#page=18) · [Cálculo del indicador, p. 22](https://www.gov.br/agricultura/pt-br/assuntos/riscos-seguro/seguro-rural/dados/nota-metodologica-atlas-do-seguro-rural.docx/@@download/file/Nota%20Metodol%C3%B3gica%20-%20Atlas%20do%20Seguro%20Rural.pdf#page=22).

## Regla para preparar los datos

El resultado que se quiere predecir es **si la póliza tiene un pago positivo registrado al corte**. La ocurrencia de un siniestro y su liquidación definitiva requerirían información adicional.

| Registro en SISSER | Pólizas de café | Etiqueta de pago positivo | Uso en el cotizador |
|---|---:|---|---|
| Importe positivo | 3.717 | `1` | Incluir en el conteo de cartera, en la muestra con etiqueta y en el análisis del importe pagado cuando hay pago. |
| Cero explícito | 5.090 | `0` | Incluir en la cartera y en la muestra con etiqueta. Excluir del promedio condicional de pagos positivos. |
| Guion | 42.300 | `NULL` | Incluir en el conteo de pólizas, la suma de primas y la distribución de la exposición. Excluir del entrenamiento y de las métricas que requieran un resultado de pago conocido. |

En las 42.300 pólizas con guion también falta la causa. Las otras 8.807 tienen un importe y una causa registrados. Este patrón aparece en las nueve aseguradoras. La base conserva el marcador en `indemnizacion_original` y el importe numérico en `indemnizacion_centavos`. [Cruce por aseguradora y año](../resultados/guiones_por_aseguradora_anio.csv) · [Carga de datos](../sql/00_cargar_cafe.sql).

## Consecuencia para la prima

En todo el histórico, **3.717 / 8.807 = 42,21 %** es la proporción de pagos positivos *entre las pólizas con importe informado*. **3.717 / 51.107 = 7,27 %** es la proporción de toda la cartera con pago positivo *confirmado en el extracto*. La frecuencia de pago de las 42.300 restantes sigue abierta. En 2016–2020 todos los importes informados fueron positivos. Calibrar una tarifa directamente con esas filas trasladaría al precio el patrón de registro. [Calidad por cohorte](../resultados/calidad_indemnizaciones_por_anio.csv).

Para explorar el precio, presentar la frecuencia entre informadas junto con la cobertura de etiquetas por año y aseguradora. Para una simulación de cartera, hacer explícito el supuesto sobre la proporción de pagos entre las desconocidas y sobre su importe medio cuando pagan. Identificar el resultado como **prima de escenario** hasta disponer de una frecuencia de cartera validada. Los campos de indemnización y causa se conocen después de contratar y quedan fuera de las variables utilizadas al cotizar.

## Cómo se aplica y cuándo revisarla

La etiqueta de tres estados se puede obtener directamente con esta expresión de SQLite. La comparación conserva `NULL` si el importe es desconocido.

```sql
SELECT indemnizacion_centavos > 0 AS pago_positivo_observado,
       COUNT(*) AS polizas
FROM polizas_cafe
GROUP BY pago_positivo_observado;
```

Revisaremos la regla si el MAPA publica la convención de exportación de estos dos campos para esta versión, o si podemos conciliar las pólizas con un registro completo de avisos, cierres y pagos a una fecha comparable. La comprobación debe distinguir una póliza sin aviso, un aviso pendiente y un cierre sin pago. Cualquier reclasificación quedará acotada a las aseguradoras, años y pólizas que esa evidencia cubra.
