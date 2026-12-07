# Setup 019 — MultiSuite 0.19

Edição de **07/12/2026**, para **Windows x64**.

[Instalador](../setup/setup_multcnc_0.19.exe) · [Cópia em bin](../bin/setup_multcnc_0.19.exe) · [SHA-256](../setup/SHA256SUMS)

## Impressoras 3D de resina (MSLA)

- Catálogo de 18 impressoras de resina, com a **Creality HALOT-R6** (tela 6,08" 2K,
  2560 × 1620 px, 130,56 × 82,62 × 160 mm) e os modelos mais comuns de Creality,
  Elegoo, Anycubic, Phrozen e Prusa, além de 6 tipos de resina.
- **MultiSlicer 0.1.0.2**: etapa **8 Resina (MSLA)**. A tela LCD vira a mesa; exposição,
  camadas de base, elevação, suavização (1/2/4/8x), hastes e jangada automáticas;
  prévia de cada camada; estimativa de tempo, volume e custo; pacote ZIP com as
  camadas PNG e o `run.gcode`, gerado em segundo plano.
- **MultiCNC 0.1.0.8**: tipo **Resin 3D Printer (MSLA)**, cadastrado sem porta serial.
  Abre o pacote, confere resolução da tela, curso Z, faixa de camada, imagens e
  exposição, e copia para o pendrive.
- O formato nativo (`.cxdlp` da HALOT, `.ctb`, `.goo`, `.pwmb`…) sai do HALOT BOX, do
  CHITUBOX ou do UVtools a partir do ZIP. Exposições são pontos de partida: calibre
  cada resina. [Guia e catálogo](IMPRESSORAS_RESINA.md).

## Demais aplicativos

- **MultiCAD**: modelar peça por IA (Meshy ou Tripo, por texto ou imagem), com
  controle de compatibilidade e diagnóstico no log. [Guia do MultiCAD](../multicad/README.md).
- **MultiPhysics 0.2.1**: importação STL, histórico desfazer/refazer, documentos
  `.mphys` e gerenciador CalculiX verificado. [Entrega 0.2.1](../multiphysics/docs/ENTREGA_0.2.1.md).
- **Atualizador Windows** pelas GitHub Releases. [Detalhes](AUTO_UPDATE_WINDOWS.md).

O pacote inclui os 14 aplicativos da suíte, a ponte OpenCascade, documentação offline
e os modelos distribuídos na versão anterior.

## Rastreabilidade

- [Manifesto de compilação](../setup/build-manifest-019.json): commit das fontes,
  arquitetura e hashes dos arquivos distribuídos.
- [Relatório de testes de console](../setup/qa-tests-019.json).
- Não inclui ensaio com impressora de resina real nem instalação em outra máquina.

## Resultado da geração

- Os 14 aplicativos foram recompilados para Windows x64 com Lazarus/FPC nativos.
- **124 testes de console aprovados, nenhuma falha**, incluindo `test_resin` e
  `test_resin_job`; 1 teste de integração TCP depende de servidor SimuCNC e não foi
  executado nesta geração.
- Fontes registradas no commit `01e076250e05dfb15729eca35e2b211ad63428f3`, com árvore limpa no manifesto.
- A página do manifesto do CalculiX só aparece quando a tarefa "Baixar e instalar CalculiX" está marcada.
- Instalador gerado com Inno Setup; não inclui ensaio de instalação em outra máquina.

SHA-256 do instalador:

```text
5fc467df7375130a8751c5b4a6fe0f92928ea74ab6ce4bad0b462d032029929b  setup_multcnc_0.19.exe
```
