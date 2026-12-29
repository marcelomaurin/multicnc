#!/usr/bin/env bash
# Compila o OpenCascade 7.6.3 (a versao da mcad_occt.dll do Windows) so com os
# modulos que o MultiCAD usa, mais a ponte libmcad_occt.so.
#
# Uso: installer/linux/build_occt.sh <fonte do OCCT> <pasta de saida>
#   fonte: https://codeload.github.com/Open-Cascade-SAS/OCCT/tar.gz/refs/tags/V7_6_3
# Depois: MULTICAD_OCCT_DIR=<pasta de saida> installer/linux/build_release.sh
#
# Rode no Ubuntu mais antigo que o pacote atende (hoje 22.04, por exemplo no
# Docker): a glibc e a libstdc++ dele viram o minimo exigido.
# Requisitos: g++ cmake ninja-build patchelf libfreetype-dev tcl-dev tk-dev
set -euo pipefail
SRC=$(cd "${1:?informe a pasta do fonte do OCCT}" && pwd)
mkdir -p "${2:?informe a pasta de saida}"
OUT=$(cd "$2" && pwd)
HERE=$(cd "$(dirname "$0")/../.." && pwd)
WORK=${OCCT_WORK:-$OUT/work}
mkdir -p "$WORK/build"
cmake -G Ninja -S "$SRC" -B "$WORK/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$WORK/install" \
  -DBUILD_MODULE_ApplicationFramework=OFF -DBUILD_MODULE_Draw=OFF -DBUILD_MODULE_Visualization=OFF \
  -DBUILD_MODULE_DataExchange=OFF -DBUILD_ADDITIONAL_TOOLKITS="TKIGES;TKSTEP" \
  -DBUILD_DOC_Overview=OFF -DUSE_TBB=OFF -Wno-dev
ninja -C "$WORK/build" install
INC=$(dirname "$(find "$WORK/install" -name Standard_Version.hxx | head -1)")
LIB=$(dirname "$(find "$WORK/install" -name 'libTKernel.so' | head -1)")
g++ -std=gnu++17 -O2 -fPIC -shared -fvisibility=hidden -I"$INC" "$HERE/multicad/occt/mcad_occt.cpp" \
  -o "$OUT/libmcad_occt.so" -L"$LIB" -Wl,-rpath-link,"$LIB" \
  -lTKIGES -lTKSTEP -lTKSTEP209 -lTKSTEPAttr -lTKSTEPBase -lTKXSBase -lTKOffset -lTKFillet -lTKBool -lTKBO \
  -lTKPrim -lTKMesh -lTKShHealing -lTKTopAlgo -lTKGeomAlgo -lTKBRep -lTKGeomBase -lTKG3d -lTKG2d -lTKMath -lTKernel
LD_LIBRARY_PATH="$LIB" ldd "$OUT/libmcad_occt.so" | awk -v d="$LIB/" 'index($3, d) == 1 {print $3}' | while read -r f; do
  cp -L "$f" "$OUT/$(basename "$f")"
done
for f in "$OUT"/lib*.so*; do strip --strip-unneeded "$f"; patchelf --set-rpath '$ORIGIN' "$f"; done
cp "$SRC/LICENSE_LGPL_21.txt" "$SRC/OCCT_LGPL_EXCEPTION.txt" "$OUT/"
if LD_LIBRARY_PATH= ldd "$OUT/libmcad_occt.so" | grep 'not found'; then echo "ERRO: faltam bibliotecas" >&2; exit 1; fi
echo "Pronto: $OUT"
