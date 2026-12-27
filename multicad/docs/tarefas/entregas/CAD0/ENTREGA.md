# Entrega CAD0 — Testes passando no Linux

**Data:** 27/12/2026  
**Branch:** `fila`

## O que mudou
Adicionado `{$IFDEF UNIX}cwstring,{$ENDIF}` no início da cláusula `uses` (mantendo `cthreads` em primeiro quando presente) nos 16 testes de console de `multicad/tests/` que gravam/leem `.mcad` ou usam `multicad_document`:
- `test_avatar.lpr`, `test_blend_sequence.lpr`, `test_cad_import.lpr`, `test_draft.lpr`, `test_drawing.lpr`, `test_log.lpr`, `test_model_script.lpr`, `test_multicad.lpr`, `test_rib.lpr`, `test_rig_motion.lpr`, `test_scale.lpr`, `test_sketch_pattern.lpr`, `test_sketch_text.lpr`, `test_sketch_tools.lpr`, `test_sketch_trim.lpr`, `test_smart_dimension.lpr`.

## Comando e resultados (Windows)
```powershell
$env:FPC="C:/lazarus/fpc/3.2.2/bin/x86_64-win64/fpc.exe"
python -u tools/verify_suite.py console multicad
```

Resultado: `aprovados=16 falhas=0 compilados=16`
- `PASS multicad/test_avatar PASS: 61 avatar, skin, motion, persistence and relative-height checks.`
- `PASS multicad/test_blend_sequence PASS: 53 checks; crossing cuts, twelve fillets, analytic volume, edge order, radius, persistence and invalid input`
- `PASS multicad/test_cad_import test_cad_import: 81 conferencias ok`
- `PASS multicad/test_draft test_draft: 10 conferencias ok`
- `PASS multicad/test_drawing test_drawing: 10 conferencias ok`
- `PASS multicad/test_log PASS: AppData path, creation, append, operation/error/stack logging and unwritable path handling`
- `PASS multicad/test_model_script test_model_script: 24 passaram, 0 falharam`
- `PASS multicad/test_multicad MultiCAD: OK`
- `PASS multicad/test_rib test_rib: 13 conferencias ok`
- `PASS multicad/test_rig_motion PASS: 40 verificações de esqueleto, malha, Pascal, movimento, persistência e IA.`
- `PASS multicad/test_scale test_scale: 12 passed, 0 failed`
- `PASS multicad/test_sketch_pattern PASS: 55 sketch pattern checks`
- `PASS multicad/test_sketch_text PASS: 105 sketch text checks (fonts, sizes, accents, holes, profiles, extrusion and persistence)`
- `PASS multicad/test_sketch_tools test_sketch_tools: 89 conferencias OK`
- `PASS multicad/test_sketch_trim PASS: 155 trim geometry, constraints, associative endpoints, persistence and extrusion checks`
- `PASS multicad/test_smart_dimension PASS: X/Y/aligned inference, diagonal line midpoint, driving value, associative projected references, persistence, missing reference and Escape`

## O que não foi testado localmente
- Execução nativa no Linux (`LC_ALL` vazio e `LC_ALL=C.UTF-8`) e compilação dos `.lpi` com `--ws=nogui` (ambiente local Windows; validação Linux delegada ao fluxo **MultiCAD CI** / **Suite CI** no GitHub após o push).
- Sem OpenCascade no Linux, `test_draft` pode passar pulando a parte OCCT (conforme risco registrado na ficha).
