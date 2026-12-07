# Impressoras 3D de resina (MSLA)

Implementação: 07/12/2026. Catálogo em `src/shared/multisuite_resin_catalog.pas`, usado pelo
MultiSlicer (fatiamento) e pelo MultiCNC (cadastro e conferência do trabalho).

## Fluxo

1. **MultiCNC → Config**: tipo de máquina **Resin 3D Printer (MSLA)**, marca e modelo. Salve o
   equipamento. A resina não usa porta serial: o cadastro aceita o equipamento sem porta.
2. **MultiSlicer**: escolha o equipamento no topo (ou abra a etapa **8 Resina (MSLA)**). A mesa
   da vista passa a ser a tela LCD da impressora. Posicione a peça na etapa Modelo e ajuste a
   resina, a exposição, a elevação, a suavização e as hastes na etapa 8.
   - **Camadas** (rodapé) ou **Ver camadas**: prévia de cada camada como a tela vai acender.
   - **Gerar ZIP**: grava o pacote numa thread, com progresso e cancelamento.
   - **Abrir no MultiCNC**: entrega o pacote ao MultiCNC.
3. **MultiCNC**: abre o `.zip`, confere com a impressora (resolução da tela, curso Z, faixa de
   camada, número de imagens, exposição e espelhamento) e **copia para o pendrive**.
