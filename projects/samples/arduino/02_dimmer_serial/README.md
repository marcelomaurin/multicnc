# Dimmer com medidor pela serial

**Nível:** básico a médio

O potenciômetro controla o brilho de um LED por PWM, com curva corrigida para o olho. O botão liga e desliga, e a serial mostra a tensão e aceita comandos.

## Especificações

- Alimentação: 5 V, até 15 mA no LED mais o consumo do microcontrolador
- Entrada analógica: A0, 0 a 5 V, média de 8 leituras de 10 bits
- PWM: D9, 490 Hz, 8 bits
- Botão: D2, com pull-up interno e filtro de 30 ms
- Serial: 9600 bps. `L` liga, `D` desliga, `0` a `9` fixam o brilho, `P` volta ao potenciômetro
- Painel frontal: projeto [Painel do dimmer](../../router/04_painel_do_dimmer/README.md)

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 90 x 65 mm, duas faces, trilha de 0.6 mm, folga de 0.4 mm, 68 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 2 | 22pF | Ceramico 0.1 pol | C1, C2 |
| 3 | 100nF | Ceramico 0.1 pol | C3, C4, C6 |
| 1 | 100uF | Eletrolitico 6.3 mm | C5 |
| 1 | Branco | LED 5 mm | D1 |
| 1 | SERIAL | Barra 1x4 | J1 |
| 1 | 10K | Resistor 0.4 pol | R1 |
| 1 | 330R | Resistor 0.4 pol | R2 |
| 1 | LIGA | Botao 6x6 | SW1 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | ATmega328P | ATmega328P (DIP-28) | U1 |
| 1 | 10K | Potenciometro | VR1 |
| 1 | 16MHz | Cristal HC-49 | X1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C5.1, U1.7, C3.1, U1.20, C4.1, R1.1, J1.2, VR1.3 |
| GND | TB1.2, C5.2, U1.8, C3.2, C1.2, C2.2, U1.22, C4.2, SW1.3, J1.1, VR1.1, C6.2, D1.1 |
| RESET | U1.1, R1.2 |
| XTAL1 | U1.9, X1.1, C1.1 |
| XTAL2 | U1.10, X1.2, C2.1 |
| RX (D0) | U1.2, J1.3 |
| TX (D1) | U1.3, J1.4 |
| D2 botao | U1.4, SW1.1 |
| A0 potenciometro | U1.23, VR1.2, C6.1 |
| D9 PWM | U1.15, R2.1 |
| LED | R2.2, D1.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V regulada, 500 mA (carregador USB serve)
- Soquete DIP-28 estreito (0,3 pol)
- ATmega328P já com o bootloader do Arduino, ou um Arduino Uno para gravá-lo no soquete
- Conversor USB-serial de 5 V para ver as mensagens em J1 (GND, 5 V, RX, TX)

## Software

- Código: [`dimmer_serial.ino`](dimmer_serial.ino), sem biblioteca externa. Programa compilado: [`dimmer_serial.hex`](dimmer_serial.hex).
- Compilar: Arduino IDE ou `arduino-cli compile --fqbn arduino:avr:uno <pasta com o nome dimmer_serial>`. Compilado aqui com o pacote AVR 1.8.8.
- Simular: abra `firmware.msfw.json` no MultiPhysics (etapa 9 Circuito). Ele carrega a placa e o programa. Mude o VR1 na lista de entradas e veja o brilho e a serial.
- Placa: abra `dimmer_serial.mpcb` no MakePCB. Daí vá para o LaserPCB, o RouterPCB ou use os Gerbers da pasta `gerber/`.

## Como fazer

1. Fabrique a placa. São duas faces: sem furo metalizado, solde dos dois lados e passe um fio nas vias.
2. Solde nesta ordem: resistores, soquete, cristal, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo.
3. Antes de pôr o CI, ligue os 5 V e meça: 5 V entre os pinos 7 e 8 do soquete.
4. Desligue, encaixe o ATmega328P gravado e ligue de novo.
5. Gire o potenciômetro: o LED vai de apagado ao brilho máximo.
