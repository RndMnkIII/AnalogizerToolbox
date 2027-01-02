#!/usr/bin/env bash
# Renderiza la musica a WAV en segundos:  tools/render_song/run.sh 2400 /tmp/song.wav say0@20 ok@600
set -e
D="$(cd "$(dirname "$0")" && pwd)"; R="$D/../.."; B=/tmp/render_song${SONG:-}; mkdir -p $B
gcc -O2 ${SONG:+-DSONG_$SONG} -DHOST -I"$D" -I"$R/firmware" -Wall -c "$R/firmware/sound.c" -o $B/sound.o
rm -f $B/obj/render                            # verilator no se entera de que ha cambiado sound.o
verilator --cc --exe --build -j 2 -O3 -CFLAGS "-O3 -I$R/firmware -I$D" --x-assign 0 --x-initial 0 -Wno-fatal -Wno-lint -Wno-WIDTH --top-module jt51 -Mdir $B/obj -o render "$D/main.cpp" $B/sound.o "$R"/src/fpga/core/soc/jt51/*.v > $B/log 2>&1 || { grep -m8 -i error $B/log; exit 1; }
F=$1; O=$2; shift 2
$B/obj/render $F $B/a.raw "$@"
ffmpeg -y -loglevel error -f s16le -ar 48000 -ac 2 -i $B/a.raw "$O"
