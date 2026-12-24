# Pisca-pisca com dois transistores

**Nível:** básico

O multivibrador astável clássico: dois transistores se alternam e piscam dois LEDs. Bom primeiro projeto de placa, com uma face e poucas peças.

## Especificações

- Alimentação: 5 V, cerca de 10 mA. Não use mais de 6 V: a junção base-emissor do BC548 só suporta 5 a 6 V no sentido inverso
- Período: 0,693 x (R2 x C2 + R3 x C1), cerca de 0,65 s
- Corrente por LED: cerca de 9 mA
- Para piscar mais devagar, aumente C1 e C2

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 60 x 48 mm, uma face (cobre embaixo), trilha de 0.8 mm, folga de 0.4 mm, 28 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 2 | 10uF | Eletrolitico 5 mm | C1, C2 |
| 1 | Vermelho | LED 5 mm | D1 |
| 1 | Verde | LED 5 mm | D2 |
| 2 | BC548 | TO-92 | Q1, Q2 |
| 2 | 330R | Resistor 0.4 pol | R1, R4 |
| 2 | 47K | Resistor 0.4 pol | R2, R3 |
| 1 | 5V | Borne 2 vias | TB1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+5 V) | TB1.1, R1.2, R2.2, R3.2, R4.2 |
| GND | TB1.2, Q1.1, Q2.1 |
| LED D1 | R1.1, D1.2 |
| LED D2 | R4.1, D2.2 |
| Coletor Q1 | Q1.3, D1.1, C1.1 |
| Coletor Q2 | Q2.3, D2.1, C2.1 |
| Base Q2 | Q2.2, R3.1, C1.2 |
| Base Q1 | Q1.2, R2.1, C2.2 |

<!-- fim -->

## Também é preciso

- Fonte de 5 V

## Software

- Não usa microcontrolador nem código.
- **MakePCB:** abra `pisca_transistores.mpcb` para ver ou mudar a placa.
- **LaserPCB:** no MakePCB, use **Abrir no LaserPCB** para gravar a isolação. **RouterPCB:** abra a pasta `gerber/` para fresar.
- **MultiPhysics:** no MakePCB, use **Exportar > MultiPhysics** para conferir as ligações. Transistor ainda não tem modelo de simulação: a análise cobre só as ligações.

## Como fazer

1. Fabrique a placa, de uma face.
2. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo. Nos eletrolíticos, o terminal quadrado é o positivo.
3. Confira os transistores: os furos seguem os nomes E, B e C do MakePCB.
4. Ligue 5 V em TB1 (terminal 1 é o positivo). Os LEDs se alternam.
