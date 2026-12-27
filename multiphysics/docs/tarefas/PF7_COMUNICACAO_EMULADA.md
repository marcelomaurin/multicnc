# PF7: emular a comunicação da placa, a partir do firmware

**1. Contexto.** Pedido do usuário em 27/12/2026: o MultiPhysics deve simular a comunicação com base no firmware, como uma emulação. **Uma boa parte já existe:** o ATmega328P é emulado instrução por instrução, com o `.hex` de verdade (`src/runtime/multiphysics_avr.pas`), e a serial dele envia e recebe no tempo certo, conforme `UBRR`. O que falta é o outro lado da linha, o tempo de cada byte e os defeitos.

**2. Finalidade.** Descobrir no computador se a placa e o programa que fala com ela se entendem, antes de ligar o cabo.

**3. Requisitos atendidos.** Pedido de 27/12/2026; FW6 do MNote2.

**4. Entradas.** `TAVR.SendSerial` e `TakeSerial`; `multiphysics_boardstation.pas`; os três exemplos de `projects/samples/arduino/`; formato `<projeto>.serial.json` (FW6).

**5. Especificação**

| Parte | Hoje | Entregar |
| --- | --- | --- |
| Firmware | Emulado de verdade | Igual |
| Bytes | Texto corrido, sem hora | Byte, sentido e instante da **simulação** |
| Velocidade do computador | Não existe: tudo chega certo | Escolher a velocidade do outro lado. Diferença acima de uns 4% corrompe, bit a bit, como na linha real |
| Formato | Não conferido | 8N1 e os outros; erro de quadro marcado no registrador `FE0` |
| Fila de recepção | Fila sem limite | Dois bytes, como no chip: transbordou, marca `DOR0` e perde |
| Outro lado | A pessoa digita | Roteiro que envia, espera e confere |
| Defeitos | Não há | Byte perdido, byte trocado, atraso, cabo solto, reinício da placa |
| I2C e SPI | Sem dispositivo respondendo | Só avisar "o firmware procurou o endereço 0x3C e ninguém respondeu" |

- Mesma semente, mesmo defeito, no mesmo byte: o resultado se repete.
- A captura sai em `<projeto>.serial-capture.json`, lida pela FW6 sem conversão.
- Outro microcontrolador: diz que não emula. Nunca imitar a resposta esperada como se fosse a placa.

**Interface**, na etapa **Rodar o programa**

- A caixa da serial vira a mesma conversa da FW6: computador à direita, placa à esquerda, instante ao lado.
- **Velocidade do computador** ao lado, com a do firmware lida do chip: "O firmware usa 9600".
- **Roteiro:** abrir, rodar, e cada linha fica verde ou vermelha, com o motivo.
- **Causar um defeito**, igual ao que o ensaio de motor já tem.
- Conclusão no topo: "A placa respondeu às 12 mensagens" ou "A placa não respondeu ao `P`".

**Estados:** sem programa; programa sem serial ("Este firmware não liga a serial"); velocidade igual; diferente; roteiro rodando; passou; falhou, com o instante; defeito ativo, sempre visível; muita coisa.

**6. Interfaces.** `SendSerial` e `TakeSerial` continuam como estão: `test_avr`, `test_board` e `test_samples` não mudam.

**7. Procedimento.** Bytes com hora; outro lado com velocidade; erros do chip; roteiro; defeitos; tela.

**8. Decisões.** A emulação do chip fica fiel à folha de dados; a linha (cabo, conversor) é um modelo simples, e a tela diz isso.

**9. Proibido.** Abrir porta real. Dizer que a comunicação está validada: o texto é "passou na emulação".

**10. Riscos.** O erro de velocidade próprio do chip: a 16 MHz, 115200 sai 2,1% fora com `U2X`, e 3,5% sem ele. Isso é real e tem de aparecer.

**11. Resultado esperado.** Outro lado da linha, roteiro, defeitos, captura, tela e testes.

**12. Pronto quando**

- o roteiro do dimmer passa a 9600 e falha a 115200, com o motivo certo;
- um byte a 9600 em 8N1 leva 1,0417 ms, com erro menor que um ciclo do chip somado ao arredondamento do `UBRR`;
- três bytes seguidos sem leitura marcam o transbordo;
- rodar duas vezes dá a mesma captura, byte por byte;
- os testes atuais da placa passam sem mudança.

**13. Parar e perguntar.** Se o usuário quiser outro microcontrolador emulado: é uma tarefa grande, à parte.

**14. Referências.** Folha de dados do ATmega328P, capítulo da USART; `multiphysics/tests/test_avr.lpr`.
