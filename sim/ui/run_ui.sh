#!/usr/bin/env bash
# Prueba rapida de la interfaz y de los timings con Verilator (>= 5).
# Capturas en sim/out/ui_*.ppm
set -e
cd "$(dirname "$0")/../.."
ROOT="$PWD"
OBJ="${TMPDIR:-/tmp}/obj_ui"
mkdir -p sim/out
C=core/cfgtool
cd src/fpga
verilator --cc --exe --build -j 2 -O3 --x-assign fast --x-initial fast \
    -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD \
    --top-module tb_ui --Mdir "$OBJ" -o tb_ui \
    $C/ui_pkg.sv $C/jt_pkg.sv $C/jr_pkg.sv $C/help_pkg.sv "$ROOT/sim/ui/tb_ui.sv" $C/opt_regs.sv $C/ui_top.sv $C/menu_ctrl.sv $C/ui_view.sv \
    $C/video_timing.sv $C/gun_test.sv $C/text_layer.sv $C/test_pattern.sv $C/splash_layer.sv \
    $C/assist_top.sv $C/help_ctrl.sv $C/jr_anim.sv $C/jr_layer.sv $C/bubble_layer.sv "$ROOT/sim/ui/tb_ui.cpp" >/dev/null
"$OBJ/tb_ui" "$ROOT/sim/out"
