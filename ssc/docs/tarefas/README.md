# SSC: a serial da suíte, numa subpasta

Decisão do usuário em 27/12/2026: o SSC (Software Serial Communication), que é dele, entra no multicnc **numa subpasta, a `ssc/`**, do mesmo jeito que o MNote2. Sem repositório novo e sem submódulo.

**Papel na suíte:** é o único programa que abre a porta serial para conversar com placas de firmware. O MNote2 cria e grava, o MultiPhysics emula, e o SSC escuta a placa de verdade. O resultado dele vale como prova de que o firmware funcionou ([FW6](../../../mnote2/docs/tarefas/FW6_ANALISE_SERIAL.md)).

## O original, conferido em 27/12/2026

`https://github.com/marcelomaurin/SSC`, público, commit `1a1107f8a274b849ecad72fa23c16b741a775d42`, versão 3.0.0.

| Parte | O que é |
| --- | --- |
| `src/ssc.lpi`, `main.pas` (913 linhas), `setssc.pas` | O analisador serial: portas, velocidade, texto e hexadecimal, hora, contadores, registro em arquivo |
| Biblioteca | Já usa a CHATGPT: `aiserial`, `ailistserialdevices`, `funcoes` |
| `Felinesrv/`, `escuta/` | Firmware de ponte pela rede e um de escuta |
| `bin/`, `instalador/`, `win_bin/` | 160 MB de executáveis antigos: **não vêm** |

Não encontrei nenhum teste, e o programa não lê parâmetros da linha de comando.

## Ordem

Feita junto com o projeto do **MNote2**, no `AGENTS.md`. Substitui a S1.

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [SC1](SC1_SUBPASTA.md) | O SSC em `ssc/`, compilando aqui | |
| [SC2](SC2_NUCLEO_E_CAPTURA.md) | Captura que não perde byte, com teste e sem porta real | SC1 |
| [SC3](SC3_NA_SUITE.md) | Aberto pela suíte, com a tela da análise | SC2 e a primeira parte da FW6 (emulação e conferência) |

## Regras

- O original é **só leitura**. Nenhum envio para ele.
- **Porta só abre com clique.** Abrir pela linha de comando preenche os campos e não conecta.
- Os testes usam porta falsa (`AIVirtualSerial`, na biblioteca CHATGPT).
- Uma porta, um dono: se o MultiCNC ou o MultiArm estiver usando, dizer qual.
