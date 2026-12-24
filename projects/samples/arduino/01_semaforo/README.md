# Semáforo com botão de pedestre

**Nível:** básico

Um semáforo de carros e um de pedestres. O botão registra o pedido, e a travessia abre depois do tempo mínimo de verde. O programa usa `millis()` e uma máquina de estados, sem `delay()`.

## Especificações

- Alimentação: 5 V, até 30 mA nos LEDs mais o consumo do microcontrolador
- Microcontrolador: ATmega328P, cristal de 16 MHz
- Entrada: botão no D2, com pull-up interno
- Saídas: D8, D9 e D10 (carros); D11 e D12 (pedestre), cerca de 9 mA por LED
- Tempos: verde mínimo 4 s, amarelo 2 s, segurança 1 s, travessia 5 s, aviso piscando 2 s
- Serial: 9600 bps, mostra cada mudança

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 100 x 72 mm, duas faces, trilha de 0.6 mm, folga de 0.4 mm, 85 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 2 | 22pF | Ceramico 0.1 pol | C1, C2 |
| 2 | 100nF | Ceramico 0.1 pol | C3, C4 |
| 1 | 100uF | Eletrolitico 6.3 mm | C5 |
| 2 | Verde | LED 5 mm | D1, D5 |
| 2 | Vermelho | LED 5 mm | D3, D4 |
| 1 | Amarelo | LED 5 mm | D2 |
| 1 | SERIAL | Barra 1x4 | J1 |
| 5 | 330R | Resistor 0.4 pol | R2, R3, R4, R5, R6 |
| 1 | 10K | Resistor 0.4 pol | R1 |
| 1 | PEDESTRE | Botao 6x6 | SW1 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | ATmega328P | ATmega328P (DIP-28) | U1 |
| 1 | 16MHz | Cristal HC-49 | X1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C5.1, U1.7, C3.1, U1.20, C4.1, R1.1, J1.2 |
| GND | TB1.2, C5.2, U1.8, C3.2, C1.2, C2.2, U1.22, C4.2, SW1.3, J1.1, D1.1, D2.1, D3.1, D4.1, D5.1 |
| RESET | U1.1, R1.2 |
| XTAL1 | U1.9, X1.1, C1.1 |
| XTAL2 | U1.10, X1.2, C2.1 |
| RX (D0) | U1.2, J1.3 |
| TX (D1) | U1.3, J1.4 |
| D2 botao | U1.4, SW1.1 |
| D8 carro verde | U1.14, R2.1 |
| LED D1 | R2.2, D1.2 |
| D9 carro amarelo | U1.15, R3.1 |
| LED D2 | R3.2, D2.2 |
| D10 carro vermelho | U1.16, R4.1 |
| LED D3 | R4.2, D3.2 |
| D11 pedestre vermelho | U1.17, R5.1 |
| LED D4 | R5.2, D4.2 |
| D12 pedestre verde | U1.18, R6.1 |
| LED D5 | R6.2, D5.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V regulada, 500 mA (carregador USB serve)
- Soquete DIP-28 estreito (0,3 pol)
- ATmega328P já com o bootloader do Arduino, ou um Arduino Uno para gravá-lo no soquete
- Conversor USB-serial de 5 V para ver as mensagens em J1 (GND, 5 V, RX, TX)

## Software

- Código: [`semaforo.ino`](semaforo.ino), sem biblioteca externa. Programa compilado: [`semaforo.hex`](semaforo.hex).
- Compilar: Arduino IDE ou `arduino-cli compile --fqbn arduino:avr:uno <pasta com o nome semaforo>`. Compilado aqui com o pacote AVR 1.8.8.
- Simular: abra `firmware.msfw.json` no MultiPhysics (etapa 9 Circuito). Ele carrega a placa e o programa. Aperte o botão SW1 no desenho e acompanhe as cores.
- Placa: abra `semaforo.mpcb` no MakePCB. Daí vá para o LaserPCB, o RouterPCB ou use os Gerbers da pasta `gerber/`.

## Como fazer

1. Fabrique a placa. São duas faces: sem furo metalizado, solde dos dois lados e passe um fio nas vias.
2. Solde nesta ordem: resistores, soquete, cristal, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo.
3. Antes de pôr o CI, ligue os 5 V e meça: 5 V entre os pinos 7 e 8 do soquete.
4. Desligue, encaixe o ATmega328P gravado e ligue de novo.
5. Aperte o botão: em até 4 s o amarelo acende e a travessia começa.
