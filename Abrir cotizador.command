#!/bin/sh
# Este lanzador funciona desde Finder y desde cualquier directorio en Terminal.
set -eu
proyecto=$(CDPATH= cd "$(dirname "$0")" && pwd -P)
exec python3 -B "$proyecto/app/cotizador.py"
