# Setup 021 — MultiSuite 0.21

Edição de **11/12/2026**, para **Windows x64**.

[Instalador](../setup/setup_multcnc_0.21.exe) · [Cópia em bin](../bin/setup_multcnc_0.21.exe) · [SHA-256](../setup/SHA256SUMS)

## MakeRouter — V-Carve e importação de desenhos

- **V-Carve**: gravação em V com profundidade variável pela largura do traço.
  Opcionalmente, um **bolsão de limpeza** com fresa reta tira o fundo plano antes.
- **Importar DXF / SVG**: linhas, arcos, círculos, elipses, polilinhas, splines e
  caminhos SVG viram formas do projeto, com unidade e escala corrigidas.

## Instalador — CalculiX como add-in de terceiros

- O instalador não pede mais um manifesto JSON. O CalculiX 2.23 fica no grupo
  **Runtime de terceiros** e é baixado e instalado automaticamente, conferido por
  SHA-256 e por um cálculo de teste.
- O CalculiX **não faz parte do desenvolvimento do MultiSuite**: é um complemento
  (add-in) de terceiros, licenciado pela GNU GPL v2. O assistente mostra os termos
  e as licenças (GPL v2 e MinGW) e só segue com o aceite. Os textos ficam em
  `licenses\CalculiX` na pasta de instalação.
- Sem rede, a instalação da suíte termina normalmente; o MultiPhysics informa que o
  CalculiX não está instalado.

## Demais aplicativos

O pacote inclui os 14 aplicativos da suíte, a ponte OpenCascade, documentação offline
e os modelos distribuídos na versão anterior.

## Rastreabilidade

- [Manifesto de compilação](../setup/build-manifest-021.json): commit das fontes,
  arquitetura e hashes dos arquivos distribuídos.
- [Relatório de testes de console](../setup/qa-tests-021.json).
- **Árvore não limpa** (`source_dirty: true`): o build partiu do commit `7df78d1` com
  a correção da página de termos (commit `14870de`) e com alterações ainda não
  commitadas no MultiCAD, MultiCAM e MultiSuite. Os binários incluem essas alterações.
- Não inclui ensaio de instalação em outra máquina.

## Resultado da geração

- Os 14 aplicativos foram recompilados para Windows x64 com Lazarus/FPC nativos.
- **126 testes de console aprovados, nenhuma falha.**
- A instalação do CalculiX 2.23 foi testada à parte: download, SHA-256, extração e
  cálculo de teste aprovados.
- Instalador gerado com Inno Setup.

SHA-256 do instalador:

```text
c42a1ecf632ea9fbb6bcaaa7eb8237da0f5c69093d11c6199bb7590a64270eba  setup_multcnc_0.21.exe
```
