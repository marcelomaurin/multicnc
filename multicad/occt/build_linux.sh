#!/bin/sh
# Compila libmcad_occt.so (Linux) com o OpenCascade do sistema (apt: libocct-*-dev).
set -e
cd "$(dirname "$0")"
OUT=${1:-../../bin/libmcad_occt.so}
# OpenCascade 7.8+ juntou os tradutores em TKDESTEP/TKDEIGES (o Ubuntu novo do CI usa essa versao);
# o 7.6/7.7 ainda tem TKSTEP*/TKIGES.
# (ls com varios caminhos falha se qualquer um faltar: procura um por um)
if find /usr/lib /usr/local/lib -name 'libTKDESTEP.so*' 2>/dev/null | grep -q .; then
  DE="-lTKDEIGES -lTKDESTEP -lTKDE -lTKXSBase"
else
  DE="-lTKIGES -lTKSTEP -lTKSTEP209 -lTKSTEPAttr -lTKSTEPBase -lTKXSBase"
fi
g++ -std=gnu++17 -O2 -fPIC -shared -fvisibility=hidden -I/usr/include/opencascade mcad_occt.cpp -o "$OUT" \
  $DE -lTKOffset -lTKFillet -lTKBool -lTKBO \
  -lTKPrim -lTKMesh -lTKShHealing -lTKTopAlgo -lTKGeomAlgo -lTKBRep -lTKGeomBase -lTKG3d -lTKG2d \
  -lTKMath -lTKernel
echo "ok: $OUT"
