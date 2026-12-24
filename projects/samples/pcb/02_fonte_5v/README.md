# Fonte de 5 V com 7805

**Nível:** básico a médio

Recebe corrente alternada ou contínua e entrega 5 V estáveis para os outros projetos. A ponte retificadora aceita qualquer polaridade na entrada.

## Especificações

- Entrada: 7,5 a 9 V CA de transformador, ou 9 a 12 V CC. **Nunca ligue a rede elétrica nesta placa**
- Saída: 5 V, até 400 mA com dissipador
- Dissipação: (tensão no C1 - 5) x corrente. Com 12 V CC e 300 mA dá cerca de 1,7 W
- Sem dissipador, limite a cerca de 1 W
- Proteção: fusível rearmável de 500 mA na entrada
- Trilhas de 1,4 mm

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 80 x 50 mm, uma face (cobre embaixo), trilha de 1.4 mm, folga de 0.4 mm, 29 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | W04 | Ponte retificadora | BR1 |
| 2 | 100nF | Ceramico 0.1 pol | C2, C3 |
| 1 | 1000uF 25V | Eletrolitico 12.5 mm | C1 |
| 1 | 10uF 16V | Eletrolitico 5 mm | C4 |
| 1 | Verde | LED 3 mm | D1 |
| 1 | 500mA | Fusivel PTC | F1 |
| 1 | 1K | Resistor 0.4 pol | R1 |
| 1 | ENTRADA | Borne 2 vias | TB1 |
| 1 | SAIDA 5V | Borne 2 vias | TB2 |
| 1 | 7805 | TO-220 | U1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| Entrada A | TB1.1, F1.1 |
| Apos o fusivel | F1.2, BR1.2 |
| Entrada B | TB1.2, BR1.4 |
| V+ | BR1.1, C1.1, C2.1, U1.1 |
| GND | BR1.3, C1.2, C2.2, U1.2, C3.2, C4.2, D1.1, TB2.1 |
| +5 V | U1.3, C3.1, C4.1, R1.1, TB2.2 |
| LED | R1.2, D1.2 |

<!-- fim -->

## Também é preciso

- Dissipador para TO-220, com parafuso M3
- Transformador de 9 V CA ou fonte de 9 a 12 V CC

## Software

- Não usa microcontrolador nem código.
- **MakePCB:** abra `fonte_5v.mpcb` para ver ou mudar a placa.
- **LaserPCB:** no MakePCB, use **Abrir no LaserPCB** para gravar a isolação. **RouterPCB:** abra a pasta `gerber/` para fresar.
- **MultiPhysics:** no MakePCB, use **Exportar > MultiPhysics** para conferir as ligações. Regulador ainda não tem modelo de simulação: a análise cobre só as ligações.

## Como fazer

1. Fabrique a placa, de uma face.
2. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo. Nos eletrolíticos, o terminal quadrado é o positivo. C1 deve ser de 25 V ou mais.
3. Monte o 7805 com o dissipador: pino 1 entrada, 2 GND, 3 saída.
4. Ligue sem carga e meça de 4,8 a 5,2 V em TB2 (terminal 1 é o GND, 2 é +5 V) antes de usar.
