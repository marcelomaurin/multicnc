# Painel frontal do dimmer

**Nível:** médio

Painel de acrílico para o [Dimmer com medidor pela serial](../../arduino/02_dimmer_serial/README.md): junta a parte eletrônica e a usinagem. O potenciômetro, o LED e o botão vão no painel, ligados à placa por fios.

## Especificações

- Peça pronta: 110 x 70 x 3 mm
- Furos: potenciômetro 7,2 mm, LED 5,2 mm, botão 12,2 mm e quatro M3 de 3,4 mm, em 98 x 58 mm
- Textos com 0,6 mm de profundidade
- Avanços e rotações são ponto de partida. Teste num retalho e ajuste para a sua máquina, fresa e material. No acrílico, prefira o fundido (cast) e fresa de um corte: calor demais derrete a borda.

## Projeto

<!-- gerado -->
![Simulação do corte](simulacao.png)

**Material:** Acrilico, 130 x 90 x 3.0 mm. Zero XY: canto inferior esquerdo. Z = 0 no topo do material. Altura segura: 10 mm.

### Operações

| Ordem | Operação | Tipo | Ferramenta | Profundidade |
| ---: | --- | --- | --- | ---: |
| 1 | Textos | Gravacao | Gravador 30 graus | 0.6 mm |
| 2 | Furos M3 | Perfil | Fresa reta 3 mm | 3.2 mm |
| 3 | Furos do painel | Bolsao | Fresa reta 3 mm | 3.2 mm |
| 4 | Recorte com pontes | Perfil | Fresa reta 3 mm | 3.3 mm |

### Ferramentas

| Ferramenta | Diâmetro | Rotação | Avanço | Mergulho | Passada |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fresa reta 3 mm | 3.00 mm | 12000 rpm | 700 mm/min | 150 mm/min | 1.0 mm |
| Gravador 30 graus | 3.18 mm | 12000 rpm | 500 mm/min | 200 mm/min | 1.0 mm |

### Programas, na ordem de uso

| Arquivo | Ferramenta | Tempo estimado |
| --- | --- | ---: |
| `gcode/painel_do_dimmer_1_Gravador_30_graus.gcode` | Gravador 30 graus | 0:48 |
| `gcode/painel_do_dimmer_2_Fresa_reta_3_mm.gcode` | Fresa reta 3 mm | 3:47 |

<!-- fim -->

## Também é preciso

- Potenciômetro de painel de 10 kΩ com botão (knob)
- Botão de painel de 12 mm, normalmente aberto
- Suporte de LED de 5 mm
- 4 espaçadores M3 e fios
- Óculos, protetor de ouvido e aspiração de pó

## Software

- **MakeRouter:** abra `painel_do_dimmer.mrouter` para mudar medidas, texto e ferramentas, ver a simulação e gerar o G-code outra vez.
- **MultiCNC:** abra os arquivos da pasta `gcode/`, na ordem da tabela, um para cada ferramenta.
- **SimuCNC:** serve para ensaiar o programa sem máquina.

## Como fazer

1. Prenda o material numa base de sacrifício: o recorte passa 0,3 mm abaixo da chapa. Deixe as presilhas fora do caminho.
2. Zere X e Y no canto inferior esquerdo e Z no topo do material.
3. Abra o primeiro programa no MultiCNC, confira a prévia e faça um ensaio com a fresa levantada.
4. A cada troca de ferramenta, zere **só o Z** e mantenha o X e o Y.
5. Corte as pontes com serra ou formão e lixe as bordas.
6. Mantenha a película até o fim e só então monte as peças.
