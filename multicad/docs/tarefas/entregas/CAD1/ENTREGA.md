# Entrega CAD1 — A folha de desenho na tela

**Data:** 27/12/2026  
**Branch:** `fila`

## O que mudou
- [multicad_sheet.pas](../../../src/core/multicad_sheet.pas): modelo `TCadSheet` / `TCadSheetView` / `TCadTitleBlock` (A4–A0, deitada/em pé, 1º/3º diedro, escalas ISO e customizadas, alinhamento de vistas ao arrastar, serialização JSON sem salvar geometria).
- [multicad_document.pas](../../../src/core/multicad_document.pas): persistência opcional de `"sheets"` no `.mcad` (`ToJSON` / `LoadFromJSON`), preservando compatibilidade com `.mcad` antigos e permitindo desfazer/refazer (`Ctrl+Z`).
- [multicad_drawing.pas](../../../src/features/multicad_drawing.pas): mantida a assinatura `CadMakeDrawing(Meshes, Info)` e adicionadas `CadInitDefaultSheet` e `CadMakeDrawing(Meshes, Sheet)` com `TCadViewBounds`, detecção de encaixe na folha e sugestão de escala/tamanho.
- [multicad_sheetview.pas](../../../src/ui/multicad_sheetview.pas): `TCadSheetCanvas` com pan (botão do meio), zoom no cursor (roda), `F` para enquadrar, seleção e arraste de vistas com linhas de alinhamento e colocação de novas vistas.
- [multicad_main.pas](../../../src/app/multicad_main.pas): botão **Desenho 2D...** desabilitado sem corpo (`"Crie um corpo antes de desenhar"`), modo de folha integrado (faixa de ferramentas própria, painel esquerdo `VISTAS`, painel direito de propriedades da vista, faixa de aviso de encaixe/escala/erro de reconstrução, exportação DXF/SVG direto da tela e **Voltar à peça** / `Esc`).
- [test_sheet.lpr](../../../tests/test_sheet.lpr): 19 verificações do modelo, alinhamento, `.mcad` round-trip, reconstrução automática (80 → 100 mm) e exportação SVG/DXF.

## Comandos e resultados (Windows)
- `C:\lazarus\lazbuild.exe multicad\src\app\multicad.lpi` → exit `0`
- `test_sheet.exe` → `test_sheet: 19 passaram, 0 falharam`
- `test_drawing.exe` → `test_drawing: 10 conferencias ok`

## O que não foi testado
- Capturas visuais interativas no Linux (`test_multicad_ui` / Xvfb) e DPI 150% (ambiente local Windows; validação Linux/CI via GitHub Actions após push).
