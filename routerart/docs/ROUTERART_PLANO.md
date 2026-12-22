# RouterArt — Plano Técnico do Projeto

> **Nota:** A lista oficial de tarefas (`R1` a `R7`) está em `../../AGENTS.md`, que prevalece sobre este plano onde houver divergência.

## 1. Visão Geral

O **RouterArt** (`routerart/`) prepara a **arte** (vetores, camadas e relevo em `.rart`) e o **MakeRouter** (`makerouter/`) calcula as rotas/desbaste conforme a madeira e as fresas escolhidas, enviando o G-code final para o **MultiCNC** executar:

```text
RouterArt (desenho/arte .rart) ──▶ MakeRouter (madeira, fresas, desbaste, rotas) ──▶ MultiCNC (execução .nc)
```

A mesma arte `.rart` pode ser aberta no MakeRouter para madeiras e estratégias diferentes sem refazer o desenho. O RouterArt reutiliza por `OtherUnitFiles` (sem copiar arquivos):

- **Desenho, figuras, texto, imagem, caneta e editor (`TLAEditor`):** `laserart/src/core/laserart_model.pas`, `laserart_geom.pas`, `laserart_imaging.pas`, `laserart_svgimport.pas` e `laserart/src/ui/laserart_editor.pas`.
- **Importação DXF, material, ferramentas, CAM, simulação e G-code:** `makerouter/src/geom/makerouter_import.pas`, `makerouter/src/core/makerouter_types.pas`, `makerouter_project.pas` (`TMRProject`), `makerouter/src/cam/makerouter_cam.pas` (`MRGenerateAll`), `makerouter/src/sim/makerouter_sim.pas` (`TMRStock`) e `makerouter/src/export/makerouter_gcode.pas` (`MRBuildPrograms`).
- **Interface da suíte:** `TSuiteHeader`, `TSuiteButton`, `TSuiteSectionTitle`, cores `clSuite...`, ícones `sik...` e `SuiteTr` (`multisuite/src/core`) com `routeart_i18n.txt`.

## 2. Regras Fixas do Projeto

1. **Separação de responsabilidades:** o RouterArt **prepara** o trabalho e gera G-code; **não** abre porta serial nem movimenta a máquina física.
2. **Coordenadas e zero Z:** `Z = 0` no topo do material e cortes com `Z` negativo por padrão (`TMRMaterial.DatumZ` controla a opção na mesa).
3. **Projeto `.rart`:** JSON com `format: "routerart"`, `version: 1`, `drawing`, `cam` (sem gravar `shapes`, que são refeitos por `SyncShapes`) e `ops` (camada `0..29` -> `ToolpathId`). Importa `.lart` criando projeto só com o desenho. Gravação atômica via arquivo temporário.
4. **G-code no contrato da suíte:** gerado por `MRBuildPrograms(..., 'RouterArt')`, primeira linha `; RouterArt -> MultiCNC (CNC Router)` seguida das linhas `; MS-...` de `docs/CONTRATO_GCODE.md`, validado por `SuiteCheckGCode`, respeitando `MULTICNC_MAX_PROGRAM_BYTES` e salvo com extensão `.nc`.

## 3. Estrutura de Arquivos do RouterArt

```text
routeart/
├── README.md
├── docs/
│   ├── ROUTERART_PLANO.md
│   ├── AI_GUIDE.md
│   └── ATIVIDADES.md
├── src/
│   ├── core/
│   │   ├── routeart_project.pas      # TRAProject (.rart/.lart), SyncShapes, ligação camada -> percurso
│   │   ├── routeart_relief.pas       # TRAHeightMap (imagem e formas em relevo)
│   │   └── routeart_reliefcam.pas    # Percursos 3D de relevo (tpRelief: desbaste e acabamento)
│   └── app/
│       ├── routeart.lpr / .lpi
│       ├── routeart_main.pas         # 6 etapas: 1 Material, 2 Desenho, 3 Relevo, 4 Percursos, 5 Simular, 6 Saída
│       └── routeart_i18n.txt / .pas
└── tests/
    ├── test_routeart_core.lpr/.lpi
    ├── test_routeart_relief.lpr/.lpi
    └── test_routeart_ui.lpr/.lpi
```
