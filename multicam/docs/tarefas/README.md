# Tarefas do MultiCAM

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MultiCAM. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

| Parte | Situação |
| --- | --- |
| Ler STL/OBJ e achar contorno, bolsões e furos | Pronto (`multisuite_partfeatures`, `multicam_partplan`) |
| Percurso 2,5D e G-code | Pronto |
| Simulador à parte, com remoção de material, colisão e eletrônica | Pronto (`multicam_simulator`) |
| **Ver** a peça e o percurso na janela principal | **Não existe:** só uma lista e um registro em texto |
| Salvar o trabalho | Não existe |
| Cabeçalho que diga a máquina | Falta (BUG-004) |

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [CM1](CM1_VER_A_PECA.md) | Peça e percurso na tela, em etapas |  |
| [CM2](CM2_SALVAR_E_SAIDA.md) | Projeto salvo e G-code reconhecido pelo MultiCNC | CM1 |
| [CM3](CM3_SIMULAR_JUNTO.md) | Simulação e colisão dentro do fluxo | CM2 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- O MultiCAM não abre porta nem move máquina.
- Madeira, letreiros e móveis ficam no MakeRouter; aqui são peças do MultiCAD (decisão D1 do MakeRouter).

## Testar

`python3 tools/verify_suite.py console multicam`.
