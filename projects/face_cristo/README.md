# Projeto Prático: Face de Cristo em Madeira (RouterArt -> MakeRouter -> MultiCNC)

Projeto completo de usinagem CNC Router criado na prática usando **RouterArt**, **MakeRouter** e validação do **MultiCNC** (sem acionar máquina física nem porta serial).

## Especificação da Peça

- **Material:** Madeira (Imbuia) — `220 mm x 280 mm x 22 mm`
- **Zero virtual:** `XY = BL` (canto inferior esquerdo), `Z = TOP` (topo do material), `SafeZ = 5 mm`
- **Ferramentas:**
  1. `T1` — Fresa reta 6 mm (desbaste do relevo e recorte externo com 4 pontes)
  2. `T2` — Fresa esférica 3 mm (acabamento 3D do relevo)
  3. `T3` — Fresa V-Bit 60° (gravação do aro oval decorativo)

## Arquivos Gerados

- `face_cristo.bmp` / `face_cristo.png` — Mapa de alturas em tons de cinza (`864 x 1152` px)
- `face_cristo.rart` — Projeto completo no **RouterArt** (relevo 3D + vetores + operações)
- `face_cristo.mrouter` — Projeto 2,5D no **MakeRouter** (importado do `.rart`)
- **G-codes RouterArt (`.nc`):**
  - `face_cristo_ra_1_Fresa_reta_6_mm.nc` — Desbaste do relevo (`660` linhas, `~9m41s`)
  - `face_cristo_ra_2_Fresa_esferica_3_mm.nc` — Acabamento 3D (`119.960` linhas, `2.343.967` bytes, `~1h05m18s`)
  - `face_cristo_ra_3_Fresa_V-Bit_60_graus.nc` — Gravação V-Bit do aro (`386` linhas, `~50s`)
  - `face_cristo_ra_4_Fresa_reta_6_mm.nc` — Recorte oval externo com 4 pontes (`4.442` linhas, `~3m46s`)
- **G-codes MakeRouter (`.gcode`):**
  - `face_cristo_mr_1_Fresa_V-Bit_60_graus.gcode` — Gravação V-Bit do aro (`386` linhas, `~50s`)
  - `face_cristo_mr_2_Fresa_reta_6_mm.gcode` — Recorte oval externo com 4 pontes (`4.442` linhas, `~3m46s`)
- **Simulações de remoção de material (`TMRStock`):**
  - `simulacao_routerart.png` / `.bmp` — `195.061 mm³` removidos, `0` células abaixo da base
  - `simulacao_makerouter.png` / `.bmp` — `92.975 mm³` removidos (apenas vetores 2,5D)

## Validação MultiCNC (offline)

Todos os 6 programas passaram sem erros ou avisos em:
- `SuiteParseHeader` (`MS-CONTRACT: 1`, `MS-MACHINE: router`, `MS-DATUM`, `MS-BOUNDS`)
- `SuiteCheckGCode` (nenhum comando proibido, linhas <= 127 chars)
- `MULTICNC_MAX_PROGRAM_BYTES`
- `TGCodeAnalyzer.AnalyzeFile` no envelope `300 x 300 x 100 mm`

## Operações faltantes identificadas no fluxo (para tarefas futuras)

1. **Importação de `.rart` no MakeRouter (`ImportRouterArt` em `makerouter_main.pas`):** importa apenas as formas vetoriais (`RA.Cam.Shapes`); não traz material, datum, ferramentas, operações nem relevo 3D.
2. **Relevo 3D no MakeRouter (`BuildReliefPage`):** ainda não implementado no MakeRouter (Fase 6 em `makerouter/docs/TAREFA.md`); hoje apenas o RouterArt gera relevo 3D.
3. **V-Carve de texto no MakeRouter:** texto nativo usa fonte de traço simples; ainda não usa contorno de fonte como o RouterArt (`laserart_fontoutline.pas`).
4. **Extensão de saída diferente:** RouterArt salva `.nc` (`routeart_project.pas`) e MakeRouter salva `.gcode` (`makerouter_gcode.pas`).
5. **MultiCNC (`docs/CONTRATO_GCODE.md`):** falta mostrar visualmente o ponto de zero no desenho do material, usar `MS-BOUNDS` no Frame/conferência de curso e avisar troca de ferramenta (`MS-TOOL` / `MS-STAGE`) entre arquivos.
6. **Exportação CLI/headless:** `routeart.exe` e `makerouter.exe` não têm modo `--export` para gerar G-code em lote sem abrir a janela.
