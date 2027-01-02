#!/usr/bin/env bash
# Toolbox 2 (prototipo): compila el programa, simula la maquina y deja en sim/soc/out/
# las pantallas (.png), el sonido (audio.wav, leido de los pines I2S) y los perfiles que el programa tiene en RAM.
set -e
cd "$(dirname "$0")"
ROOT=../..; FP=$ROOT/src/fpga/core
make -s -C $ROOT/firmware
mkdir -p out; ln -sfn ../$FP/soc/data data 2>/dev/null || true
rm -f data ui; ln -s $FP/soc/data data; ln -s $FP/cfgtool/data ui
python3 ${SCRIPT:-script.py} > out/keys.txt
verilator --binary --timing -j 4 -O3 -CFLAGS -O3 --x-assign fast --x-initial fast -Wno-fatal -Wno-lint -Wno-WIDTH -Wno-MULTIDRIVEN -Wno-TIMESCALEMOD \
  --top-module tb_soc -Mdir out/obj tb_soc.sv $FP/soc/soc_top.sv $FP/soc/soc_ram.sv $FP/soc/pcm8.sv $FP/soc/i2s_out.sv $FP/soc/cpu/VexRiscv_Lite.v \
  $FP/soc/jt51/*.v $FP/cfgtool/video_timing.sv $FP/cfgtool/text_layer.sv > out/build.log 2>&1 || { grep -m20 Error out/build.log; exit 1; }
addr=$(riscv64-unknown-elf-nm $ROOT/firmware/build.elf | awk '$3=="profiles"{print $1}')
out/obj/Vtb_soc +profiles=$((16#$addr)) | grep -v finish
python3 post.py
