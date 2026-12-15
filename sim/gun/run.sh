#!/usr/bin/env bash
# GunCon: interfaz + modulo SNAC real + modelo de la pistola (Verilator >= 5).
# Capturas en sim/out/*.ppm
set -e
cd "$(dirname "$0")/../.."
ROOT="$PWD"
mkdir -p sim/out
OBJ="${TMPDIR:-/tmp}/obj_gun"
C=core/cfgtool
A=analogizer
S="$ROOT/sim/gun"
cd src/fpga
verilator --binary --timing -j 2 -O3 --x-assign fast --x-initial fast \
    -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINMISSING \
    --top-module tb_gun --Mdir "$OBJ" -o tb_gun \
    $C/ui_pkg.sv $C/jt_pkg.sv $C/jr_pkg.sv $C/help_pkg.sv "$S/tb_gun.sv" "$S/guncon_model.sv" "$S/stubs_gun.sv" \
    $C/opt_regs.sv $C/ui_top.sv $C/menu_ctrl.sv $C/ui_view.sv $C/video_timing.sv $C/gun_test.sv \
    $C/text_layer.sv $C/test_pattern.sv $C/splash_layer.sv \
    $C/assist_top.sv $C/help_ctrl.sv $C/jr_anim.sv $C/jr_layer.sv $C/bubble_layer.sv \
    $A/openFPGA_Pocket_Analogizer_SNAC.sv $A/guncon_sio.sv $A/ps2_mouse.sv \
    $A/clock_divider_fract.v $A/serlatch_gc.v $A/pcengine_gc.v \
    $A/pcengine_game_controller_multitap.v $A/dualshock_controller.v $A/analogizer_psx.sv \
    > "$OBJ.log" 2>&1 || { grep -m20 -iE "error" "$OBJ.log"; exit 1; }
"$OBJ/tb_gun" "+out=$ROOT/sim/out"
