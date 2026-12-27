# Tarefas do MultiSuite

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MultiSuite. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

A **bandeja** é o que o usuário usa. O painel completo (`multisuite.exe`) abre, cria, salva projeto `.msuite` e lança os programas, mas tem botões cinza crus, textos sem acento e a lateral amontoada. Todos os testes estão no catálogo. O gerente de projeto de verdade agora é o **MultiProject**.

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [SU1](SU1_PAINEL.md) | O painel no padrão da suíte, sem duplicar o MultiProject |  |
| [SU2](SU2_CENTRAL_DE_TESTES.md) | Central de testes que explica a falha | SU1 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- `multisuite/src/core` é de todos: avise antes de mudar.

## Testar

`python3 tools/verify_suite.py console multisuite`.
