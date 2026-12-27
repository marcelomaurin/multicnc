# MNote2: braço do firmware na suíte

Pedido do usuário em 27/12/2026: "integrar o MNote2 como braço da programação do firmware". O MultiProject decide o que precisa, o MakePCB faz a placa, **o MNote2 escreve, compila e grava o programa**, e o MultiPhysics roda antes de ir para a placa de verdade.

Fichas para a outra IA. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Só comece quando o `AGENTS.md` disser que o projeto atual é o MNote2.

## O ciclo

```
MultiProject (ficha) -> MNote2 lê a placa do MakePCB -> escreve -> compila
     -> MultiPhysics simula -> MNote2 entrega ao MultiProject -> a pessoa grava na placa -> análise da serial
```

**Funciona do mesmo jeito que os outros programas da suíte:** conversa, documentação, aprovação, ficha, agente e resultado.

## O que existe, conferido no código em 27/12/2026

| Parte | Situação |
| --- | --- |
| Compilar AVR, ESP32, ARM e PIC | Existe: `src/services/mnote_firmware_build.pas`. ARM e PIC só com o comando conferido |
| Ir à linha do erro, cancelar, escolher compilador | Existe |
| Gravar `firmware.msfw.json` | **Falta**: é a tarefa M3 do `AGENTS.md`, logo depois da FW0 |
| MultiPhysics abrir o `firmware.msfw.json` | Existe, só para ATmega328P |
| Receber a placa do MakePCB | Falta. O menu **Exportar > MNote2** do MakePCB está desligado, à espera disto |
| IA no editor | Existe (`src/ai/`), sem ligação com a placa |
| Agente que recebe tarefa do MultiProject | Falta |

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [FW0](FW0_SUBPASTA.md) | O MNote2 da suíte na subpasta `mnote2/`, recebendo as novidades do original | |
| M3 (`AGENTS.md`) | `firmware.msfw.json` depois de compilar | FW0 |
| [FW1](FW1_PINOS_DA_PLACA.md) | A placa vira projeto de firmware, com os pinos certos | M3 |
| [FW2](FW2_SIMULAR.md) | Rodar na placa simulada com um clique | FW1 |
| [FW3](FW3_ESCREVER_COM_IA.md) | A IA escreve e corrige, com os pinos conferidos | FW1 |
| [FW4](FW4_GRAVAR.md) | Gravar na placa com segurança | M3 |
| [PF7](../../../multiphysics/docs/tarefas/PF7_COMUNICACAO_EMULADA.md) | O MultiPhysics emula a comunicação a partir do firmware | FW2 |
| [FW6](FW6_ANALISE_SERIAL.md) | Analisar a conversa serial da placa | PF7. Em duas partes: primeiro a emulação e a conferência; depois a placa real, com a FW4 e as [SC1 a SC3](../../../ssc/docs/tarefas/README.md) do SSC |
| [FW5](FW5_AGENTE.md) | O MNote2 executa a ficha do MultiProject | FW1 a FW4, FW6 e MA11 do MultiProject |

## Regras

- **Gravar e abrir porta serial só com clique da pessoa.** O agente prepara e pede; o clique libera uma gravação. Nenhum teste grava.
- Os testes não usam porta nem placa de verdade.
- O MNote2 original, no computador do usuário, não é alterado: trabalhe só no MNote2 da suíte. As novidades do original entram pela junção descrita na FW0.
- Senha, rede sem fio e chave de IA nunca vão para o código gerado nem para o GitHub. Ficam em `segredos.h`, ignorado pelo git, com um `segredos.exemplo.h`.
- Compilador ausente é dito com o nome. Não instale nada sem o usuário.
- Textos em português e na tradução do programa. Interface conforme o [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md).
- Mudança no MakePCB (FW1) e no MultiPhysics (FW2) é pequena e só o que a ficha diz.

![Tela proposta](telas/tela_1_firmware.png)

## Partes que ficam com o Claude, no MultiProject

O MultiProject ainda não tem o tipo de tarefa "firmware". O Claude cria o tipo, a ficha e o cartão de resultado antes da FW5.
