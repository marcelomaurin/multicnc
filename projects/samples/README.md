# Exemplos prontos

Projetos completos, do nível básico ao médio. Cada pasta tem especificações, lista de peças, ligações ou operações, arquivos para fabricar e o programa, quando existe.

| Projeto | Nível | Arquivos principais |
| --- | --- | --- |
| [Arduino: semáforo com pedestre](arduino/01_semaforo/README.md) | básico | placa, `.ino`, `.hex` |
| [Arduino: dimmer com medidor](arduino/02_dimmer_serial/README.md) | básico a médio | placa, `.ino`, `.hex` |
| [Arduino: luz automática](arduino/03_luz_automatica/README.md) | médio | placa, `.ino`, `.hex` |
| [PIC16F628A: sequencial de LEDs](pic/01_sequencial_leds/README.md) | básico | placa, `main.c` |
| [PIC16F628A: dado eletrônico](pic/02_dado_eletronico/README.md) | básico a médio | placa, `main.c` |
| [PIC12F675: luz noturna](pic/03_luz_noturna/README.md) | médio | placa, `main.c` |
| [PCB: pisca-pisca com transistores](pcb/01_pisca_transistores/README.md) | básico | placa |
| [PCB: fonte de 5 V](pcb/02_fonte_5v/README.md) | básico a médio | placa |
| [PCB: sensor de luz](pcb/03_sensor_de_luz/README.md) | básico a médio | placa |
| [PCB: amplificador de áudio](pcb/04_amplificador_lm386/README.md) | médio | placa |
| [Router: número de casa](router/01_numero_de_casa/README.md) | básico | `.mrouter`, G-code |
| [Router: bandeja organizadora](router/02_bandeja_organizadora/README.md) | básico | `.mrouter`, G-code |
| [Router: porta-chaves](router/03_porta_chaves/README.md) | básico a médio | `.mrouter`, G-code |
| [Router: painel do dimmer](router/04_painel_do_dimmer/README.md) | médio | `.mrouter`, G-code |

## Planejados

- [Robô: braço do Doctor sobre a esteira](robo/01_braco_doctor/README.md): referência da simulação no tempo do MultiPhysics. Ainda não começado.

## O que foi conferido

- **Placas:** todas roteadas, sem ligação pendente e sem erro na verificação do MakePCB. A lista de peças sai da própria placa.
- **Arduino:** compilados de verdade e executados na placa simulada do MultiPhysics, com botão, potenciômetro e LDR.
- **PIC:** o código ainda não foi compilado nem executado, por falta do compilador.
- **Router:** o G-code passa na verificação da suíte e na simulação de corte do MakeRouter.
- **Nada foi montado nem usinado de verdade.** Meça as tensões antes de encaixar os CIs e ensaie a máquina sem cortar.

## Refazer os arquivos

As placas, os Gerbers, as listas e o G-code são gerados por `tools/gen_samples.lpi`. O teste é `multiphysics/tests/test_samples.lpr`. Os textos ficam nos `README.md`; só o trecho entre as marcas `gerado` e `fim` é refeito.
