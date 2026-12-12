#!/bin/sh
# Launch the pricing calculator from Finder or any directory in Terminal.
set -eu
project_dir=$(CDPATH= cd "$(dirname "$0")" && pwd -P)
exec python3 -B "$project_dir/app/pricing_calculator.py"