4. Se a impressora não ler o ZIP, abra-o no software do fabricante (HALOT BOX, CHITUBOX,
   Photon Workshop) ou no [UVtools](https://github.com/sn4k3/UVtools) (*File > Convert to*) e
   exporte o formato nativo da coluna "Arquivo" abaixo.

## Pacote ZIP

| Arquivo | Conteúdo |
|---|---|
| `1.png` … `N.png` | camada em tons de cinza, 8 bits, do tamanho da tela (linha 0 = fundo da mesa, Y máximo) |
| `preview.png` | vista de cima da peça |
| `run.gcode` | cabeçalho `;chave:valor` no padrão CHITUBOX/UVtools e, por camada, `M6054 "N.png"` (mostra a imagem), elevação `G0 Z`, espera `G4 P`, luz `M106 S255`/`M106 S0` |

Tempos em segundos no cabeçalho e em milissegundos no `G4`; velocidades em mm/min.

## Fatiamento (`multislicer/src/core/multislicer_resin.pas`)

- Corte da malha no meio de cada camada e rasterização com enrolamento diferente de zero
  (peças sobrepostas se somam), suavização por subamostragem 1/2/4/8.
- Hastes automáticas: grade sob as faces voltadas para baixo até o ângulo escolhido e no ponto
  mais baixo da peça; nascem na jangada ou sobre a própria peça (raio vertical). Ponta cônica,
  corpo cilíndrico e pé mais largo junto à jangada.
- Estimativas: tempo por camada (exposição + espera + subida + descida), volume, massa e custo.

Limitações: sem esvaziamento (hollow) nem furos de drenagem; ilhas menores que o espaçamento
da grade podem ficar sem haste (confira a prévia); o formato nativo (`.cxdlp`, `.ctb`, `.goo`,
`.pwmb`…) não é gravado diretamente: a especificação binária do `.cxdlp` obtida não confirma
ordem de bytes nem codificação dos textos, e gravar um binário não validado na impressora real
não é seguro.

## Catálogo

Exposição e elevação são **pontos de partida para resina padrão**: calibre cada resina com um
teste de exposição antes de uma impressão longa. A resina escolhida multiplica a exposição.

| Marca / modelo | Tela (px) | Pixel (µm) | Área X × Y × Z (mm) | Arquivo | Conferência |
|---|---|---:|---|---|---|
| Creality HALOT-R6 | 2560 × 1620 | 51 | 130,56 × 82,62 × 160 | .cxdlp | revendas ([filament2print](https://filament2print.com/en/resin-lcddlpsla/2850-creality-halot-r6-lcd-3d-printer.html), printer-hub, Micro Center); página do fabricante fora do ar |
| Creality HALOT-ONE (CL-60) | 2560 × 1620 | 50 | 128 × 81 × 160 | .cxdlp | tabela de máquinas do UVtools |
| Creality HALOT-ONE PLUS (CL-79) | 4320 × 2560 | 40 | 172,8 × 102,4 × 160 | .cxdlp | tabela de máquinas do UVtools |
| Creality HALOT-SKY (CL-89) | 3840 × 2400 | 50 | 192 × 120 × 200 | .cxdlp | tabela de máquinas do UVtools |
| Creality HALOT-MAGE (CL-103L) | 7680 × 4320 | 29,7 | 228,1 × 128,3 × 230 | .cxdlp | tabela de máquinas do UVtools (tela espelhada) |
| Creality HALOT-MAGE PRO (CL-103) | 7680 × 4320 | 29,7 | 228,1 × 128,3 × 230 | .cxdlp | tabela de máquinas do UVtools (tela espelhada) |
| Creality LD-002H | 2560 × 1620 | 51 | 130,56 × 82,62 × 160 | .ctb | tabela de máquinas do UVtools |
| Elegoo Mars 3 | 4098 × 2560 | 35 | 143,43 × 89,6 × 175 | .ctb | a conferir na ficha do fabricante |
| Elegoo Mars 4 9K | 8520 × 4320 | 18 | 153,36 × 77,76 × 175 | .goo | a conferir na ficha do fabricante |
| Elegoo Saturn 2 | 7680 × 4320 | 28,5 | 218,88 × 123,12 × 250 | .ctb | a conferir na ficha do fabricante |
| Elegoo Saturn 3 | 11520 × 5120 | 19 × 24 | 218,88 × 122,88 × 250 | .goo | a conferir na ficha do fabricante |
| Elegoo Saturn 4 Ultra | 11520 × 5120 | 19 × 24 | 218,88 × 122,88 × 220 | .goo | a conferir na ficha do fabricante |
| Anycubic Photon Mono 2 | 4096 × 2560 | 35 | 143,36 × 89,6 × 165 | .pwma | a conferir na ficha do fabricante |
| Anycubic Photon Mono X 6K | 5760 × 3600 | 34 | 195,84 × 122,4 × 245 | .pwmb | a conferir na ficha do fabricante |
| Anycubic Photon Mono M5s | 11520 × 5120 | 19 × 24 | 218,88 × 122,88 × 200 | .pm5s | a conferir na ficha do fabricante |
| Phrozen Sonic Mini 8K | 7500 × 3240 | 22 | 165 × 71,28 × 180 | .ctb | a conferir na ficha do fabricante |
| Phrozen Sonic Mighty 8K | 7680 × 4320 | 28,5 | 218,88 × 123,12 × 235 | .ctb | a conferir na ficha do fabricante |
| Prusa SL1S SPEED | 2560 × 1620 | 49,6 | 127 × 80 × 150 | .sl1s | a conferir na ficha do fabricante |

"A conferir": valores de referência conhecidos para o modelo, ainda não comparados com a ficha
oficial nesta pesquisa. A resolução da tela é o dado crítico: o MultiCNC recusa o pacote quando
ela não bate com a impressora cadastrada.

## Testes

- `multislicer/tests/test_resin.lpr`: catálogo, área e posição da camada, suavização, união de
  peças, hastes e jangada, tempo, volume, pacote ZIP e PNG.
- `tests/test_resin_job.lpr`: cadastro sem porta, leitura do pacote da HALOT-R6, recusa na
  Saturn 3, curso Z, número de imagens, cópia para o pendrive.
- `multislicer/tests/test_slicer_app.lpr`: equipamento de resina do MultiCNC abre a etapa 8, a
  tela vira a mesa, exporta o ZIP com hastes e volta à mesa FDM.
