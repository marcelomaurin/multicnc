# Sequencial de 4 LEDs

**Nível:** básico

Quatro LEDs com três efeitos: vai e volta, enche e alternado. O botão troca o efeito. É o primeiro contato com portas, atraso e leitura de botão no PIC.

## Especificações

- Alimentação: 5 V, até 40 mA nos LEDs
- Microcontrolador: PIC16F628A, oscilador interno de 4 MHz (sem cristal)
- Entrada: botão no RB0, com pull-up interno
- Saídas: RB1 a RB4, cerca de 9 mA por LED
- Passo do efeito: 150 ms

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 75 x 60 mm, uma face (cobre embaixo), trilha de 0.7 mm, folga de 0.4 mm, 50 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | 100nF | Ceramico 0.1 pol | C1 |
| 1 | 100uF | Eletrolitico 6.3 mm | C2 |
| 4 | Vermelho | LED 5 mm | D1, D2, D3, D4 |
| 4 | 330R | Resistor 0.4 pol | R2, R3, R4, R5 |
| 1 | 10K | Resistor 0.4 pol | R1 |
| 1 | EFEITO | Botao 6x6 | SW1 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | PIC16F628A | PIC16F628A (DIP-18) | U1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C2.1, R1.1, U1.14, C1.1 |
| GND | TB1.2, C2.2, U1.5, C1.2, SW1.3, D1.1, D2.1, D3.1, D4.1 |
| MCLR | U1.4, R1.2 |
| RB0 botao | U1.6, SW1.1 |
| RB1 | U1.7, R2.1 |
| LED D1 | R2.2, D1.2 |
| RB2 | U1.8, R3.1 |
| LED D2 | R3.2, D2.2 |
| RB3 | U1.9, R4.1 |
| LED D3 | R4.2, D3.2 |
| RB4 | U1.10, R5.1 |
| LED D4 | R5.2, D4.2 |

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

1. Fabrique a placa, de uma face.
2. Solde resistores, soquete, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo e o **+** marca o anodo.
3. Meça 5 V entre os pinos 14 e 5 do soquete, desligue e encaixe o PIC gravado.
4. Ligue: o ponto de luz corre. Aperte o botão para trocar o efeito.
