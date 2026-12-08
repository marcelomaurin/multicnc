# Setup 020 — MultiSuite 0.20

Edição de **08/12/2026**, para **Windows x64**.

[Instalador](../setup/setup_multcnc_0.20.exe) · [Cópia em bin](../bin/setup_multcnc_0.20.exe) · [SHA-256](../setup/SHA256SUMS)

## MultiCAD 0.0.9.1 — varredura

- **Ressalto/Base varrido** e **Corte varrido** (aba Operações e menu Inserir): um
  perfil fechado percorre um caminho de linhas e arcos, como no SolidWorks. Serve para
  cotovelos, tubos curvados, alças e canais.
- O perfil pode vir de um esboço (dois círculos concêntricos viram um tubo) ou do
  **Perfil circular**, só com o diâmetro e o diâmetro interno (0 = maciço).
- O perfil gira com o caminho; as quinas entre linhas viram juntas em esquadria.
  A operação avisa quando o perfil é maior que o raio de uma curva do caminho ou
  quando uma quina é fechada demais.
- Exemplo: [`multicad/examples/cotovelo.mcad`](../multicad/examples/cotovelo.mcad),
  cotovelo de tubo 20 × 16 mm.
- Limites: caminho aberto num único esboço plano; sem curvas-guia nem torção; no
  STEP a varredura sai como sólido facetado.

## Demais aplicativos

- **MultiPhysics 0.2.2**: escoamento externo 3D (CFD) e gráficos de resultado.
- Impressoras 3D de resina (MSLA) no MultiSlicer 0.1.0.2 e no MultiCNC 0.1.0.8,
  como no [Setup 019](SETUP_019.md).

O pacote inclui os 14 aplicativos da suíte, a ponte OpenCascade, documentação offline
e os modelos distribuídos na versão anterior.

## Rastreabilidade

- [Manifesto de compilação](../setup/build-manifest-020.json): commit das fontes,
  arquitetura e hashes dos arquivos distribuídos.
- [Relatório de testes de console](../setup/qa-tests-020.json).
- Não inclui ensaio de instalação em outra máquina.

## Resultado da geração

- Os 14 aplicativos foram recompilados para Windows x64 com Lazarus/FPC nativos.
- **125 testes de console aprovados, nenhuma falha**, incluindo o teste de volume da
  varredura no `test_multicad`.
- Fontes registradas no commit `c11bacf`, com árvore limpa no manifesto.
- Instalador gerado com Inno Setup.

SHA-256 do instalador:

```text
428edace576a646ca121235cb08c9f40136ac6d5eaf65810002a7f903d7a648e  setup_multcnc_0.20.exe
```
