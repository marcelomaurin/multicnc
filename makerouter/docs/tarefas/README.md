# Tarefas do MakeRouter

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MakeRouter. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

O [TAREFA.md](../TAREFA.md) fica como histórico. As fases 0, 1, 3, 4 e 5 estão prontas, embora as caixas continuem desmarcadas.

| Parte | Situação |
| --- | --- |
| Material, 9 pontos de zero, ferramentas | Pronto |
| Formas, DXF, SVG, importação do RouterArt | Pronto |
| Perfil com pontes, bolsão, furo, gravação, V-Carve | Pronto |
| Simulação e G-code com cabeçalho da suíte, `--export` sem janela | Pronto |
| Somar, subtrair e afastar contornos | Existe no núcleo (`makerouter_clip`), **sem botão** |
| Desfazer, alinhar, texto com fonte de verdade | Falta |
| Relevo 3D | A etapa 3 só tem um texto. O **RouterArt já faz**: usar, não refazer |

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [MR1](MR1_DESFAZER_E_ACABAMENTO.md) | Ctrl+Z e a tela acabada |  |
| [MR2](MR2_FERRAMENTAS_DE_DESENHO.md) | Soldar, subtrair, afastar, alinhar e repetir; serve também ao LaserArt | MR1 |
| [MR3](MR3_TEXTO_COM_FONTE.md) | Texto com a fonte do computador, para V-Carve | MR2 |
| [MR4](MR4_RELEVO.md) | Etapa Relevo, com o motor do RouterArt | MR1 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- O MakeRouter prepara e o MultiCNC usina: nada de porta serial aqui.
- G-code só pelo emissor comum, conforme `docs/CONTRATO_GCODE.md`. Com erro, nenhum arquivo é gravado.

## Testar

`python3 tools/verify_suite.py console makerouter` (142 verificações em 27/12/2026) e `test_makerouter_ui` com `xvfb-run -a`.
