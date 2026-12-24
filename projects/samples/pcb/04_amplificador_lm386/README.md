# Amplificador de áudio com LM386

**Nível:** médio

Amplificador pequeno para alto-falante de 8 Ω, com controle de volume. Serve para celular, rádio ou os sons de outro projeto.

## Especificações

- Alimentação: 9 V (bateria ou fonte), 5 a 12 V
- Potência: cerca de 0,5 W em 8 Ω, conforme a versão do LM386
- Ganho: 20 vezes (pinos 1 e 8 abertos)
- Entrada: um canal, até cerca de 0,2 V de pico no volume máximo sem distorcer
- Saída: capacitor de 220 uF, corte perto de 90 Hz com 8 Ω

## Projeto

<!-- gerado -->
![Placa](placa.png)

**Placa:** 80 x 50 mm, uma face (cobre embaixo), trilha de 0.9 mm, folga de 0.4 mm, 35 furos. Roteada por completo, sem erro na verificação (DRC).

### Lista de peças

| Qtd. | Valor | Encapsulamento | Referências |
| ---: | --- | --- | --- |
| 1 | 100nF | Poliester 0.2 pol | C1 |
| 1 | 10uF | Eletrolitico 5 mm | C2 |
| 1 | 100uF | Eletrolitico 8 mm | C3 |
| 1 | 100nF | Ceramico 0.1 pol | C4 |
| 1 | 220uF | Eletrolitico 8 mm | C5 |
| 1 | 47nF | Ceramico 0.1 pol | C6 |
| 1 | ENTRADA | Barra 1x2 | J1 |
| 1 | 10R | Resistor 0.4 pol | R1 |
| 1 | 9V | Borne 2 vias | TB1 |
| 1 | FALANTE | Borne 2 vias | TB2 |
| 1 | LM386 | LM386 (DIP-8) | U1 |
| 1 | 10K | Potenciometro | VR1 |

### Ligações

O número depois do ponto é o terminal (no CI, o pino).

| Rede | Terminais |
| --- | --- |
| VCC (+9 V) | TB1.1, C3.1, C4.1, U1.6 |
| GND | TB1.2, C3.2, C4.2, U1.4, U1.2, J1.2, VR1.1, C2.2, R1.2, TB2.1 |
| Entrada | J1.1, VR1.3 |
| Volume | VR1.2, C1.1 |
| Entrada + | C1.2, U1.3 |
| Bypass | U1.7, C2.1 |
| Saida | U1.5, C5.1, C6.1 |
| Zobel | C6.2, R1.1 |
| Falante | C5.2, TB2.2 |

<!-- fim -->

## Também é preciso

- Alto-falante de 8 Ω, 1 W
- Bateria de 9 V ou fonte
- Soquete DIP-8
- Cabo com plugue P2; para somar os dois canais, use um resistor de 1 kΩ em cada um

## Software

- Não usa microcontrolador nem código.
- **MakePCB:** abra `amplificador_lm386.mpcb` para ver ou mudar a placa.
- **LaserPCB:** no MakePCB, use **Abrir no LaserPCB** para gravar a isolação. **RouterPCB:** abra a pasta `gerber/` para fresar.
- **MultiPhysics:** no MakePCB, use **Exportar > MultiPhysics** para conferir as ligações. O LM386 ainda não tem modelo de simulação: a análise cobre só as ligações.

## Como fazer

1. Fabrique a placa, de uma face. Mantenha os fios da entrada curtos.
2. Nos LEDs, o terminal quadrado é o catodo (perna curta) e o **+** marca o anodo. Nos eletrolíticos, o terminal quadrado é o positivo.
3. Comece com o volume no mínimo.
4. Ligue 9 V, conecte o áudio em J1 (terminal 1 é o sinal, 2 é o GND) e aumente aos poucos.
