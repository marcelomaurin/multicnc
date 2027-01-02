#!/usr/bin/env bash
# O PascalScript do Lazarus 3.0 e 4.4 nao chama funcoes no ARM de 64 bits ("This
# code is not supported on this CPU at the moment!"), e os scripts do MultiArm e do
# MultiCAD nao rodam. O original da RemObjects ja sabe: esta receita troca os fontes
# dele no Lazarus da maquina que compila o pacote arm64.
#
# Uso (como root, so em arm64): installer/linux/pascalscript_arm64.sh
set -euo pipefail
REV=20c4c18f8b73f9b27cd912751ee3e01070158101
[ "$(dpkg --print-architecture)" = arm64 ] || { echo "ERRO: so para arm64." >&2; exit 1; }
DEST=$(ls -d /usr/lib/lazarus/*/components/PascalScript/Source | head -1)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# Pelo git, e nao pelo tar do GitHub: o numero do commit ja e o resumo do conteudo, e
# o git recusa o que nao confere com ele.
git init -q "$TMP/ps"
git -C "$TMP/ps" fetch -q --depth 1 https://github.com/remobjects/pascalscript.git "$REV"
git -C "$TMP/ps" -c advice.detachedHead=false checkout -q FETCH_HEAD
[ "$(git -C "$TMP/ps" rev-parse HEAD)" = "$REV" ] || { echo "ERRO: o PascalScript baixado nao e o $REV." >&2; exit 1; }
cp "$TMP"/ps/Source/*.pas "$TMP"/ps/Source/*.inc "$TMP/ps/Source/arm64sysv.S" "$DEST/"
# No ARM ele prefere chamar pela RTTI (InvokeCall.inc), que so compila com um FPC mais
# novo que o 3.2.2. Sem essa opcao, usa o arm64.inc, em assembler.
sed -i 's/{\$DEFINE USEINVOKECALL}/{.$DEFINE USEINVOKECALL}/' "$DEST/PascalScriptFPC.inc"
if grep -q '{\$DEFINE USEINVOKECALL}' "$DEST/PascalScriptFPC.inc"; then
  echo "ERRO: USEINVOKECALL continua ligado." >&2; exit 1
fi
# O FPC 3.2.2 nao tem Inc e Dec de Variant.
sed -i -E 's/\bInc\((Variant\([^;]*\))\);/\1 := \1 + 1;/I; s/\bDec\((Variant\([^;]*\))\);/\1 := \1 - 1;/I' "$DEST/uPSRuntime.pas"
# Declaracao adiantada de uma funcao que so existe fora do ARM.
sed -i '0,/^function ResultAsRegister(b: TPSTypeRec): Boolean;/{//d}' "$DEST/uPSRuntime.pas"
# Funcoes que o PascalScript do Lazarus nao tem: um script feito no ARM tem que rodar
# igual no PC (test_multiarmc confere a lista).
sed -i -E "/AddFunction\('function (UIntToStr|UInt64ToStr|StrToUInt64|StrToUInt64Def)\(/d" "$DEST/uPSCompiler.pas"
gcc -c "$DEST/arm64sysv.S" -o "$DEST/arm64sysv-linux.o"
echo "PascalScript $REV em $DEST"
