#!/usr/bin/env bash
# Simula el core completo con Verilator (>= 5, con --timing). Capturas en sim/out/.
# Los fuentes no se tocan: se trabaja sobre una copia temporal en la que se
# acortan los tiempos largos y se inicializan las maquinas de estados que en la
# FPGA arrancan a 0.
set -e
cd "$(dirname "$0")/.."
ROOT="$PWD"
mkdir -p "$ROOT/sim/out"
TMP="$(mktemp -d)"
cp -r src/fpga/apf src/fpga/core src/fpga/analogizer "$TMP/"
ln -s "$ROOT/sim/out" "$TMP/sim_out"
cd "$TMP"

sed -i 's/^initial begin\r\?$/initial begin\n    hstate = 0; tstate = 0; host_cmd_start = 0;/' core/core_bridge_cmd.v
# "inout reg" del periferico del bridge -> "inout wire" + registro y habilitacion
# (Verilator no admite escribir 'z' en un registro)
P=apf/io_bridge_peripheral.v
sed -i -E 's/^inout +reg +(phy_spi[a-z]+),/inout wire \1,/' $P
sed -i -E "s/\b(phy_spi(mosi|miso|clk)) *<= *1'b[zZ];/spi_oe <= 1'b0;/" $P
sed -i -E 's/\b(phy_spi(mosi|miso|clk)) *<= *([^;]+);/begin \1_o <= \3; spi_oe <= 1; end/' $P
sed -i -E '0,/^\);/s//);\nreg spi_oe = 0;\nreg phy_spimosi_o = 0, phy_spimiso_o = 0, phy_spiclk_o = 0;\nassign phy_spimosi = spi_oe ? phy_spimosi_o : 1'"'"'bz;\nassign phy_spimiso = spi_oe ? phy_spimiso_o : 1'"'"'bz;\nassign phy_spiclk  = spi_oe ? phy_spiclk_o  : 1'"'"'bz;/' $P
# espera a la Pocket: 4 ms en lugar de 5 s; "segundo" de la cuenta atras: 20 ms
sed -i "s/TIMEOUT *= 32'd371_250_000/TIMEOUT = 32'd300_000/" core/cfgtool/cfg_file.sv
sed -i "s/VT_SECOND    = 24'd6_000_000/VT_SECOND    = 24'd120_000/" core/cfgtool/ui_top.sv
# la bienvenida se prueba en sim/ui; aqui se quita para no esperar 2,5 s
sed -i "s/SPLASH_FRAMES = 8'd150/SPLASH_FRAMES = 8'd0/" core/cfgtool/ui_top.sv

verilator --binary --timing -j 2 -O3 --x-assign fast --x-initial fast \
    -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINMISSING \
    --top-module tb_core -o tbv \
    core/cfgtool/ui_pkg.sv core/cfgtool/jt_pkg.sv core/cfgtool/jr_pkg.sv core/cfgtool/help_pkg.sv \
    "$ROOT/sim/tb_core.sv" "$ROOT/sim/stubs.sv" "$ROOT/sim/n64_pad_model.sv" \
    apf/io_bridge_peripheral.v apf/common.v core/core_bridge_cmd.v core/core_top.v \
    core/cfgtool/cfg_file.sv core/cfgtool/menu_ctrl.sv core/cfgtool/ui_view.sv \
    core/cfgtool/ui_top.sv core/cfgtool/text_layer.sv core/cfgtool/video_timing.sv core/cfgtool/gun_test.sv core/cfgtool/opt_regs.sv \
    core/cfgtool/test_pattern.sv core/cfgtool/splash_layer.sv \
    core/cfgtool/assist_top.sv core/cfgtool/help_ctrl.sv core/cfgtool/jr_anim.sv core/cfgtool/jr_layer.sv core/cfgtool/xmas_date.sv core/cfgtool/bubble_layer.sv core/cfgtool/sprite_test.sv core/n64/*.sv \
    analogizer/openFPGA_Pocket_Analogizer.v > build.log 2>&1 || { grep -m20 -i error build.log; exit 1; }
./obj_dir/tbv ${SIM_ARGS:-}
rm -rf "$TMP"
