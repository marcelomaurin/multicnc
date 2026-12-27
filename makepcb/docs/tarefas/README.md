# Tarefas do MakePCB

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MakePCB. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

Editor completo: esquema, placa, componentes, trilhas à mão e automáticas, verificação, 3D, Gerber, exemplos conferidos. Desfazer pronto.

| Falta | |
| --- | --- |
| Outros idiomas | O seletor aparece, mas **não há tabela**: mudar o idioma quase não muda nada |
| Ligação entre esquema e placa nos dois sentidos | Só do esquema para a placa |
| Símbolo próprio | Só componente próprio |

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [MK1](MK1_IDIOMAS_E_RODAPE.md) | Os 11 idiomas e o rodapé inteiro |  |
| [MK2](MK2_ESQUEMA_E_PLACA.md) | Esquema e placa sempre de acordo | MK1 |
| [MK3](MK3_SIMBOLOS.md) | Editor de símbolo | MK2 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- `makepcb_model` é usado pelo MultiPhysics e pelo LaserPCB: rode os testes dos três.
- A exportação dos pinos para o MNote2 está na FW1 (`mnote2/docs/tarefas/`).

## Testar

`python3 tools/verify_suite.py console makepcb` e `test_makepcb_ui`.
