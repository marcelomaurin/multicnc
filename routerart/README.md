# RouterArt — Editor CAM para CNC Router em Madeira

O **RouterArt** é o módulo da suíte **MultiSuite / MultiCNC** dedicado ao projeto e preparação de **arte e relevo** para **CNC Router**, inspirado no **Vectric VCarve/Aspire**, **ArtCAM** e **Carveco**. Ele reutiliza diretamente o editor vetorial do **LaserArt** (`laserart/src/`) e o motor CAM, de simulação e de G-code do **MakeRouter** (`makerouter/src/`), sem abrir porta serial nem movimentar a máquina física.

## Fluxo de Trabalho na Suíte (`RouterArt -> MakeRouter -> MultiCNC`)

A suíte separa a **arte** da **estratégia de usinagem por madeira**:

1. **RouterArt (Arte e Desenho):** cria o desenho vetorial, textos, camadas e mapa de relevo (`.rart`), independente da madeira. A mesma arte pode ser reutilizada para madeiras diferentes.
2. **MakeRouter (Peça, Desbaste e Rotas):** importa a arte `.rart`, define a madeira/material, as fresas e os parâmetros de desbaste e acabamento, e calcula as rotas/percursos e o G-code (`.nc`).
3. **MultiCNC (Execução):** recebe o G-code `.nc` pronto e apenas executa na máquina física.

*(O RouterArt também permite validar e gerar `.nc` diretamente na etapa 6 quando o projeto já está fechado em uma única ferramenta.)*

## Recursos e Fluxo de Trabalho (6 Etapas)

1. **Material:** largura, altura, espessura da madeira, tipo visual, ponto de zero (`DatumXY` e `DatumZ`, com `Z = 0` no topo e cortes negativos por padrão) e `SafeZ`.
2. **Desenho:** `TLAEditor` com retângulo, elipse, polígono, estrela, linha, caneta com pressão, texto e imagem; importação de SVG, DXF, PNG e JPG; camadas (0..29), alinhamento, desfazer e refazer.
3. **Relevo:** transformação de imagem em mapa de alturas (`TRAHeightMap`, `routeart_relief.pas`) e componentes de relevo a partir de figuras e textos. O relevo vem do claro e escuro da imagem; uma foto comum não tem profundidade real. Desenhos em tons de cinza feitos como mapa de alturas dão o melhor resultado.
4. **Percursos:** perfil com pontes, bolsão com ilhas, furação, gravação, V-Carve (`MRGenerateAll`) e desbaste/acabamento de relevo 3D (`tpRelief`, `routeart_reliefcam.pas`).
5. **Simular:** simulação em software por mapa de alturas com `TMRStock`.
6. **Saída:** geração de G-code GRBL via `MRBuildPrograms(..., 'RouterArt')` (cabeçalho `; RouterArt -> MultiCNC (CNC Router)` + contrato `; MS-...`, validado por `SuiteCheckGCode`), gravação em `.nc` (um arquivo por ferramenta) e abertura no MultiCNC (`--file`).

## Documentação

- [Plano Técnico do Projeto](docs/ROUTERART_PLANO.md)
- [Guia para IA](docs/AI_GUIDE.md)
- [Atividades Oficiais (aponta para AGENTS.md)](docs/ATIVIDADES.md)
