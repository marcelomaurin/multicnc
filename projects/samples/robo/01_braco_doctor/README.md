# Robô: braço do Doctor sobre a esteira

**Situação: planejado, ainda não começado.** Decisão do usuário (27/12/2026): este braço é o equipamento de referência da simulação no tempo do MultiPhysics e entra como exemplo. Começar só depois das pendências atuais.

![Braço sobre o carro da esteira](../../../../multiarm/projects/esteira_robotica/imgs/05_braco_sg90_sobre_carro.jpg)

As fotos, a pinagem e o protocolo estão em [multiarm/projects/esteira_robotica](../../../../multiarm/projects/esteira_robotica/README.md); não copie, aponte para lá. Origem: projeto `marcelomaurin/doctor`.

## O que já se sabe

Do perfil `multiarm/samples/perfis/doctor_bancada.json` (medidas do usuário em 22/12/2026) e das fotos:

| Item | Valor |
| --- | --- |
| Esteira | curso de 450 mm, motor de passo, correia dentada, dois fins de curso |
| Altura do ombro até a mesa | 85 mm |
| Ombro ao cotovelo | 70 mm |
| Cotovelo à ponta da garra | 92 mm |
| Juntas | base, ombro e cotovelo, de -90 a 90 graus no perfil |
| Servos | 4 SG90: três nas juntas e um na garra |
| Controladora | Arduino Mega 2560 com Sensor Shield V2.0, 9600 bps |

## O que falta medir ou confirmar

- massa de cada parte do braço, da garra e do carro;
- carga máxima que o braço vai levantar;
- tensão que chega aos servos e corrente da fonte;
- torque e velocidade reais dos servos: os do catálogo entram só como ESTIMATIVA;
- modelo do motor de passo, dentes da polia e passo da correia;
- se os 35 mm da placa do carro até a mesa estão certos.

Sem esses dados a simulação deve dizer o que falta, e não usar valor inventado.

## O que o exemplo deve ter quando pronto

1. Projeto `.mproj` com as tarefas do braço, da montagem à simulação.
2. Montagem `.massembly` com as peças e juntas, e as peças em `.mcad`.
3. Simulação de um movimento completo: pegar uma peça, levantar, andar na esteira e soltar.
4. Relatório com o torque pedido e o disponível em cada junta ao longo do tempo, e o instante e a junta em que falta torque.
5. Um caso com falha de propósito (peça pesada demais) que a simulação precisa achar.

A simulação não move o braço real. Comparar com o braço de verdade é um ensaio à parte, com o usuário presente.

## Depende de

- PF1 (motor de passo da esteira), PF5 (braço) e PF3 (simulação no tempo) do `AGENTS.md`;
- biblioteca CHATGPT: `airobot_model`, `airobot_kinematics` e `airobot_safety`.
