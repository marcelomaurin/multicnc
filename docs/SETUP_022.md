# Setup 022 — MultiSuite 0.22

Edição de **19/12/2026**, para **Windows x64**.

O instalador sai na página de versões do GitHub (etiqueta `v0.22`), gerado pela compilação
automática "Windows Installer" a partir deste commit, com o arquivo `SHA256SUMS` ao lado.

## MultiCNC — impressoras de resina

- **Envio pela rede (Wi-Fi)** para Creality HALOT (R6, ONE PLUS, SKY, MAGE, MAGE PRO), Elegoo
  Saturn 4 Ultra e Prusa SL1S, com teste de conexão, busca na rede (Elegoo), andamento do envio
  e opção de iniciar a impressão. IP, senha e tipo de conexão ficam salvos no equipamento.
- **Arquivo nativo da HALOT (.cxdlpv4)** gravado direto do pacote do MultiSlicer, sem o
  HALOT BOX: *Export printer file*, cópia já convertida para o pendrive e conversão automática
  antes do envio por Wi-Fi.
- Ainda não impresso numa impressora real: na primeira vez, envie uma peça pequena e confira
  na tela a prévia, o número de camadas e os tempos. Detalhes em
  [IMPRESSORAS_RESINA.md](IMPRESSORAS_RESINA.md).

## MultiCAD

- **Importação de outros CADs**: STEP, IGES e BREP (OpenCascade) e malhas STL, OBJ, PLY, OFF e
  3MF; **DXF em esboço** (linhas, arcos, círculos, polilinhas, elipses, splines e blocos, em mm
  ou polegadas). Arquivos de SolidWorks, Inventor, CATIA, Creo/NX, Parasolid e DWG: exporte
  STEP ou DXF no programa de origem.
- **Esboço**: filete de canto, polígono, rasgo, estender, elipse, spline, deslocar, espelhar e
  converter entidades.
- **Recursos**: sólido por seções (loft), nervura, inclinação (ângulo de saída) em faces,
  eixo de referência.
- **Desenho 2D**: folha A4/A3 com vistas frontal, superior, lateral (1º diedro, ABNT) e
  isométrica, cotas gerais e carimbo, em SVG ou DXF.
- **Avaliar**: momentos de inércia nas propriedades de massa e janela Equações e variáveis.
- Removido o resolvedor de restrições duplicado.
- Ponte `mcad_occt.dll` recompilada (OpenCascade 7.6.3) com IGES, BREP e inclinação.

Limitações: no desenho 2D as linhas ocultas saem cheias e não há cotas de detalhe nem PDF; o
loft usa só o contorno externo e não tem corte; elipse e spline são cadeias de retas.

## Rastreabilidade

- Compilação automática "Windows Installer" no GitHub (Lazarus/FPC e Inno Setup em
  `windows-latest`): **133 testes de console aprovados, nenhuma falha**, na compilação feita a
  partir do commit `aa7b606` (mesmo código desta versão, sem estas notas).
- Não inclui ensaio de instalação em outra máquina.
