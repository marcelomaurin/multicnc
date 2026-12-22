# RouterArt — Guia para IA

## Finalidade
Editor CAM 2D/2.5D/3D para **CNC Router em madeira** (desgaste/fresagem), preparando peças e gerando G-code para o **MultiCNC** (modo router). Reutiliza o editor do `LaserArt` (`laserart/src/`) e o motor CAM/G-code/simulação do `MakeRouter` (`makerouter/src/`), sem copiar essas unidades.

## Arquitetura Oficial (ver `AGENTS.md`, tarefas R1 a R7)
- `src/core/routeart_project.pas`: `TRAProject` unindo `Drawing: TLADocument` (`laserart_model`) e `Cam: TMRProject` (`makerouter_project`), lista de operações (`Layer` 0..29 -> `ToolpathId`), `SyncShapes` (`ShapeWorldPaths` -> `TMRShape` `skPolyline`), persistência `.rart` e importação de `.lart`.
- `src/core/routeart_relief.pas`: `TRAHeightMap` (imagem -> mapa de alturas e componentes de relevo).
- `src/core/routeart_reliefcam.pas`: percursos 3D de relevo (`tpRelief`: desbaste com fresa reta e acabamento com fresa esférica/V).
- `src/app/routeart_main.pas` + `routeart_i18n.txt`: tela principal em 6 etapas (`1 Material`, `2 Desenho`, `3 Relevo`, `4 Percursos`, `5 Simular`, `6 Saída`) usando `TSuiteHeader`, `TSuiteButton`, `TSuiteSectionTitle`, `SuiteTr` e `TMRStock`.

## Regras Obrigatórias
- **Nunca** abrir porta serial ou comandar máquina física (quem usina é o MultiCNC).
- **Z = 0 no topo do material** e cortes com Z negativo por padrão (`TMRMaterial.DatumZ` controla a opção na mesa).
- **G-code** gerado por `MRBuildPrograms(..., 'RouterArt')`: linha 1 `; RouterArt -> MultiCNC (CNC Router)`, seguido das linhas `; MS-...` de `docs/CONTRATO_GCODE.md`, validado por `SuiteCheckGCode`, respeitando `MULTICNC_MAX_PROGRAM_BYTES` e salvo em `.nc`.
- Textos de tela em português via `SuiteTr`, seguindo o padrão visual do `MultiSuite`.
