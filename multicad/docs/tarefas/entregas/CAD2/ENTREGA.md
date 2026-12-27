# Entrega — MultiCAD CAD0, CAD1 e CAD2 (Segunda revisão)

## O que mudou

1. **Corte (item 9, `multicad/src/features/multicad_hlr.pas`)**:
   - `CadComputeSectionCut` agora recorta as malhas pelo plano de corte (`Dot(P - P0, CutN) <= 0`), fecha a face cortada triangulando os contornos e furos com `CadTriangulate` em um único `FaceId` de tampa, e passa o resultado por `CadComputeHlrWithBasis` (mesmo cálculo de arestas vivas, silhuetas e remoção de linhas escondidas das vistas ortogonais), preservando a área e a hachura a 45°.
   - Adicionadas em `multicad/tests/test_hlr.lpr` as verificações de corte sem diagonais internas (`visiveis=83`, sem segmentos diagonais) e de inversão das setas em peça assimétrica (`virar setas em peca assimetrica muda a vista`).
2. **Tradução (item 6, `multicad/src/core/multicad_i18n.pas`, `multicad/src/features/multicad_drawing.pas`)**:
   - Adicionadas na tabela `CAD_EXTRA_DICT` de `multicad_i18n.pas` todas as 31 strings da folha de desenho nos 11 idiomas (`pt-BR`, `en-US`, `es-ES`, `it-IT`, `fr-FR`, `de-DE`, `ru-RU`, `zh-CN`, `hi-IN`, `ja-JP`, `ar-SA`), incluindo `"Inverter setas do corte"`, `"Mostrar linhas ocultas"` e `"A linha não passa pela peça."`, com `CadHasTranslation` para validação automática.
   - Substituído `UpperCase` por `UTF8Encode(WideUpperCase(UTF8Decode(...)))` em `multicad_drawing.pas` para exibir `"ISOMÉTRICA"` com `É` maiúsculo na folha.
3. **Prévia do corte (item 10, `multicad/src/ui/multicad_sheetview.pas`)**:
   - `MouseMove` e `Paint` em `TCadSheetCanvas` agora acompanham o mouse durante `stmSectionPlace` (e `stmDetailPlace`), desenhando a prévia da posição antes do clique que insere a vista na folha.
4. **Teste da tela (item 12, `multicad/tests/test_multicad_ui.lpr`, `multicad/src/app/multicad_main.pas`)**:
   - Testados diretamente na janela `TMainForm`: arraste da vista com 5 movimentos desfeito por um único `DoUndo` (`Ctrl+Z`), rejeição de linha de corte fora da peça (`SectionCount = 0`), criação/seleção/arraste do corte na folha, prévia em `stmSectionPlace` e cobertura dos 11 idiomas para os 29 textos do modo desenho.

## Comandos executados

```powershell
C:\lazarus\lazbuild.exe multicad\src\app\multicad.lpi
C:\lazarus\lazbuild.exe multicad\tests\test_hlr.lpi; .\multicad\tests\test_hlr.exe
C:\lazarus\lazbuild.exe multicad\tests\test_drawing.lpi; .\multicad\tests\test_drawing.exe
C:\lazarus\lazbuild.exe multicad\tests\test_sheet.lpi; .\multicad\tests\test_sheet.exe
C:\lazarus\lazbuild.exe multicad\tests\test_multicad_ui.lpi; .\multicad\tests\test_multicad_ui.exe
```

## O que não foi testado nesta etapa

- Execução no Linux (aguardando CI da fila).
- Verificação visual em DPI 150% no Windows e abertura do DXF em programa externo.
- CAD3 (em desenvolvimento local, não incluída neste envio conforme orientação).
