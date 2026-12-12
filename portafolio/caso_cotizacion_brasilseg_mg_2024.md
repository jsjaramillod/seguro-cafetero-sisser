# Prima pura para la cartera de café de Minas Gerais

**Caso de cotización retrospectiva · Brasilseg · Cohorte 2024**

## Decisión de precio

**Usaría R$ 7.921,52 por póliza para su vigencia** como referencia técnica de la cartera de 2024. Para las indemnizaciones con guion adoptaría la frecuencia de 2023 (3,42 %) y el pago medio positivo de 2021–2023 (R$ 156.636,56). Mantendría **R$ 7.921,52–20.935,18** como rango de trabajo para discutir la incertidumbre de frecuencia.

La cartera reúne 2.688 pólizas de café. SISSER registra 199 pagos positivos por R$ 16.659.675,34 y 1.624 ceros explícitos. En las otras **865 pólizas (32,18 %)**, un guion deja abierto el resultado de pago. La referencia añade R$ 4.633.358,04 por esos contratos y reparte R$ 21.293.033,38 entre las 2.688 pólizas. La prima pura cubre el costo esperado de indemnizaciones y excluye gastos, comisiones y margen.

## Escenarios que llevaría a la mesa de cotización

| Escenario | Frecuencia entre guiones | Media si paga | Prima pura por póliza | Indemnizaciones / primas |
|---|---:|---:|---:|---:|
| Piso observado | 0,00 % | Sin efecto | R$ 6.197,80 | 23,89 % |
| Referencia · último año | 3,42 % | R$ 156.636,56 | R$ 7.921,52 | 30,53 % |
| Alternativo · acumulado | 29,24 % | R$ 156.636,56 | R$ 20.935,18 | 80,69 % |
| Estrés · experiencia de 2021 | 58,64 % | R$ 170.607,73 | R$ 38.392,26 | 147,97 % |

Los dos escenarios del rango varían únicamente la frecuencia y carecen de probabilidades asignadas. El piso supone que ningún guion tuvo pago. El estrés reproduce conjuntamente la frecuencia y el pago medio de 2021. En ese caso las indemnizaciones llegarían a R$ 103,20 millones frente a **R$ 69,74 millones** de primas líquidas registradas. Al pago medio histórico común se requerirían 339 de los 865 guiones con pago (39,19 %) para igualar o superar las primas. Los importes son nominales.

## Por qué usaría el último año

La frecuencia del último año tuvo menor error absoluto que la acumulada en las dos pruebas que distinguían ambas reglas, 2023 y 2024. En 2022 ambas usaban solo 2021. En la prueba de 2024 se registraron **199 pagos** entre 1.823 pólizas informadas. El último año estimó **62,34** y el acumulado, **533**. La subestimación del último año y la incertidumbre sobre los guiones justifican presentar también el escenario acumulado.

## Qué datos me harían revisar la decisión

1. **Pagos y cierres de los 865 guiones.** Pediría el registro de avisos, pagos y cierres por póliza, con fechas y a un mismo corte. Incorporaría los pagos conciliados, reconocería los cierres sin pago y recalcularía solo lo pendiente. Si los pagos adicionales confirmados de esos contratos superan **R$ 4.633.358,04**, el costo ya conocido rebasa la referencia. Si superan **R$ 39.614.098,32**, también rebasa el extremo alto del rango.
2. **Experiencia de cohortes con más tiempo de liquidación.** Compararía pagos positivos, ceros y pendientes a igual tiempo desde la contratación, por municipio y cobertura. Si una muestra representativa de los guiones liquidados muestra otra frecuencia, actualizaría la tasa. Si cambia el importe medio entre los positivos, revisaría la severidad por separado. Con la severidad actual, **un punto porcentual adicional** de frecuencia en los guiones añade **R$ 504,06** por póliza de la cartera.
3. **Exposición y condiciones de la cartera a cotizar.** Antes de aplicar la cifra a una renovación, pediría distribución municipal, sumas aseguradas, coberturas, deducibles y vigencias de la cartera propuesta. Reponderaría los segmentos si cambia la mezcla y actualizaría los pagos a la moneda de la nueva vigencia. La referencia de este caso incorpora pagos ya conocidos de 2024 y sirve como comparación retrospectiva.

## Trazabilidad

El análisis usa el extracto SISSER 2016–2024 publicado el 3 de septiembre de 2025 y agrupa las pólizas por año de contratación. La prima pura se calcula como (indemnizaciones conocidas + guiones × frecuencia supuesta × pago medio positivo) / pólizas, con las cifras sin redondear. [Ficha oficial de SISSER](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4).

Desde la raíz del proyecto, `sqlite3 datos/derivados/cafe.sqlite < sql/reconstruir.sql` regenera las tablas de soporte. [Validación de las dos reglas](../resultados/brasilseg_mg_reglas_frecuencia_2022_2024.csv) · [Primas de referencia y acumulada](../resultados/brasilseg_mg_prima_por_regla_2024.csv) · [Escenarios de estrés](../resultados/brasilseg_mg_cruce_frecuencia_pago_medio_2024.csv) · [SQL de la prima por regla](../sql/18_brasilseg_mg_prima_por_regla.sql).
