-- Ejecutar desde la raíz: sqlite3 datos/derivados/cafe.sqlite < sql/reconstruir.sql
.bail on
.read sql/00_cargar_cafe.sql
.read sql/01_cafe_2024.sql
.read sql/02_calidad_indemnizaciones.sql
.read sql/03_guiones_por_aseguradora.sql
.read sql/04_prima_pura_2024.sql
.read sql/05_validacion_temporal.sql
.read sql/06_mezcla_aseguradoras.sql
.read sql/07_descomposicion_frecuencia.sql
.read sql/08_brasilseg_por_estado.sql
.read sql/09_brasilseg_mg_por_municipio.sql
.read sql/10_brasilseg_mg_sensibilidad_guiones.sql
.read sql/11_brasilseg_mg_prima_pura_2024.sql
.read sql/12_brasilseg_mg_umbral_indemnizaciones_primas.sql
.read sql/13_brasilseg_mg_referencias_historicas.sql
.read sql/14_brasilseg_mg_cruce_frecuencia_pago_medio.sql
.read sql/15_brasilseg_mg_descomposicion_escenarios.sql
.read sql/16_brasilseg_mg_validacion_historica.sql
.read sql/17_brasilseg_mg_reglas_frecuencia.sql
.read sql/18_brasilseg_mg_prima_por_regla.sql

-- Ejemplo del cotizador en lectura, con 10 % de frecuencia y R$ 100.000 por pago.
.parameter set :frecuencia_pct 10
.parameter set :pago_medio_brl 100000
.headers on
.mode csv
.once resultados/brasilseg_mg_cotizador_2024.csv
.read sql/19_brasilseg_mg_cotizador.sql
.parameter unset :frecuencia_pct
.parameter unset :pago_medio_brl

-- Cotización comercial sobre la referencia de riesgo, con las cargas ilustrativas.
.parameter set :gastos_pct 15
.parameter set :comisiones_pct 10
.parameter set :margen_pct 5
.headers on
.mode csv
.once resultados/brasilseg_mg_cotizador_comercial_2024.csv
.read sql/20_brasilseg_mg_cotizador_comercial.sql
.parameter unset :gastos_pct
.parameter unset :comisiones_pct
.parameter unset :margen_pct

-- Comparación de los cuatro escenarios con la prima líquida registrada y cargas de 15/10/5.
.parameter set :gastos_pct 15
.parameter set :comisiones_pct 10
.parameter set :margen_pct 5
.headers on
.mode csv
.once resultados/brasilseg_mg_margen_prima_registrada_2024.csv
.read sql/21_brasilseg_mg_margen_prima_registrada.sql
.parameter unset :gastos_pct
.parameter unset :comisiones_pct
.parameter unset :margen_pct

-- Holgura por municipio con las cargas por defecto, junto al total estatal de control.
.parameter unset :codigo_municipio
.headers on
.mode csv
.once resultados/brasilseg_mg_margen_por_municipio_2024.csv
.read sql/22_brasilseg_mg_margen_por_municipio.sql

-- Campos Gerais. Máximos de pólizas con pago y de pago medio para conservar un margen del 5 %.
.parameter unset :pago_medio_brl
.parameter set :ver_limites 0
.headers on
.mode csv
.once resultados/campos_gerais_umbral_guiones_2024.csv
.read sql/23_campos_gerais_umbral_guiones_2024.sql
.parameter set :ver_limites 1
.once resultados/campos_gerais_pago_medio_maximo_por_conteo_2024.csv
.read sql/23_campos_gerais_umbral_guiones_2024.sql
.parameter unset :ver_limites

-- Cotizador principal. Exportar la referencia histórica con las cargas ilustrativas por defecto.
.parameter unset :frecuencia_pct
.parameter unset :pago_medio_brl
.parameter unset :gastos_pct
.parameter unset :comisiones_pct
.parameter unset :margen_pct
.headers on
.mode csv
.once resultados/cotizador_unificado_referencia_2024.csv
.read sql/24_cotizador_unificado.sql
