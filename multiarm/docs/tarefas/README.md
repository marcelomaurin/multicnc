# Tarefas do MultiArm

Fichas para a outra IA. Só comece quando o `AGENTS.md` disser que o projeto atual é o MultiArm. A fila antiga ([tasks.md](../tasks.md)) fica como histórico e requisitos.

## Regras próprias

- **O braço é de verdade.** Nenhum teste abre porta. Todo movimento passa pela conferência da mesa (`multiarm_table.pas`), e isso não se contorna.
- Não mudar o firmware do Doctor (decisão do usuário, 24/12/2026).
- Nada fixo: áreas, alturas e objetos vêm do programa da pessoa ou dos cadastros (21/12/2026).
- Mudança que altera o que vai ao braço espera a revisão do Claude: aqui, "siga sem esperar" **não vale**.

## O que existe, conferido no código em 27/12/2026

| Item da fila antiga, marcado como não feito | Situação de verdade |
| --- | --- |
| L03 Driver do Doctor | Pronto (`multiarm_serialdriver`); falta o ensaio |
| L07 e A02 Linguagem Pascal e editor | Linguagem pronta (`multiarm_pascal`, `multiarm_language`); a edição é no MNote2 |
| V01 a V03 Câmera, calibração, detecção | Uma câmera ou Kinect, com áreas e objetos (`multiarm_vision`); várias ao mesmo tempo, não |
| L05 Colisão | Só a mesa |
| S01, S02 Simulador 3D | Não há: a vista é um desenho do braço |
| E02 a E08 Braços comerciais | Não há; falta escolher a marca |

`multiarm/docs/LINGUAGEM.md` ainda diz que a linguagem "não está no MultiArm": está.

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [RB1](RB1_BANCADA_3D.md) | Bancada em 3D, com peças e obstáculos | Nada: a C1, citada em listas antigas, foi aceita em 21/12/2026 |
| [RB2](RB2_COLISAO.md) | Braço que não bate em nada conhecido | RB1 |
| [RB3](RB3_ENSAIO_GUIADO.md) | Ensaio no braço real, passo a passo | RB2 |

A PF5 do MultiPhysics (torque) usa o mesmo perfil do braço. Várias câmeras, braços comerciais e parada durante o movimento esperam decisão do usuário.

## Testar

`python3 tools/verify_suite.py console multiarm`. `test_multiarm_pascal` roda sem `MULTISUITE_CONFIG_DIR`. No Linux, o aplicativo precisa da unidade `aiserial` da biblioteca CHATGPT.
