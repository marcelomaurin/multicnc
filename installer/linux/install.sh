#!/usr/bin/env bash
# ==============================================================================
# MultiSuite Installer - Linux
# Suporta instalacao completa ou selecao individual de ferramentas.
# ==============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

VERSION="0.34"
BUILD="034"
for ini_candidate in "${SCRIPT_DIR}/VERSION.ini" "${SCRIPT_DIR}/../VERSION.ini"; do
    if [ -f "$ini_candidate" ]; then
        v_ini="$(sed -n 's/^[[:space:]]*AppVersion[[:space:]]*=[[:space:]]*\([^[:space:]\r]*\).*/\1/p' "$ini_candidate" | head -n 1)"
        s_ini="$(sed -n 's/^[[:space:]]*SetupSeq[[:space:]]*=[[:space:]]*\([^[:space:]\r]*\).*/\1/p' "$ini_candidate" | head -n 1)"
        [ -n "$v_ini" ] && VERSION="$v_ini"
        [ -n "$s_ini" ] && BUILD="$s_ini"
        break
    fi
done
if [ -f "${SCRIPT_DIR}/build-manifest.json" ] && command -v python3 >/dev/null 2>&1; then
    v_manifest="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1],encoding="utf-8")); print(d.get("version",""))' "${SCRIPT_DIR}/build-manifest.json" 2>/dev/null || true)"
    [ -n "$v_manifest" ] && VERSION="$v_manifest"
fi

# Define diretorios de instalacao
if [ "$(id -u)" -eq 0 ]; then
    INSTALL_DIR="/opt/multisuite"
    BIN_DIR="/usr/local/bin"
    DESKTOP_DIR="/usr/share/applications"
    MIME_DIR="/usr/share/mime/packages"
else
    INSTALL_DIR="${HOME}/.local/share/multisuite"
    BIN_DIR="${HOME}/.local/bin"
    DESKTOP_DIR="${HOME}/.local/share/applications"
    MIME_DIR="${HOME}/.local/share/mime/packages"
fi

mkdir -p "${INSTALL_DIR}" "${BIN_DIR}" "${DESKTOP_DIR}" "${MIME_DIR}"

declare -A TOOL_NAMES=(
    ["multisuite"]="MultiSuite - Central de Engenharia Integrada"
    ["multisuite_tray"]="MultiSuite Bandeja - Painel de atalhos ao lado do relogio"
    ["multicnc"]="MultiCNC - Controle de Maquinas CNC (GRBL/Marlin)"
    ["SimuCNC"]="SimuCNC - Simulador de CNC, laser e impressora 3D"
    ["multiproject"]="MultiProject - Gestao de Projetos Mecanicos e Eletronicos"
    ["multiarm"]="MultiArm - Automacao com Bracos Roboticos"
    ["multiarmc"]="MultiArm CLI - Executor de linha de comando do MultiArm"
    ["multicad"]="MultiCAD - Modelagem e Desenho CAD 2D/3D"
    ["multiscan3d"]="MultiScan3D - Digitalizacao 3D com Kinect"
    ["multiassembly"]="MultiAssembly - Montagem Eletromecanica"
    ["multiphysics"]="MultiPhysics - Simulacao Fisica, Termica e Dinamica"
    ["multicam"]="MultiCAM - CAM e Simulacao CNC Router"
    ["multislicer"]="MultiSlicer - Fatiador para Impressao 3D"
    ["makepcb"]="MakePCB - Projeto de placas e arquivos de fabricacao"
    ["makerouter"]="MakeRouter - Projeto e usinagem de madeira na CNC Router"
    ["routeart"]="RouterArt - Pecas em madeira e relevo 3D para CNC Router"
    ["routerpcb"]="RouterPCB - Fresagem de PCB na CNC Router"
    ["laserpcb"]="LaserPCB - Preparacao e Gravacao de PCB a Laser"
    ["laserart"]="LaserArt - Vetorizacao e Gravacao de Imagens a Laser"
    ["multisuite_test_center"]="Central de Testes do MultiSuite"
)

ALL_TOOLS=(
    "multisuite"
    "multisuite_tray"
    "multicnc"
    "SimuCNC"
    "multiproject"
    "multiarm"
    "multiarmc"
    "multicad"
    "multiscan3d"
    "multiassembly"
    "multiphysics"
    "multicam"
    "multislicer"
    "makepcb"
    "makerouter"
    "routeart"
    "routerpcb"
    "laserpcb"
    "laserart"
    "multisuite_test_center"
)

show_header() {
    echo "======================================================"
    echo "  MultiSuite Installer v${VERSION} (Build ${BUILD}) - Linux"
    echo "======================================================"
    echo "Destino da instalacao: ${INSTALL_DIR}"
    echo "Links de executavel:    ${BIN_DIR}"
    echo "------------------------------------------------------"
}

SELECTED_TOOLS=()

