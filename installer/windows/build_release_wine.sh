#!/usr/bin/env bash
# Gera o setup Windows x64 no Linux: compilacao cruzada win64 (FPC/Lazarus),
# testes de console win64 rodando no Wine e Inno Setup (ISCC.exe) no Wine.
# Mesmos passos e saidas do build_release.ps1.
#
# Requisitos: lazbuild, fpc com as units x86_64-win64 (RTL e pacotes), wine
# (32 e 64 bits), python3 com Pillow e o Inno Setup 6.3+ (ISCC.exe).
#
#   ISCC=/caminho/ISCC.exe installer/windows/build_release_wine.sh 0.16 016 [--allow-dirty]
#
# MULTICNC_CHATGPT_DIR aponta para o repositorio CHATGPT (padrao: ../CHATGPT).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
DEFAULT_VERSION="0.34"
DEFAULT_SEQ="034"
if [ -f "$ROOT/installer/VERSION.ini" ]; then
  v_ini=$(sed -n 's/^[[:space:]]*AppVersion[[:space:]]*=[[:space:]]*\([^[:space:]\r]*\).*/\1/p' "$ROOT/installer/VERSION.ini" | head -n 1)
  s_ini=$(sed -n 's/^[[:space:]]*SetupSeq[[:space:]]*=[[:space:]]*\([^[:space:]\r]*\).*/\1/p' "$ROOT/installer/VERSION.ini" | head -n 1)
  [ -n "$v_ini" ] && DEFAULT_VERSION="$v_ini"
  [ -n "$s_ini" ] && DEFAULT_SEQ="$s_ini"
fi
VERSION=${1:-$DEFAULT_VERSION}
SEQ=${2:-$DEFAULT_SEQ}
ALLOW_DIRTY=${3:-}
cd "$ROOT"
DIST="$ROOT/dist"; APP="$DIST/app"; BIN="$ROOT/bin"
WINE=${WINE:-wine}
ISCC=${ISCC:?defina ISCC com o caminho do ISCC.exe}
LAZBUILD=${LAZBUILD:-lazbuild}
FPC_BIN=${FPC:-fpc}
CHATGPT=${MULTICNC_CHATGPT_DIR:-$(dirname "$ROOT")/CHATGPT}
[[ "$SEQ" =~ ^[0-9]{3,6}$ ]] || { echo "SetupSeq invalido: $SEQ"; exit 1; }
if [ "$ALLOW_DIRTY" != "--allow-dirty" ] && [ -n "$(git status --porcelain)" ]; then
  echo "A release exige uma arvore Git limpa. Para build local use --allow-dirty."; exit 1
fi
rm -rf "$APP"
mkdir -p "$APP" "$BIN" "$DIST/build-logs"
# dependencias do CHATGPT, como no build_release.ps1
CONFIG="$DIST/compiler-dependencies.cfg"
: > "$CONFIG"
for folder in "pacote/AI" "pacote/AI Input/AISerial" "pacote/AI Simulation/Marlin" "pacote/AI Input/AISockets" "pacote/AI Input/AIVirtualSerial"; do
  [ -d "$CHATGPT/$folder" ] && echo "-Fu$CHATGPT/$folder" >> "$CONFIG"
