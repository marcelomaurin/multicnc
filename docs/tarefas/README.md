# Tarefas do MultiCNC e do SimuCNC

Fichas para a outra IA. CN1 a CN3 só começam quando o `AGENTS.md` disser que o projeto atual é o MultiCNC. O **SimuCNC** já está liberado, a pedido do usuário em 27/12/2026: a ordem dele, inclusive a da CN4, está na resposta à D6, no `AGENTS.md`. **Estes programas falam com máquinas de verdade.** Leia as regras antes de tudo.

## Regras próprias

- Nenhum teste abre porta serial real nem conecta em rede. Use os transportes falsos que já existem.
- Nada move, liga laser, aquece ou gira sem clique da pessoa, em nenhuma tarefa.
- Mudança que altera o que é enviado à máquina vem sozinha num envio, com o **antes e depois do G-code** na entrega. O Claude revisa antes de seguir: aqui, a ordem "siga sem esperar" **não vale**.
- O que não foi testado em máquina é escrito assim.

## O que existe

Router, laser e impressora 3D por serial e rede; joystick; equipamentos; impressora de resina pela rede; simulador à parte (`SimuCNC`). O registro de defeitos é [bugs.md](../bugs.md), bem escrito, mas a "Prioridade atual" ficou velha: os BUG-001, 003 e 015 já foram corrigidos (`ReplaceFeedWord`).

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [CN1](CN1_PASSADAS_DO_LASER.md) | Descida entre passadas que a placa aceita | |
| [CN2](CN2_REGISTRO_E_BUGS.md) | Registro de 24 horas e a lista de defeitos em dia | CN1 |
| [CN3](CN3_ZERO_FRAME_E_TROCA.md) | Zero desenhado, contorno pela caixa do arquivo e troca de ferramenta | CN2 |
| [CN4](CN4_SIMUCNC_RESINA.md) | Impressora de resina no SimuCNC | Itens 1 a 4 da D6 |

## Testar

`python3 tools/verify_suite.py console .` e `tests/test_app.lpi`.
