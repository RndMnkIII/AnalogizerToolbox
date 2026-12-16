#!/usr/bin/env bash
# Prueba de sprite_test.sv con Verilator (>= 5): mide los timings como los veria
# el Analogizer (muestreando en el flanco de subida de ce_pix) y guarda un
# cuadro de cada modo en sim/out/spr_*.ppm
set -e
cd "$(dirname "$0")/../.."
ROOT="$PWD"
OBJ="${TMPDIR:-/tmp}/obj_sprite"
mkdir -p sim/out
C=core/cfgtool
cd src/fpga
verilator --cc --exe --build -j 2 -O3 --x-assign fast --x-initial fast \
    -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD \
    --top-module sprite_test --Mdir "$OBJ" -o tb_sprite \
    $C/jr_pkg.sv $C/sprite_test.sv "$ROOT/sim/sprite/tb_sprite.cpp" >/dev/null
"$OBJ/tb_sprite" "$ROOT/sim/out"
