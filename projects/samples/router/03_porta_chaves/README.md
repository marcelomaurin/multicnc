# Porta-chaves de parede

**Nível:** básico a médio

Placa com a palavra CHAVES, cinco cavilhas de madeira como ganchos e dois furos para a parede.

## Especificações

- Peça pronta: 220 x 80 x 15 mm
- Cinco furos cegos de 8 mm, com 10 mm de profundidade, a cada 40 mm
- Dois furos de 5 mm, distantes 192 mm
- Avanços e rotações são ponto de partida. Teste num retalho e ajuste para a sua máquina, fresa e material.

## Projeto

<!-- gerado -->
![Simulação do corte](simulacao.png)

**Material:** Pinus, 240 x 100 x 15.0 mm. Zero XY: canto inferior esquerdo. Z = 0 no topo do material. Altura segura: 10 mm.

### Operações

| Ordem | Operação | Tipo | Ferramenta | Profundidade |
| ---: | --- | --- | --- | ---: |
| 1 | Texto | Gravacao | Fresa V 60 graus | 2.0 mm |
| 2 | Furos dos parafusos | Furacao | Broca 5 mm | 15.5 mm |
| 3 | Furos cegos das cavilhas | Bolsao | Fresa reta 3 mm | 10.0 mm |
| 4 | Recorte com pontes | Perfil | Fresa reta 6 mm | 15.3 mm |

### Ferramentas

| Ferramenta | Diâmetro | Rotação | Avanço | Mergulho | Passada |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fresa reta 6 mm | 6.00 mm | 18000 rpm | 1500 mm/min | 400 mm/min | 3.0 mm |
| Fresa reta 3 mm | 3.00 mm | 18000 rpm | 1000 mm/min | 300 mm/min | 1.5 mm |
| Fresa V 60 graus | 12.00 mm | 18000 rpm | 1000 mm/min | 300 mm/min | 2.0 mm |
| Broca 5 mm | 5.00 mm | 12000 rpm | 600 mm/min | 300 mm/min | 5.0 mm |

### Programas, na ordem de uso

| Arquivo | Ferramenta | Tempo estimado |
| --- | --- | ---: |
| `gcode/porta_chaves_1_Fresa_V_60_graus.gcode` | Fresa V 60 graus | 0:31 |
| `gcode/porta_chaves_2_Broca_5_mm.gcode` | Broca 5 mm | 0:21 |
| `gcode/porta_chaves_3_Fresa_reta_3_mm.gcode` | Fresa reta 3 mm | 4:43 |
| `gcode/porta_chaves_4_Fresa_reta_6_mm.gcode` | Fresa reta 6 mm | 2:36 |

<!-- fim -->

## Também é preciso

- 5 cavilhas de 8 x 50 mm
- Cola branca
- 2 parafusos de 4,5 x 40 mm e 2 buchas de 8 mm
- Óculos, protetor de ouvido e aspiração de pó

## Software

- **MakeRouter:** abra `porta_chaves.mrouter` para mudar medidas, texto e ferramentas, ver a simulação e gerar o G-code outra vez.
- **MultiCNC:** abra os arquivos da pasta `gcode/`, na ordem da tabela, um para cada ferramenta.
- **SimuCNC:** serve para ensaiar o programa sem máquina.

## Como fazer

1. Prenda o material numa base de sacrifício: o recorte passa 0,3 mm abaixo da chapa. Deixe as presilhas fora do caminho.
2. Zere X e Y no canto inferior esquerdo e Z no topo do material.
3. Abra o primeiro programa no MultiCNC, confira a prévia e faça um ensaio com a fresa levantada.
4. A cada troca de ferramenta, zere **só o Z** e mantenha o X e o Y.
5. Corte as pontes com serra ou formão e lixe as bordas.
6. Teste uma cavilha no furo antes de colar. Se ficar justa, lixe a cavilha.
