# Luz noturna com PIC de 8 pinos

**Nível:** médio

Dois LEDs brancos acendem quando escurece. Mostra o conversor analógico do PIC12F675 e o uso de um transistor para a carga.

## Especificações

- Alimentação: 5 V, até 45 mA
- Microcontrolador: PIC12F675, oscilador interno de 4 MHz
- Sensor: LDR no GP0 (AN0). Ajuste: trimpot no GP1 (AN1)
- Carga: transistor BC548 com dois LEDs, até 20 mA em cada
- Histerese de 40 passos e confirmação de 0,5 s

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 75 x 50 mm, duas faces, trilha de 0.7 mm, folga de 0.4 mm, 40 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | 100nF | Ceramico 0.1 pol | C1 |
| 1 | 100uF | Eletrolitico 6.3 mm | C2 |
| 2 | Branco | LED 5 mm | D1, D2 |
| 1 | GL5528 | LDR | LDR1 |
| 1 | BC548 | TO-92 | Q1 |
| 2 | 10K | Resistor 0.4 pol | R1, R2 |
| 2 | 100R | Resistor 0.4 pol | R4, R5 |
| 1 | 2K2 | Resistor 0.4 pol | R3 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | PIC12F675 | PIC12F675 (DIP-8) | U1 |
| 1 | 10K | Trimpot | VR1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, C2.1, R1.1, U1.1, C1.1, LDR1.1, VR1.3, R4.1, R5.1 |
| GND | TB1.2, C2.2, U1.8, C1.2, R2.1, VR1.1, Q1.1 |
| GP3 | U1.4, R1.2 |
| AN0 luz | U1.7, LDR1.2, R2.2 |
| AN1 ajuste | U1.6, VR1.2 |
| GP2 | U1.5, R3.1 |
| Base | R3.2, Q1.2 |
| Coletor | Q1.3, D1.1, D2.1 |
| LED D1 | R4.2, D1.2 |
| LED D2 | R5.2, D2.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V regulada
- Soquete DIP-8
- Gravador de PIC (PICkit ou similar)

## Software

- Código: [`main.c`](main.c), para o compilador MPLAB XC8 da Microchip.
- Compilar: `xc8-cc -mcpu=12F675 main.c -o programa.hex`.
- **Ainda não compilado nem testado em placa:** não há compilador de PIC neste computador, e o MultiPhysics ainda não simula PIC. Os registradores foram escritos conforme a folha de dados; compile e teste em protoboard antes de fabricar.
- Gravar: PICkit ou similar, com o chip fora da placa. **Não apague a palavra de calibração do oscilador** (endereço 0x3FF); o gravador costuma preservá-la.
- Placa: abra o arquivo `.mpcb` no MakePCB. O MultiPhysics analisa as ligações, mas não roda o programa.

## Como fazer

1. Fabrique a placa. São duas faces: sem furo metalizado, solde dos dois lados e passe um fio nas vias.
2. Solde resistores, soquete, capacitores, LEDs e conectores. Nos LEDs, o terminal quadrado é o catodo e o **+** marca o anodo.
3. Confira o BC548: na placa os furos são E, B e C, da esquerda para a direita.
4. Meça 5 V entre os pinos 1 e 8 do soquete, desligue e encaixe o PIC gravado.
5. Gire o trimpot até os LEDs apagarem na luz do ambiente e cubra o LDR para testar.