done
# o lazbuild 3.0 nao tem --opt: um compilador "embrulhado" le o mesmo arquivo
WRAP="$DIST/fpc-win64.sh"
FPC_PATH="$(command -v "$FPC_BIN")"
printf '#!/bin/sh\nexec "%s" "@%s" "$@"\n' "$FPC_PATH" "$CONFIG" > "$WRAP"
chmod +x "$WRAP"
TARGETS=(
  "multiproject/src/app/multiproject|multiproject"
  "multiarm/src/app/multiarm|multiarm"
  "multiarm/src/cli/multiarmc|multiarmc"
  "multicad/src/app/multicad|multicad"
  "multiscan3d/src/app/multiscan3d|multiscan3d"
  "multiassembly/src/app/multiassembly|multiassembly"
  "multiphysics/src/app/multiphysics|multiphysics"
  "multicam/src/app/multicam|multicam"
  "multislicer/src/app/multislicer|multislicer"
  "makepcb/src/app/makepcb|makepcb"
  "makerouter/src/app/makerouter|makerouter"
  "routerart/src/app/routeart|routeart"
  "routerpcb/src/app/routerpcb|routerpcb"
  "laserpcb/src/app/laserpcb|laserpcb"
  "laserart/src/app/laserart|laserart"
  "src/app/multicnc|multicnc"
  "multisuite/src/tray/multisuite_tray|multisuite_tray"
  "src/simucnc/simucnc|SimuCNC"
)
for t in "${TARGETS[@]}"; do
  project=${t%%|*}; name=${t##*|}
  echo "Compilando $name..."
  log="$DIST/build-logs/$name.log"
  if ! "$LAZBUILD" -B --cpu=x86_64 --os=win64 --ws=win32 --compiler="$WRAP" --build-mode=Default "$project.lpi" > "$log" 2>&1; then
    tail -35 "$log"; echo "Falha ao compilar $name"; exit 1
  fi
  # no Windows o nome nao diferencia maiusculas (simucnc.lpi gera SimuCNC.exe)
  out="$project.exe"; [ -f "$out" ] || out="$(dirname "$project")/$name.exe"
  cp "$out" "$APP/$name.exe"
done
[ -f "$BIN/mcad_occt.dll" ] || { echo "DLL obrigatoria ausente: bin/mcad_occt.dll"; exit 1; }
cp "$BIN/mcad_occt.dll" "$APP/"
# OpenSSL que o Free Pascal 3.2.2 carrega no Win64 (IA do MultiProject)
for ssl in libssl-1_1-x64.dll libcrypto-1_1-x64.dll; do
  [ -f "installer/windows/third_party/openssl/$ssl" ] || { echo "DLL obrigatoria ausente: third_party/openssl/$ssl"; exit 1; }
  cp "installer/windows/third_party/openssl/$ssl" "$APP/"
done
[ -f "$BIN/componentes_pcb.json" ] || { echo "Biblioteca ausente: bin/componentes_pcb.json"; exit 1; }
cp "$BIN/componentes_pcb.json" "$APP/"
[ -d models/components/mec ] || { echo "Biblioteca ausente: models/components/mec"; exit 1; }
mkdir -p "$APP/models/components"
cp -r models/components/mec "$APP/models/components/"
[ -d models/multiproject ] || { echo "Modelos ausentes: models/multiproject"; exit 1; }
cp -r models/multiproject "$APP/models/"
[ -d multiarm/samples ] || { echo "Exemplos ausentes: multiarm/samples"; exit 1; }
mkdir -p "$APP/multiarm"
cp -r multiarm/samples "$APP/multiarm/"
# ultima versao do MNote2, baixada do git (32 bits: fica fora de dist/app)
python3 -I installer/windows/fetch_mnote2.py --dest "$DIST/mnote2"
if command -v x86_64-w64-mingw32-strip >/dev/null 2>&1; then
  for exe in "$APP"/*.exe; do x86_64-w64-mingw32-strip --strip-debug "$exe"; done
else
  echo "AVISO: x86_64-w64-mingw32-strip nao encontrado; pulando strip de PE win64 para evitar corrupcao." >&2
fi
# o Wine nao tem Times New Roman: test_sketch_text compara duas fontes diferentes
"$WINE" reg add 'HKLM\Software\Microsoft\Windows NT\CurrentVersion\FontSubstitutes' \
  /v "Times New Roman" /d "DejaVu Serif" /f > /dev/null
MULTICNC_TEST_FLAGS="-Px86_64 -Twin64" MULTICNC_TEST_RUNNER="$WINE" FPC="$FPC_BIN" \
  MULTICNC_CHATGPT_DIR="$CHATGPT" python3 -u tools/verify_suite.py console --stage "$APP"
python3 tools/stage_documentation.py --app-dir "$APP" --version "$VERSION"
CLEAN=--require-clean; [ "$ALLOW_DIRTY" = "--allow-dirty" ] && CLEAN=
FPC="$FPC_BIN" python3 tools/release_manifest.py --app-dir "$APP" --version "$VERSION" --os windows --arch amd64 \
  --version-include "$DIST/version.iss" $CLEAN
# Confere se a versao do CalculiX em multisuite.iss esta aprovada em calculix_catalog.json
python3 - "$ROOT/installer/windows/multisuite.iss" "$ROOT/installer/windows/calculix_catalog.json" <<'PY'
import json, pathlib, re, sys
iss = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r'#define\s+CalculixVersion\s+"([^"]+)"', iss)
if not m:
    raise SystemExit("CalculixVersion ausente em multisuite.iss.")
ver = m.group(1)
catalog = json.loads(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"))
entries = [
    e for e in catalog.get("entries", [])
    if e.get("version") == ver
    and e.get("platform") == "windows"
    and e.get("arch") == "x64"
    and e.get("status") == "approved"
    and re.fullmatch(r"[a-fA-F0-9]{64}", str(e.get("sha256", "")))
    and e.get("licenseFile")
]
if len(entries) != 1:
    raise SystemExit(f"CalculiX {ver} nao esta aprovado (SHA-256 e licenseFile) em calculix_catalog.json.")
PY
python3 installer/windows/prepare_images.py --version "$VERSION" --out "$DIST/installer-images"
NAME="setup_multcnc_$SEQ"
# caminho do Linux visto pelo Wine (unidade Z:), sem depender do winepath
ISS="Z:$(printf '%s' "$ROOT/installer/windows/multisuite.iss" | tr '/' '\\')"
"$WINE" "$ISCC" /Q "/dSetupSeq=$SEQ" "/dOutputExeName=$NAME" "$ISS"
mkdir -p setup
cp "$DIST/$NAME.exe" "$BIN/"
cp "$DIST/$NAME.exe" setup/
VERSIONED="setup_multcnc_$VERSION.exe"
for destination in "$DIST" "$BIN" setup; do cp "$DIST/$NAME.exe" "$destination/$VERSIONED"; done
for t in "${TARGETS[@]}"; do cp "$APP/${t##*|}.exe" "$BIN/"; done
HASH=$(sha256sum "$DIST/$NAME.exe" | cut -d' ' -f1)
if [ "$VERSIONED" != "$NAME.exe" ]; then
  printf '%s  %s\n%s  %s\n' "$HASH" "$NAME.exe" "$HASH" "$VERSIONED" > "$DIST/SHA256SUMS"
else
  printf '%s  %s\n' "$HASH" "$NAME.exe" > "$DIST/SHA256SUMS"
fi
{ [ -f setup/SHA256SUMS ] && grep -vF -e "  $NAME.exe" -e "  $VERSIONED" setup/SHA256SUMS | grep '\S' || true; echo "$HASH  $NAME.exe"; [ "$VERSIONED" != "$NAME.exe" ] && echo "$HASH  $VERSIONED" || true; } > setup/SHA256SUMS.new
mv setup/SHA256SUMS.new setup/SHA256SUMS
cp "$APP/build-manifest.json" "setup/build-manifest-$SEQ.json"
cp "$APP/qa-tests.json" "setup/qa-tests-$SEQ.json"
echo "Setup gerado: bin/$NAME.exe"
