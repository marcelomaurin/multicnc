# LaserArt

Editor de arte para laser da suite MultiCNC: logos, textos, vetores e imagens
para gravacao e corte. O fluxo segue o LightBurn (area de trabalho,
ferramentas, paleta de camadas, Cuts/Layers) e a tabela de camadas do RDWorks.

## Manual do usuário - versão 0.02.1

[Manual ilustrado em português (PDF)](../docs/Manuals/Manual_do_Usuario_LaserArt_0.02.1_PT-BR.pdf) · [Catálogo das 16 capturas atuais](../imgs/manual_laserart_0_02_1/README.md)

30 páginas, 28 capítulos de uso e 19 figuras, com procedimentos, parâmetros, exercício guiado e atalhos. Referência: LaserArt **0.02.1**, versão do arquivo Windows **0.2.0.1**, edição de 12/10/2026.

![Prévia com Linha, Preencher e Imagem no LaserArt 0.02.1](../imgs/manual_laserart_0_02_1/12_previa.png)

### Atualização 0.02.1

A geração de preenchimento trata a aproximação ao primeiro segmento sem usar coordenadas sentinela extremas. O teste de regressão mantém as exceções de overflow habilitadas e verifica a aproximação com G0 e potência zero. Validação Windows: 29 verificações de saída, matriz de material e configuração de mesa aprovadas.

As três capturas abaixo são registros de 10/10/2026. As telas atuais e os recortes usados no manual estão no catálogo acima.

## Capturas da interface

![Composição vetorial de exemplo na mesa de 130 × 130 mm](../imgs/Laserart01.png)

![Texto selecionado e edição dos parâmetros da camada](../imgs/Laserart02.png)

![Mesa: equipamento laser salvo no MultiCNC](../imgs/Laserart03.png)

## Responsabilidades
- importar SVG (camada por cor) e imagens (BMP/PNG/JPG)
- criar texto (qualquer fonte), retangulo, elipse, poligono e linha
- 30 camadas com modo Linha, Preencher ou Imagem
- filtros de imagem (Jarvis, Stucki, Atkinson, Floyd-Steinberg, meio-tom, tons de cinza, limiar, esbocos e linhas) e vetorizacao
- teste de material (matriz potencia x velocidade) e biblioteca de materiais
- previa do trabalho com tempo estimado
- gerar G-code GRBL (M4/M3) e enviar ao MultiCNC

O LaserArt prepara o trabalho. O MultiCNC controla a maquina.

## Mesa e equipamentos do MultiCNC

No botão **Mesa**, o combobox **Laser salvo no MultiCNC** lista os equipamentos
do tipo laser cadastrados em AppData/Maurinsoft/MultiCNC/multicnc.json,
incluindo CUSTOM. Selecione o nome e clique em **Aplicar**: a mesa do desenho
recebe a área X/Y salva e a visualização se ajusta ao novo tamanho.
As dimensões passam a fazer parte do projeto LaserArt e podem ser desfeitas.

A opção **Ajuste manual** continua disponível. O S máximo ($30) é mantido e
editável: ele não é inferido da potência em watts nem do nome do equipamento.
Cadastros sem área válida não aparecem; cadastro ausente ou inválido permite
continuar com o ajuste manual.

## Recursos acrescentados depois do manual 0.02.1
- **Filtros da imagem** (aba do objeto, *Filtro da imagem*): Stucki, Atkinson e *Esboço com hachuras*
  se juntam aos que já existiam, e cada filtro mostra para que serve. **Salvar imagem com filtro...**
  grava em PNG ou BMP o que o laser vai gravar, com um pixel por linha de gravação.
- **Caixa com encaixes...** (barra superior): gera as faces de uma caixa com dentes nas
  arestas a partir das medidas (internas ou externas), da espessura do material e do kerf, com
  ou sem tampa (6 ou 5 faces). Os dentes são alargados pelo kerf para o encaixe ficar justo.
- **Pontes no corte:** no editor da camada (modo Linha), *Pontes no corte (mm, 0 = sem)* e
  *Uma ponte a cada (mm)* deixam trechos sem laser que seguram a peça na chapa.
- **Estimar potência pelo laser...:** sugere potência e velocidade pela potência do laser, o
  material e a espessura; **Aplicar na camada selecionada** copia os valores para a camada.
  Confirme com o **Teste de material** antes do trabalho real.
- Exercícios com arquivos prontos: [`models/laserart`](../models/laserart/README.md).

## Seguranca
Potencia e velocidade nao sao universais. Camadas novas comecam zeradas e o
G-code so e gerado com camadas calibradas para a maquina e o material. O
LaserArt nao abre porta serial e nao liga o laser.

## Estrutura
- `src/core/`: modelo (.lart), geometria, imagem, importador SVG, gerador de G-code, materiais e teste de material.
- `src/ui/`: editor (canvas) e widgets (lista de camadas, origem, paleta).
- `src/app/`: tela principal, Teste de material e `laserart.lpi`.
- `tests/`: `test_laserart_output` e `test_calibration_matrix`.
- `docs/`: `LASERART_PLANO.md` (estado e proximos passos) e `AI_GUIDE.md`.

## Compilar
Abrir `src/app/laserart.lpi` no Lazarus. Depende dos módulos da suíte: cadastro em src/core,
`multisuite/src/core` e `src/shared` (nao usa o pacote CHATGPT).
