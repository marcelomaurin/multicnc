# Tarefas do MultiSlicer

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MultiSlicer. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

Etapas 0 a 9 de [PLANO_TAREFAS.md](../PLANO_TAREFAS.md) prontas: impressoras, materiais, mesa 3D, posição, qualidade, suportes, prévia, saída, resina. Duas extensões de 17/10 ficaram pela metade:

| Parte | Situação |
| --- | --- |
| Dividir peça grande | Uma versão que corta em dois, **sem teste**; o plano diz, por engano, que não existe |
| Elevação da mesa (`PrintStartZ`) | Programada, **sem teste** |
| Suporte em árvore | Ideia |

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [SL1](SL1_ELEVACAO_DA_MESA.md) | Provar a elevação da mesa e consertar o teste do catálogo |  |
| [SL2](SL2_CORTE_SEGURO.md) | O corte que sempre fecha a peça, ou diz por que não | SL1 |
| [SL3](SL3_DIVIDIR_PECA.md) | Dividir a peça para caber na mesa, com encaixe | SL2 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- O MultiSlicer prepara e o MultiCNC imprime: nada de porta aqui.

## Testar

`python3 tools/verify_suite.py console multislicer`: 9 de 10 em 27/12/2026; a falha está explicada na SL1.