# Tratamento de argumentos por linha de comando
if [ "${1:-}" == "--all" ] || [ "${1:-}" == "-a" ]; then
    SELECTED_TOOLS=("${ALL_TOOLS[@]}")
elif [[ "${1:-}" == --tools=* ]]; then
    IFS=',' read -r -a SELECTED_TOOLS <<< "${1#*=}"
else
    show_header
    echo "Selecione o modo de instalacao:"
    echo "  1) Instalar tudo (todas as ${#ALL_TOOLS[@]} ferramentas)"
    echo "  2) Escolher as ferramentas que deseja instalar"
    echo "  3) Cancelar"
    echo ""
    read -rp "Opcao [1-3] (Padrao: 1): " OPTION
    OPTION=${OPTION:-1}

    if [ "$OPTION" -eq 1 ]; then
        SELECTED_TOOLS=("${ALL_TOOLS[@]}")
    elif [ "$OPTION" -eq 2 ]; then
        echo ""
        echo "Ferramentas disponiveis:"
        idx=1
        for tool in "${ALL_TOOLS[@]}"; do
            echo "  $idx) ${TOOL_NAMES[$tool]}"
            ((idx++))
        done
        echo ""
        read -rp "Digite os numeros das ferramentas separados por espaco (ex: 1 2 7) ou 'todas': " SELECTION
        if [ "$SELECTION" == "todas" ] || [ "$SELECTION" == "all" ]; then
            SELECTED_TOOLS=("${ALL_TOOLS[@]}")
        else
            for num in $SELECTION; do
                if [[ "$num" =~ ^[0-9]+$ ]] && [ "$num" -ge 1 ] && [ "$num" -le "${#ALL_TOOLS[@]}" ]; then
                    SELECTED_TOOLS+=("${ALL_TOOLS[$((num-1))]}")
                fi
            done
        fi
    else
        echo "Instalacao cancelada."
        exit 0
    fi
fi

if [ "${#SELECTED_TOOLS[@]}" -eq 0 ]; then
    echo "Nenhuma ferramenta selecionada. Cancelando."
    exit 1
fi

echo ""
echo "Instalando as seguintes ferramentas:"
for tool in "${SELECTED_TOOLS[@]}"; do
    echo " - ${TOOL_NAMES[$tool]:-$tool}"
done
echo ""

# Copia documentacao, bibliotecas (preservando symlinks), modelos e exemplos se existirem
for data_dir in documentation docs models samples examples; do
    if [ -d "${SCRIPT_DIR}/${data_dir}" ]; then
        cp -a "${SCRIPT_DIR}/${data_dir}" "${INSTALL_DIR}/"
    fi
done
if [ -d "${SCRIPT_DIR}/lib" ]; then
    mkdir -p "${INSTALL_DIR}/lib"
    cp -a "${SCRIPT_DIR}/lib/." "${INSTALL_DIR}/lib/"
fi

# Biblioteca de componentes comum ao MakePCB e ao LaserPCB
for lib in "${SCRIPT_DIR}/componentes_pcb.json" "${SCRIPT_DIR}/bin/componentes_pcb.json"; do
    if [ -f "$lib" ]; then
        install -m 0644 "$lib" "${INSTALL_DIR}/componentes_pcb.json"
        break
    fi
done

# Instala cada ferramenta
for tool in "${SELECTED_TOOLS[@]}"; do
    src_bin=""
    if [ -f "${SCRIPT_DIR}/${tool}" ]; then
        src_bin="${SCRIPT_DIR}/${tool}"
    elif [ -f "${SCRIPT_DIR}/bin/${tool}" ]; then
        src_bin="${SCRIPT_DIR}/bin/${tool}"
    fi

    if [ -n "$src_bin" ]; then
        install -m 0755 "$src_bin" "${INSTALL_DIR}/${tool}"
        ln -sf "${INSTALL_DIR}/${tool}" "${BIN_DIR}/${tool}"

        if [ "$tool" != "multiarmc" ]; then
            cat > "${DESKTOP_DIR}/${tool}.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=${TOOL_NAMES[$tool]:-$tool}
Comment=Ferramenta do ecossistema MultiSuite
Exec=${BIN_DIR}/${tool} %f
Terminal=false
Categories=Engineering;Development;Electronics;
EOF
        fi
        echo "  [OK] ${tool} instalado"
    else
        echo "  [AVISO] Binario '${tool}' nao encontrado no pacote"
    fi
done

# Associacao MIME
cat > "${MIME_DIR}/multisuite.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-multisuite-project">
    <comment>Projeto MultiSuite</comment>
    <glob pattern="*.msuite"/>
  </mime-type>
</mime-info>
EOF

command -v update-mime-database >/dev/null 2>&1 && update-mime-database "${MIME_DIR}/.." || true
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "${DESKTOP_DIR}" || true

echo ""
echo "======================================================"
echo "Instalacao concluida com sucesso!"
echo "As ferramentas selecionadas estao disponiveis em:"
echo "  ${BIN_DIR}"
echo "======================================================"
