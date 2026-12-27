# Tarefas do MultiCAD

Fichas para outra IA executar (decisão do usuário em 27/12/2026: o Claude documenta, a outra IA programa). Substituem a fase 7, a 3E e as caixas abertas de [TAREFA.md](../TAREFA.md), que fica como histórico. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md).

## Leia antes

`AGENTS.md`, na raiz; este arquivo; [ARCHITECTURE.md](../ARCHITECTURE.md); [AI_GUIDE.md](../AI_GUIDE.md); as seções 2, 3, 6 a 9 e 12 do [guia de interface](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md); a ficha da vez.

## O que existe

Peças paramétricas completas: esboço, extrusão, revolução, varredura, loft, furo, rosca, engrenagem, filete, casca, nervura, padrões; dois núcleos (Pascal e OpenCascade); STEP, STL e DXF; desfazer. O **desenho 2D** (`src/features/multicad_drawing.pas`, `test_drawing` com 10 conferências) já monta folha A4 ou A3, quatro vistas no 1º diedro, três cotas gerais e carimbo, em DXF e SVG.

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [CAD0](CAD0_TESTES_NO_LINUX.md) | Testes passando no Linux | |
| [CAD1](CAD1_FOLHA_NA_TELA.md) | O desenho vira uma tela, e não só um arquivo | CAD0 |
| [CAD2](CAD2_OCULTAS_E_CORTES.md) | Linhas ocultas, de centro, corte e detalhe | CAD1 |
| [CAD3](CAD3_COTAS_E_TOLERANCIAS.md) | Cotas da peça, tolerâncias e acabamento | CAD1 |
| [CAD4](CAD4_PDF_E_CONFERENCIA.md) | PDF em escala e conferência final | CAD2, CAD3 |
| [CAD5](CAD5_VISTA_DA_PECA.md) | O que falta na vista 3D e no esboço | CAD0 |
| [CAD6](CAD6_AGENTE_DO_MULTIPROJECT.md) | O MultiCAD faz a peça pedida pelo MultiProject | CAD5 |

Uma por vez, nesta ordem. **Liberado em 27/12/2026**, ao mesmo tempo que o SimuCNC, que é de outra IA. CAD0, CAD1 e CAD2 foram revisadas em 27/12/2026. CAD1 e CAD2 estão **aceitas**. **Falta o teste que para no Linux**, descrito no começo de [REVISAO.md](entregas/CAD2/revisao_claude/REVISAO.md); **depois siga direto para a CAD3**, sem esperar a revisão.

O MultiPhysics compila com unidades de `core`, `sketch`, `features` e `kernel` daqui: não renomeie nem tire o que já é público sem perguntar.

## Regras

- Só `multicad/` e o que a ficha citar. Ramo `fila`.
- Peça `.mcad` antiga abre igual. Campo novo é opcional.
- Sem OpenCascade, tudo funciona com o núcleo Pascal ou avisa o que falta. Nunca um resultado errado calado.
- Não copiar ícone, marca nem arte do SolidWorks: ele é referência de uso.
- Número na tela com vírgula; em DXF, SVG e PDF, com ponto.
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`.
- Entrega em `multicad/docs/tarefas/entregas/<tarefa>/`, com comandos, linhas `PASS`, capturas e o que não foi testado.

## Testar

`python3 tools/verify_suite.py console multicad`, na raiz. Tela: `lazbuild --ws=gtk2 multicad/tests/test_multicad_ui.lpi` e `cd multicad/tests && xvfb-run -a -s "-screen 0 1600x1000x24" ./test_multicad_ui <pasta>`, com 26 verificações em 27/12/2026. Sem compilador, leia os fluxos **Suite CI** e **MultiCAD CI** no GitHub.
