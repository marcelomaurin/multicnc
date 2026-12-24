# Luz automática com aviso sonoro

**Nível:** médio

Acende uma lâmpada de LED quando escurece. O trimpot ajusta o ponto, a histerese evita que a luz pisque no limite, e um bipe avisa cada troca.

## Especificações

- Alimentação: 5 V, até 40 mA com o buzzer mais o consumo do microcontrolador
- Sensor: LDR GL5528 com 10 kΩ, no A0 (mais luz, mais tensão)
- Ajuste: trimpot de 10 kΩ no A1
- Histerese: 40 passos do conversor para cada lado, cerca de 0,2 V
- Confirmação: a condição precisa durar 0,5 s
- Buzzer: tipo ativo de 5 V, com no máximo 30 mA (o limite do pino é 40 mA)

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 95 x 65 mm, duas faces, trilha de 0.6 mm, folga de 0.4 mm, 65 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 2 | 22pF | Ceramico 0.1 pol | C1, C2 |
| 2 | 100nF | Ceramico 0.1 pol | C3, C4 |
| 1 | 100uF | Eletrolitico 6.3 mm | C5 |
| 1 | Branco | LED 5 mm | D1 |
| 1 | SERIAL | Barra 1x4 | J1 |
| 1 | GL5528 | LDR | LDR1 |
| 1 | 5V ativo | Buzzer 12 mm | LS1 |
| 2 | 10K | Resistor 0.4 pol | R1, R3 |
| 1 | 330R | Resistor 0.4 pol | R2 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | ATmega328P | ATmega328P (DIP-28) | U1 |
| 1 | 10K | Trimpot | VR1 |
| 1 | 16MHz | Cristal HC-49 | X1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C5.1, U1.7, C3.1, U1.20, C4.1, R1.1, J1.2, LDR1.1, VR1.3 |
| GND | TB1.2, C5.2, U1.8, C3.2, C1.2, C2.2, U1.22, C4.2, J1.1, R3.1, VR1.1, D1.1, LS1.2 |
| RESET | U1.1, R1.2 |
| XTAL1 | U1.9, X1.1, C1.1 |
| XTAL2 | U1.10, X1.2, C2.1 |
| RX (D0) | U1.2, J1.3 |
| TX (D1) | U1.3, J1.4 |
| A0 luz | U1.23, LDR1.2, R3.2 |
| A1 ajuste | U1.24, VR1.2 |
| D8 buzzer | U1.14, LS1.1 |
| D9 lampada | U1.15, R2.1 |
| LED | R2.2, D1.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V regulada, 500 mA (carregador USB serve)
- Soquete DIP-28 estreito (0,3 pol)
- ATmega328P já com o bootloader do Arduino, ou um Arduino Uno para gravá-lo no soquete
- Conversor USB-serial de 5 V para ver as mensagens em J1 (GND, 5 V, RX, TX)

## Software

- Código: [`luz_automatica.ino`](luz_automatica.ino), sem biblioteca externa. Programa compilado: [`luz_automatica.hex`](luz_automatica.hex).
- Compilar: Arduino IDE ou `arduino-cli compile --fqbn arduino:avr:uno <pasta com o nome luz_automatica>`. Compilado aqui com o pacote AVR 1.8.8.
- Simular: abra `firmware.msfw.json` no MultiPhysics (etapa 9 Circuito). Ele carrega a placa e o programa. Diminua a luz do LDR1 na lista de entradas até a lâmpada acender.
- Placa: abra `luz_automatica.mpcb` no MakePCB. Daí vá para o LaserPCB, o RouterPCB ou use os Gerbers da pasta `gerber/`.

## Como fazer

1. Fabrique a placa. São duas faces: sem furo metalizado, solde dos dois lados e passe um fio nas vias.
2. Solde nesta ordem: resistores, soquete, cristal, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo.
3. Antes de pôr o CI, ligue os 5 V e meça: 5 V entre os pinos 7 e 8 do soquete.
4. Desligue, encaixe o ATmega328P gravado e ligue de novo.
5. Com a luz normal do ambiente, gire o trimpot até a lâmpada apagar. Cubra o LDR para testar.
