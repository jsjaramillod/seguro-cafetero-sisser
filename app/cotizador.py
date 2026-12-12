"""Interfaz local del cotizador de Brasilseg. Todos los cálculos se ejecutan en SQLite."""
from contextlib import closing
import math
from pathlib import Path
import re
import sqlite3
import sys


PROYECTO = Path(__file__).resolve().parents[1]
BASE = PROYECTO / "datos" / "derivados" / "cafe.sqlite"
CONSULTA = PROYECTO / "sql" / "24_cotizador_unificado.sql"
CAMPOS = (
    ("frecuencia_pct", "frecuencia_guiones_pct", "Frecuencia de pago entre los guiones", "%"),
    ("pago_medio_brl", "pago_medio_brl", "Pago medio de un guion si paga", "R$"),
    ("gastos_pct", "gastos_pct", "Gastos", "%"),
    ("comisiones_pct", "comisiones_pct", "Comisiones", "%"),
    ("margen_pct", "margen_objetivo_pct", "Margen objetivo", "%"),
)
REFERENCIA = dict.fromkeys(campo[0] for campo in CAMPOS)


def numero(valor):
    return format(valor, ",.2f").translate(str.maketrans({",": ".", ".": ",", "-": "−"}))


def importe(valor):
    return "R$ " + numero(valor)


def leer_numero(texto):
    if not re.fullmatch(r"[+-]?(?:[0-9]+(?:[.,][0-9]+)?|[.,][0-9]+)", texto):
        raise ValueError
    valor = float(texto.replace(",", "."))
    if not math.isfinite(valor):
        raise ValueError
    return valor


def mostrar(fila, parametros):
    referencia = all(valor is None for valor in parametros.values())
    print("\n" + ("REFERENCIA" if referencia else "TU ESCENARIO") + "  ·  Brasilseg, café, Minas Gerais, 2024")
    for indice, (_, columna, etiqueta, unidad) in enumerate(CAMPOS, 1):
        valor = importe(fila[columna]) if unidad == "R$" else numero(fila[columna]) + " %"
        print(f"  {indice}  {etiqueta:<38} {valor}")
    print("\nResultados por póliza y por vigencia")
    for etiqueta, columna in (
        ("Prima pura", "prima_pura_brl"),
        ("Prima comercial requerida", "prima_comercial_brl"),
        ("Prima líquida registrada en promedio", "prima_registrada_brl"),
        ("Diferencia (requerida menos registrada)", "brecha_precio_brl"),
    ):
        print(f"     {etiqueta:<39} {importe(fila[columna])}")
    decision = "alcanza" if fila["cumple_objetivo"] else "queda por debajo de"
    print(f"\nAl precio registrado, el margen estimado es {numero(fila['margen_al_precio_registrado_pct'])} %.")
    print(f"Con estos supuestos, {decision} tu objetivo del {numero(fila['margen_objetivo_pct'])} %.")


def ejecutar(db, sql):
    def cotizar(parametros):
        fila = db.execute(sql, parametros).fetchone()
        if fila is None:
            raise RuntimeError("No hay una fila de referencia para esta cartera.")
        return fila

    parametros = REFERENCIA.copy()
    fila = cotizar(parametros)
    if fila["estado"] != "OK":
        raise RuntimeError(fila["estado"])
    print("COTIZADOR DE SEGURO CAFETERO")
    print("Caso retrospectivo. Importes nominales en reales.")
    mostrar(fila, parametros)
    print("\nPara probarlo, elige 1 e introduce 30 para ver qué pasa si paga el 30 % de los guiones.")
    while True:
        opcion = input("\nElige 1–5 para editar, r para restablecer o q para salir > ").strip().lower()
        if opcion == "q":
            return
        if opcion == "r":
            parametros = REFERENCIA.copy()
            fila = cotizar(parametros)
            mostrar(fila, parametros)
            continue
        if opcion not in ("1", "2", "3", "4", "5"):
            print("Elige un número del 1 al 5, r o q.")
            continue
        clave, _, etiqueta, unidad = CAMPOS[int(opcion)-1]
        print(f"{etiqueta} ({unidad}). Usa punto o coma decimal, sin separador de miles.")
        texto = input("Nuevo valor, o pulsa Intro para conservar el actual > ").strip()
        if not texto:
            continue
        try:
            valor = leer_numero(texto)
        except ValueError:
            print("Escribe un número, por ejemplo 3,5 o 100000. Se conserva tu escenario.")
            continue
        candidato = dict(parametros, **{clave: valor})
        nueva = cotizar(candidato)
        if nueva["estado"] != "OK":
            print(f"{nueva['estado']} Se conserva tu escenario.")
            continue
        parametros, fila = candidato, nueva
        mostrar(fila, parametros)


def main():
    try:
        sql = CONSULTA.read_text(encoding="utf-8")
        destino = BASE.as_uri() + "?mode=ro" if BASE.is_file() else ":memory:"
        with closing(sqlite3.connect(destino, uri=True)) as db:
            if destino == ":memory:":
                db.executescript((PROYECTO / "datos" / "demo.sql").read_text(encoding="utf-8"))
            db.row_factory = sqlite3.Row
            ejecutar(db, sql)
    except (EOFError, KeyboardInterrupt):
        print()
    except (OSError, sqlite3.Error, RuntimeError) as error:
        print(f"No se pudo abrir el cotizador. {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
