# Dado eletrônico

**Nível:** básico a médio

Sete LEDs na posição dos pontos de um dado. Enquanto o botão está apertado o número gira rápido demais para o olho; ao soltar, ele desacelera e para.

## Especificações

- Alimentação: 5 V, até 40 mA com seis LEDs acesos
- Microcontrolador: PIC16F628A, oscilador interno de 4 MHz
- Saídas: 4 pinos para 7 LEDs. RB2, RB3 e RB4 acendem dois LEDs cada, cerca de 13 mA por pino (limite de 25 mA)
- Entrada: botão no RB0, com pull-up interno
- Sorteio: pelo instante em que se solta o botão

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 100 x 60 mm, duas faces, trilha de 0.7 mm, folga de 0.4 mm, 63 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | 100nF | Ceramico 0.1 pol | C1 |
| 1 | 100uF | Eletrolitico 6.3 mm | C2 |
| 7 | Vermelho | LED 5 mm | D1, D2, D3, D4, D5, D6, D7 |
| 7 | 470R | Resistor 0.4 pol | R2, R3, R4, R5, R6, R7, R8 |
| 1 | 10K | Resistor 0.4 pol | R1 |
| 1 | JOGAR | Botao 6x6 | SW1 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | PIC16F628A | PIC16F628A (DIP-18) | U1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C2.1, R1.1, U1.14, C1.1 |
| GND | TB1.2, C2.2, U1.5, C1.2, SW1.3, D1.1, D2.1, D3.1, D4.1, D5.1, D6.1, D7.1 |
| MCLR | U1.4, R1.2 |
| RB0 botao | U1.6, SW1.1 |
| RB1 centro | U1.7, R5.1 |
| RB2 diagonal 1 | U1.8, R2.1, R8.1 |
| RB3 diagonal 2 | U1.9, R3.1, R7.1 |
| RB4 lados | U1.10, R4.1, R6.1 |
| LED D1 | R2.2, D1.2 |
| LED D2 | R3.2, D2.2 |
| LED D3 | R4.2, D3.2 |
| LED D4 | R5.2, D4.2 |
| LED D5 | R6.2, D5.2 |
| LED D6 | R7.2, D6.2 |
| LED D7 | R8.2, D7.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V regulada
- Soquete DIP-18
- Gravador de PIC (PICkit ou similar)

## Software

- Código: [`main.c`](main.c), para o compilador MPLAB XC8 da Microchip.
- Compilar: `xc8-cc -mcpu=16F628A main.c -o programa.hex`.
- **Ainda não compilado nem testado em placa:** não há compilador de PIC neste computador, e o MultiPhysics ainda não simula PIC. Os registradores foram escritos conforme a folha de dados; compile e teste em protoboard antes de fabricar.
- Gravar: PICkit ou similar, com o chip fora da placa.
- Placa: abra o arquivo `.mpcb` no MakePCB. O MultiPhysics analisa as ligações, mas não roda o programa.

## Como fazer

1. Fabrique a placa. São duas faces: sem furo metalizado, solde dos dois lados e passe um fio nas vias.
2. Solde resistores, soquete, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo e o **+** marca o anodo.
3. Meça 5 V entre os pinos 14 e 5 do soquete, desligue e encaixe o PIC gravado.
4. Segure o botão, solte e espere o dado parar.
