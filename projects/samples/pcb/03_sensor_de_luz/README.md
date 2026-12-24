# Sensor de luz com LM358

**Nível:** básico a médio

O mesmo efeito da luz automática, mas sem programa: um comparador liga o LED quando escurece. Compare com os projetos de Arduino e de PIC.

## Especificações

- Alimentação: 5 V, cerca de 10 mA
- Comparador: metade de um LM358; a outra metade fica como seguidor aterrado
- Ajuste: trimpot de 10 kΩ
- Histerese: cerca de 0,1 V, dada por R2 (10 kΩ) e R3 (470 kΩ), somada à resistência do trimpot
- Corrente no LED: cerca de 3 mA (a saída do LM358 chega a 3,5 V)

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 70 x 50 mm, uma face (cobre embaixo), trilha de 0.8 mm, folga de 0.4 mm, 31 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | 100nF | Ceramico 0.1 pol | C1 |
| 1 | Branco | LED 5 mm | D1 |
| 1 | GL5528 | LDR | LDR1 |
| 2 | 10K | Resistor 0.4 pol | R1, R2 |
| 1 | 470K | Resistor 0.4 pol | R3 |
| 1 | 330R | Resistor 0.4 pol | R4 |
| 1 | 5V | Borne 2 vias | TB1 |
| 1 | LM358 | LM358 (DIP-8) | U1 |
| 1 | 10K | Trimpot | VR1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, U1.8, C1.1, LDR1.1, VR1.3 |
| GND | TB1.2, U1.4, C1.2, R1.1, VR1.1, D1.1, U1.5 |
| Luz | LDR1.2, R1.2, U1.2 |
| Ajuste | VR1.2, R2.1 |
| Entrada + | R2.2, U1.3, R3.1 |
| Saida | U1.1, R3.2, R4.1 |
| LED | R4.2, D1.2 |
| Seguidor livre | U1.6, U1.7 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V
- Soquete DIP-8

## Software

- Não usa microcontrolador nem código.
- **MakePCB:** abra `sensor_de_luz.mpcb` para ver ou mudar a placa.
- **LaserPCB:** no MakePCB, use **Abrir no LaserPCB** para gravar a isolação. **RouterPCB:** abra a pasta `gerber/` para fresar.
- **MultiPhysics:** no MakePCB, use **Exportar > MultiPhysics** para conferir as ligações. O LM358 ainda não tem modelo de simulação: a análise cobre só as ligações.

## Como fazer

1. Fabrique a placa, de uma face.
2. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo. Nos eletrolíticos, o terminal quadrado é o positivo.
3. Encaixe o LM358 com o pino 1 no terminal quadrado.
4. Ligue 5 V, gire o trimpot até o LED apagar e cubra o LDR para testar.
