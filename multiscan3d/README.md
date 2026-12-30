# MultiScan3D

Digitaliza uma peça em 3D com um Kinect parado e uma mesa giratória, e entrega STL, OBJ, PLY e um projeto do MultiCAD. Feito em Object Pascal (Lazarus), roda na CPU.

![Resultado de um scan simulado](imgs/resultado.png)

## Como usar

1. **Fita da mesa (PDF)** (etapa 2): informe o diâmetro da mesa, de 100 a 800 mm. Imprima em 100%, confira a barra de 100 mm com a régua, recorte, emende na ordem dos números e cole em volta da mesa, com os números para baixo e o alto da fita na altura do tampo.
2. **Novo Scan**, **Detectar** e escolha o Kinect.
3. Câmera nivelada, mesa vazia no lugar, e capture o fundo. Não mexa mais na câmera.
4. Coloque a peça, inicie e gire a mesa. O scan para sozinho quando a volta se completa.
5. Confira o modelo: arraste para girar, use a roda do mouse para aproximar.

Com a fita, o programa mede o ângulo em cada quadro: serve para qualquer peça e para giro irregular. Sem ela, o giro tem de ser constante e a peça não pode ser igual de todos os lados. Detalhes em [docs/assistente_scan.md](docs/assistente_scan.md).

Botões do resultado:

- **Recalcular scan gravado:** refaz o modelo a partir de `capturas/`, sem o Kinect. O resultado anterior vai para `anterior-<data>`.
- **Juntar com outra posição:** une dois scans da mesma peça, por exemplo em pé e deitada, para cobrir a base.
- **Abrir no MultiCAD:** abre o `modelo.mcad`, com a versão leve da malha importada.

## Sensores

- Kinect 360: SDK da Microsoft (`Kinect10.dll`) ou libfreenect. As bibliotecas da libfreenect podem ser indicadas em `MULTISCAN3D_FREENECT_LIB` e `MULTISCAN3D_FREENECT_SYNC_LIB`.
- Kinect One: SDK 2.0 (`Kinect20.dll`).

O programa não instala driver.

## Arquivos de cada scan

`projeto.mscan`, `fundo.rgbd`, `capturas/`, `calibracao.json`, `perfis.csv`, `scan.log` e `resultado.json`; `modelo.stl` (mm), `modelo-leve.stl` (menos triângulos), `modelo.mcad`, `modelo.ply` (cor por vértice), `modelo.obj` com `modelo.mtl` e `textura.bmp`, e `pontos.ply`. Kinect One grava também `lente.json`. Face sem cor medida fica cinza.

## Linha de comando

```
multiscan3d --file <pasta>/projeto.mscan
multiscan3d --recalc <pasta>
multiscan3d --join <scan A> <scan B> <pasta nova>
```

## Limites

Tudo foi testado com um Kinect **simulado**: veja [docs/testes.md](docs/testes.md). Falta a prova com o Kinect, a fita impressa e uma peça medida com paquímetro. Os valores são estimativas, não medição certificada. O que a câmera não vê, como a base e o fundo de furos, é suposto. Confira o modelo antes de fabricar.
