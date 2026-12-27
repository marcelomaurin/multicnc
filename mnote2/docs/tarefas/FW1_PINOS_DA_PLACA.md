# FW1: da placa para o projeto de firmware

**1. Contexto.** O MakePCB conhece cada ligação da placa. O programa precisa dos mesmos pinos. Hoje a pessoa copia na mão, e **Exportar > MNote2** está desligado.

**2. Finalidade.** Acabar com o erro mais comum de firmware: pino trocado.

**3. Requisitos atendidos.** Pedido de 27/12/2026; recado de 24/12 sobre o menu desligado.

**4. Entradas.** M3; `TMPDocument` (`makepcb/src/core/makepcb_model.pas`, `PadNet`, `NetCount`); as três placas de `projects/samples/arduino/`.

**5. Especificação**

- O MakePCB grava `<placa>.pins.json`: formato, versão, placa, SHA-256 do `.mpcb`, microcontrolador e, por pino ligado: número do terminal, nome (D8, PB0), rede, componentes alcançados, e sentido provável.
- Seguir a rede através de **um** resistor, capacitor de acoplamento ou jumper, para dizer "D1, por R2". Nunca mais que um, para não inventar.
- O MNote2 cria `pinos.h`, com um nome por pino e o componente no comentário. O arquivo é **gerado**: a primeira linha diz isso.
- Nome do pino vem da rede; sem nome, da peça (`PINO_SW1`). Acento e espaço viram `_`; repetido ganha número.
- Terminais por microcontrolador em arquivo de dados com a fonte: ATmega328P, ATmega2560, ATmega32U4 e ESP32. Outro: exporta número e rede, sem adivinhar o nome.
- Avisos: pino só de entrada usado como saída, pino que afeta a partida do ESP32, serial compartilhada, alimentação solta.

**Interface**

- MakePCB: **Exportar > MNote2** liga quando há um microcontrolador. Mais de um: pergunta qual, com a referência e o desenho.
- MNote2, primeira vez: "Projeto novo para a placa Semáforo", com família e placa já escolhidas, a lista de pinos e **Criar**. A pessoa muda o nome de um pino clicando nele, e a mudança fica guardada.
- Painel **Pinos da placa**, à direita do editor. Clicar num pino acha o uso no código.
- **Placa mudou:** faixa laranja, "A placa mudou: D9 agora vai ao D4. **Atualizar os pinos** / **Ver a diferença**". Nada muda sozinho.

**Estados:** sem microcontrolador; um; vários; desconhecido; placa sem ligação roteada (vale o esquema, com aviso); placa mudou; arquivo de pinos editado à mão (avisa antes de refazer).

**6. Interfaces.** `board` e `ref` do `firmware.msfw.json` passam a ser preenchidos.

**7. Procedimento.** Exportador com teste; terminais; `pinos.h`; tela; diferença.

**8. Decisões.** Arquivo entre os programas, como no resto da suíte.

**9. Proibido.** Inventar pino. Refazer `pinos.h` apagando nome escolhido pela pessoa.

**10. Riscos.** Número do terminal não é número do pino do Arduino: no DIP-28, o terminal 14 é o D8.

**11. Resultado esperado.** Exportador, leitor, tabela, painel e testes nos dois programas.

**12. Pronto quando**

- a placa do semáforo dá D2 no botão, D8, D9 e D10 nos LEDs dos carros e D11 e D12 no pedestre, como no README dela;
- o `pinos.h` das três placas compila;
- trocar uma ligação no `.mpcb` faz aparecer a diferença certa;
- placa sem microcontrolador não oferece a exportação, e diz por quê.

**13. Parar e perguntar.** Se a mesma rede tiver dois pinos do microcontrolador.

**14. Referências.** `projects/samples/arduino/*/README.md`.
