#!/usr/bin/env bash
# Raton PS/2: modulo SNAC real + modelo de raton (Verilator >= 5).
set -e
cd "$(dirname "$0")"
A="$PWD/../../src/fpga/analogizer"
OBJ="${TMPDIR:-/tmp}/obj_mouse"
verilator --binary --timing -j 2 -O3 --x-assign fast --x-initial fast \
    -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINMISSING \
    --top-module tb_mouse --Mdir "$OBJ" -o tb_mouse \
    tb_mouse.sv ps2_keyboard_stub.sv "$A/openFPGA_Pocket_Analogizer_SNAC.sv" "$A/ps2_mouse.sv" "$A/guncon_sio.sv" \
    "$A/clock_divider_fract.v" "$A/serlatch_gc.v" "$A/pcengine_gc.v" \
    "$A/pcengine_game_controller_multitap.v" "$A/dualshock_controller.v" "$A/analogizer_psx.sv" \
    > "$OBJ.log" 2>&1 || { grep -m20 -iE "error" "$OBJ.log"; exit 1; }
"$OBJ/tb_mouse"
