# Entrega CAD2 — Linhas ocultas, centro, corte e detalhe

**Data:** 27/12/2026  
**Branch:** `fila`

## O que mudou
- [multicad_hlr.pas](../../../src/features/multicad_hlr.pas): remoção de linhas ocultas com grade espacial 2D (`64×64`), tolerância `0,001 mm`, filtragem de trechos ocultos sobrepostos por trechos visíveis, linhas de centro automáticas (`+3 mm`), corte por plano (`CadComputeSectionCut`) com área e hachura a 45° (`HACHURA`).
- [multicad_sheet.pas](../../../src/core/multicad_sheet.pas): `TCadSheetSection` e `TCadSheetDetail` com persistência JSON no `.mcad`; `ShowHidden` ligado nas vistas ortogonais e desligado na isométrica por padrão.
- [multicad_drawing.pas](../../../src/features/multicad_drawing.pas): `CadMakeDrawing(Meshes, Sheet)` usando HLR, renderizando `OCULTA`, `CENTRO`, `CORTE`, `HACHURA`, `VISIVEL` e vistas de corte/detalhe, com aviso `HasOpenMesh` para peças abertas e suporte às camadas no `SaveSVG`/`SaveDXF`.
- [multicad_sheetview.pas](../../../src/ui/multicad_sheetview.pas) e [multicad_main.pas](../../../src/app/multicad_main.pas): ferramentas interativas **Corte** e **Detalhe** na faixa de desenho, prévia ao vivo e desenho diferenciado das camadas.
- [test_hlr.lpr](../../../tests/test_hlr.lpr): 9 verificações cobrindo cubo de frente (4 visíveis, 0 ocultas), bloco `60×30×20` com furo Ø10 (centro e ocultas), corte horizontal (`1000,1 mm²`), camadas DXF, cilindro sem linhas de faceta e `50.000` triângulos em `438 ms`.

## Comandos e resultados (Windows)
- `C:\lazarus\lazbuild.exe multicad\src\app\multicad.lpi` → exit `0`
- `test_hlr.exe` → `test_hlr: 9 passaram, 0 falharam`
- `test_sheet.exe` → `test_sheet: 19 passaram, 0 falharam`
- `test_drawing.exe` → `test_drawing: 10 conferencias ok`

## O que não foi testado
- Capturas visuais interativas de **Corte** e **Detalhe** no Linux (`test_multicad_ui` / Xvfb).
