# LaserArt - nova versao (estado em 06/10/2026)

Pasta propria na raiz: `laserart/` (antes ficava dentro de `laserpcb/`).
Nao depende mais do LaserPCB.

O LaserArt e o editor de arte para laser da suite. O fluxo segue o
**LightBurn** (area de trabalho, ferramentas, paleta, Cuts/Layers, painel
Laser) e a tabela de camadas do **RDWorks** (cor, modo, velocidade,
potencia, saida, setas de ordem), com o visual da suite
(`multisuite/src/core/multisuite_controls.pas` e `multisuite_icons.pas`).

## Regras do projeto

- O LaserArt **prepara** o trabalho. Ele **nao** abre porta serial e nao
  controla a maquina. Execucao, Frame fisico, Home e Start ficam no MultiCNC.
- Camadas novas comecam com velocidade e potencia **zeradas**. O G-code so e
  gerado com camadas calibradas; a camada sem calibracao aparece em vermelho
  ("calibrar") e o erro cita a camada.
- O LaserArt nunca liga o laser automaticamente.
- A biblioteca de materiais comeca vazia.

## Arquivos

| Arquivo | Conteudo |
|---|---|
| `src/core/laserart_model.pas` | Camadas (30, paleta LightBurn), objetos, documento, arquivo `.lart` (JSON) |
| `src/core/laserart_geom.pas` | Contornos no mundo, caixas, preenchimento par-impar, Douglas-Peucker, ordenacao de caminhos, selecao |
| `src/core/laserart_imaging.pas` | Imagem em cinza, brilho/contraste/inverter, dithering (limiar, Floyd, Jarvis, tons de cinza), texto -> contornos, vetorizar imagem |
| `src/core/laserart_svgimport.pas` | Importador SVG: unidades/viewBox, transform, line/rect/circle/ellipse/polyline/polygon/path (inclui arco A), cor -> camada |
| `src/core/laserart_output.pas` | `BuildJob` + `JobToGCode`: Linha, Preencher, Imagem; passadas; ar M8/M9; M4 (ou M3); Iniciar de (absoluto, origem do usuario, zero da peca); tempo estimado; limite de 200 MB do MultiCNC |
| `src/core/laserart_materials.pas` | Biblioteca de materiais (JSON em `GetAppConfigDir`), aplicar/salvar camada |
| `src/ui/laserart_editor.pas` | Canvas: reguas, grade, zoom/pan, selecao com alcas, ferramentas, previa do trabalho |
| `src/ui/laserart_widgets.pas` | Lista de camadas (com rolagem), seletor de origem 3x3, paleta |
| `src/app/laserart_main.pas` | Tela principal (barra, propriedades, abas Cortes/Camadas, Objeto, Materiais, painel Saida, paleta, status, desfazer/refazer) |
| `src/core/laserart_calibration.pas` | Matriz do teste de material e G-code proprio (cabecalho `; LaserArt`) |
| `src/app/laserart_calibrationform.pas` | Teste de material com previa da matriz |
| `tests/test_laserart_output.lpr/.lpi` | 29 verificacoes; registrado na Central de testes |
| `tests/test_calibration_matrix.lpr/.lpi` | Matriz do teste de material e G-code |

## Integracao com o MultiCNC

- **Enviar ao MultiCNC** grava o G-code ao lado do `.lart` (ou em
  `Documentos\MultiSuite Projects\LaserArt\`). Depois abre o MultiCNC com
  `--project/--file`.
- O MultiCNC (`src/app/multicnc.lpr` + `TMainForm.OpenProgramFile`) abre o
  arquivo recebido. Se o cabecalho tiver `; LaserArt`, ele seleciona
  **CNC Laser**, coloca Pass count = 1 e desliga o override de velocidade:
  potencia (S) e passadas ja vem no arquivo. Nada e enviado a maquina sem o
  usuario conectar e dar Start.

## Verificado

- Linux/GTK2 (Xvfb):
  - importacao SVG com camadas por cor, calibracao de camadas;
  - retangulo e texto, previa com tempo e area;
  - imagem com Floyd x tons de cinza, Teste de material.
- Windows x64 (Wine):
  - `laserart.exe` abre um SVG por parametro;
  - `multicnc.exe --file x.nc` com G-code do LaserArt abre em CNC Laser,
    Pass count 1 e override desligado.
- Testes: `test_laserart_output` OK (27) e `test_calibration_matrix` OK.

## Atualização 0.02.1 - Windows, 12/10/2026

- Preenchimento: primeiro segmento aproximado com G0 sem calcular distância para um ponto sentinela extremo; correção de overflow confirmada com exceções habilitadas.
- `test_laserart_output`: 29 verificações aprovadas, incluindo regressão de preenchimento, aproximação com laser desligado, passadas e ar comprimido.
- `test_calibration_matrix` e `test_bed_equipment`: aprovados.
- Executável Windows: produto 0.02.1 / arquivo 0.2.0.1; compilação e abertura de projeto de demonstração verificadas.
- [Manual de uso em português](../../docs/Manuals/Manual_do_Usuario_LaserArt_0.02.1_PT-BR.pdf): 30 páginas, 19 figuras e marcadores.
- [16 capturas atuais](../../imgs/manual_laserart_0_02_1/README.md), incluindo a prévia conjunta de Linha, Preencher e Imagem.

## Falta / ideias

Tarefas detalhadas: [tarefas/README.md](tarefas/README.md) (27/12/2026).

- Teste fim a fim na maquina real (ou no SimuCNC em modo laser via TCP):
  LaserArt -> Enviar ao MultiCNC -> conectar -> Start.
- Imagem ignora rotacao (o app avisa). Pode ser implementado reamostrando
  a imagem girada.
- Ferramentas futuras: offset de contorno, solda/booleanas, texto em curva,
  array/grade de copias, kerf.
- Apagar a copia antiga dentro de `laserpcb/` (lista em `docs/PENDENCIAS.md`).

## Como compilar

- Lazarus: abrir `laserart/src/app/laserart.lpi` e compilar. O projeto nao
  depende do pacote CHATGPT.
- Os caminhos incluem `../../../multisuite/src/core` e `../../../src/shared`.
