# Bandeja organizadora

**Nível:** básico

Bandeja de mesa com um espaço para canetas e dois para miudezas. Usa uma só fresa, então não há troca de ferramenta.

## Especificações

- Peça pronta: 240 x 140 x 18 mm
- Bolsões com 12 mm de profundidade; sobra um fundo de 6 mm
- Espaços: 212 x 36 mm e dois de 102 x 72 mm
- Avanços e rotações são ponto de partida. Teste num retalho e ajuste para a sua máquina, fresa e material.

## Projeto

<!-- gerado -->
![Simulação do corte](simulacao.png)

**Material:** Pinus ou MDF, 260 x 160 x 18.0 mm. Zero XY: canto inferior esquerdo. Z = 0 no topo do material. Altura segura: 10 mm.

### Operações

| Ordem | Operação | Tipo | Ferramenta | Profundidade |
| ---: | --- | --- | --- | ---: |
| 1 | Bolsos de 12 mm | Bolsao | Fresa reta 6 mm | 12.0 mm |
| 2 | Recorte com pontes | Perfil | Fresa reta 6 mm | 18.3 mm |

### Ferramentas

| Ferramenta | Diâmetro | Rotação | Avanço | Mergulho | Passada |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fresa reta 6 mm | 6.00 mm | 18000 rpm | 1500 mm/min | 400 mm/min | 3.0 mm |

### Programas, na ordem de uso

| Arquivo | Ferramenta | Tempo estimado |
| --- | --- | ---: |
| `gcode/bandeja_organizadora_1_Fresa_reta_6_mm.gcode` | Fresa reta 6 mm | 33:00 |

<!-- fim -->

## Também é preciso

- Feltro ou pés de borracha para o fundo
- Seladora ou cera
- Óculos, protetor de ouvido e aspiração de pó

## Software

- **MakeRouter:** abra `bandeja_organizadora.mrouter` para mudar medidas, texto e ferramentas, ver a simulação e gerar o G-code outra vez.
- **MultiCNC:** abra os arquivos da pasta `gcode/`, na ordem da tabela, um para cada ferramenta.
- **SimuCNC:** serve para ensaiar o programa sem máquina.

## Como fazer

1. Prenda o material numa base de sacrifício: o recorte passa 0,3 mm abaixo da chapa. Deixe as presilhas fora do caminho.
2. Zere X e Y no canto inferior esquerdo e Z no topo do material.
3. Abra o primeiro programa no MultiCNC, confira a prévia e faça um ensaio com a fresa levantada.
4. Corte as pontes com serra ou formão e lixe as bordas.
