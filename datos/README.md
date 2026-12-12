# Procedencia y reproducción

El proyecto utiliza la publicación SISSER del 3 de septiembre de 2025 del Ministerio de Agricultura de Brasil. La cohorte se define por el año de contratación. Los campos monetarios se importan en centavos de real y el campo original de indemnización distingue ceros y guiones. [Ficha oficial y descarga](https://dados.agricultura.gov.br/dataset/sisser3/resource/54e04a6b-15b3-4bda-a330-b8e805deabe4) · [Diccionario oficial](https://dados.agricultura.gov.br/dataset/baefdc68-9bad-4204-83e8-f2888b79ab48/resource/2c5c55d0-1473-4749-b08f-cfaf887a9fa3/download/dicionariodedados-sisser.pdf)

La demostración incluye cuatro filas de Brasilseg en Minas Gerais, una por año de 2021 a 2024. Conserva cantidades de pólizas e importes totales. La frecuencia de referencia usa los pagos positivos de 2023 entre sus pólizas informadas. La severidad usa todas las pólizas positivas de 2021 a 2023, ponderando cada pago por igual. [Datos agregados](demo.sql)

## Reconstruir el histórico completo

Desde la raíz del proyecto, crea las carpetas locales con `mkdir -p datos/originales datos/derivados resultados`. Descarga el recurso de la ficha oficial y extrae el CSV de la publicación indicada. En los ejemplos siguientes, sustituye `/ruta/al/extracto.csv` por el archivo que extrajiste. El CSV de origen usa ISO-8859-1 y punto y coma. El SHA-256 del CSV descomprimido de esta versión es `9948d9b9be80036142ca022c47409df89ad545557e7ff3615f91f720f5fb9095`.

```sh
gzip -c "/ruta/al/extracto.csv" > datos/originales/sisser_2016_2024.csv.gz
sqlite3 datos/derivados/cafe.sqlite < sql/reconstruir.sql
python3 -B -m unittest discover -s pruebas
```

La reconstrucción completa usa SQLite 3.37 o posterior, gzip e iconv. En macOS y Linux puede verificarse el CSV con `shasum -a 256 "/ruta/al/extracto.csv"`. El extracto y la base generada se conservan en la máquina que ejecuta la reconstrucción. El original incluye campos de identificación del asegurado, de su póliza y de ubicación.

## Comprobar las cuatro filas

Una vez reconstruida la base, ejecuta esta consulta sobre `datos/derivados/cafe.sqlite` y compara las filas con los datos de la demostración.

```sql
SELECT anio, count(*) AS polizas, count(indemnizacion_centavos) AS informadas,
       count(*) FILTER (WHERE indemnizacion_centavos > 0) AS positivas,
       count(*) FILTER (WHERE indemnizacion_original = '-') AS guiones,
       sum(prima_centavos) AS primas_ct, sum(indemnizacion_centavos) AS pagos_ct
FROM polizas_cafe
WHERE uf = 'MG' AND aseguradora = 'BRASILSEG COMPANHIA DE SEGUROS'
  AND anio BETWEEN 2021 AND 2024
GROUP BY anio
ORDER BY anio;
```
