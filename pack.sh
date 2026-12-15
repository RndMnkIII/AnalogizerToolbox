#!/usr/bin/env bash
# Empaqueta el core tras compilar en Quartus: invierte los bits del .rbf y arma
# release/ (Cores, Platforms, Assets) + el ZIP para descomprimir en la SD.
# Uso: ./pack.sh [ruta/al/fichero.rbf]   (por defecto src/fpga/output_files/ap_core.rbf)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
CORE="RndMnkIII.AnalogizerToolbox"
RBF="${1:-$ROOT/src/fpga/output_files/ap_core.rbf}"
[ -f "$RBF" ] || { echo "ERROR: no encuentro $RBF (compila antes en Quartus)"; exit 1; }
OUT="$ROOT/release"
rm -rf "$OUT"
mkdir -p "$OUT/Assets/analogizer/common" "$OUT/Assets/jtpatreon/common"
# una carpeta vacia no sobrevive en algunos descompresores (movil, sobre todo): cada
# una lleva un texto pequeno para que se cree siempre
echo "Analogizer Toolbox saves analogizer.bin in this folder. Keep it." > "$OUT/Assets/analogizer/common/AnalogizerToolbox.txt"
echo "Analogizer Toolbox saves crtcfg.bin in this folder, which the jtcores read. Keep it." > "$OUT/Assets/jtpatreon/common/AnalogizerToolbox.txt"
cp -r "$ROOT/dist/Cores" "$ROOT/dist/Platforms" "$OUT/"
python3 -I - "$RBF" "$OUT/Cores/$CORE/bitstream.rbf_r" <<'PY'
import sys
lut = bytes(int(f"{b:08b}"[::-1], 2) for b in range(256))
open(sys.argv[2], 'wb').write(open(sys.argv[1], 'rb').read().translate(lut))
PY
ZIP="$ROOT/$CORE.zip"
rm -f "$ZIP"
( cd "$OUT" && zip -rq "$ZIP" Cores Platforms Assets )
echo "OK: $OUT  y  $ZIP  (descomprimir en la raiz de la SD)"
