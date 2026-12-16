#!/bin/bash
# Prueba de xmas_date (fecha de la Pocket -> look navideno).  Uso: bash sim/xmas/run.sh
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"; cd "$TMP"
verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-TIMESCALEMOD --top-module tb_xmas \
    "$ROOT/sim/xmas/tb_xmas.sv" "$ROOT/src/fpga/core/cfgtool/xmas_date.sv" > build.log 2>&1 || { grep -m20 -i error build.log; exit 1; }
./obj_dir/Vtb_xmas
rm -rf "$TMP"
