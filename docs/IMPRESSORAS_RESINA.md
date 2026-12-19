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
4. **Creality HALOT**: o MultiCNC converte o ZIP direto no `.cxdlpv4` da impressora (veja
   "Arquivo nativo da HALOT" abaixo): **Export printer file...** grava o arquivo, **Copy to USB
   drive...** já grava convertido no pendrive e **Send over Wi-Fi...** converte e envia.
   Demais marcas: abra o ZIP no software do fabricante (CHITUBOX, Photon Workshop, PrusaSlicer)
   ou no [UVtools](https://github.com/sn4k3/UVtools) (*File > Convert to*) e exporte o formato
   nativo da coluna "Arquivo" abaixo.
5. **Impressora com Wi-Fi**: em vez do pendrive, use **Send over Wi-Fi...** na aba Config
   (veja "Envio pela rede" abaixo).

## Arquivo nativo da HALOT (.cxdlpv4)

Implementação: 19/12/2026, em `src/shared/multisuite_cxdlp.pas` (gravador) e
`src/core/multicnc_resin_export.pas` (ZIP do MultiSlicer → `.cxdlpv4`).

- É o formato que o HALOT BOX e o CHITUBOX exportam hoje para as HALOT (marca `CXSW3DV2`,
  versão 4). O gravador é um porte do gravador do
  [ResinDeck](https://github.com/alexandre-pansan/ResinDeck) (MIT), que reproduz byte a byte
  27 arquivos reais do HALOT BOX e do CHITUBOX; a descrição do formato vem do UVtools.
- Grava: nome da impressora (código do modelo: `HALOT-R6`, `CL-79`, `CL-89`, `CL-103L`,
  `CL-103`), resolução, mesa, altura de camada, camadas de base, exposições, espera com luz
  apagada, elevação e velocidades (de base e normais), PWM da luz, volume, massa e custo,
  prévia 120×120 e 300×300 (do `preview.png`), cada camada em RLE de 7 bits com os tons de
  cinza da suavização, e o CRC do rodapé.
- O pacote é conferido com a impressora antes (resolução, curso Z, número de imagens).
- O arquivo é gravado num temporário e só depois renomeado, para não deixar um arquivo pela
  metade no pendrive.

Conferência: `tests/test_resin_export.lpr` fatia uma peça no MultiSlicer, converte para
HALOT-R6 e HALOT-MAGE PRO e decodifica cada camada de volta (igual às imagens do pacote);
`tests/verify_cxdlpv4.py` é um leitor independente, em Python, que confere estrutura,
endereços, prévias, tabela de camadas, RLE e CRC.

Limitações:

- **Ainda não impresso numa HALOT real.** Na primeira vez, imprima uma peça pequena e
  confira na tela da impressora a prévia, o número de camadas e os tempos antes de começar.
- HALOT-ONE (CL-60): o UVtools descreve a tela dela em pé (1620 × 2560); o catálogo está
  deitado (2560 × 1620). Se a impressora recusar o arquivo por resolução, avise.
- HALOT com firmware antigo que só lê `.cxdlp` (versão 2/3) não está coberta.
- Elegoo `.goo`/`.ctb`, Anycubic, Phrozen e Prusa `.sl1s` continuam pelo software do fabricante.

## Envio pela rede (Wi-Fi)

Implementação: 19/12/2026, em `src/core/multicnc_resin_net.pas`. Muitas impressoras de resina
não têm cabo USB para o computador: o arquivo chega pelo pendrive ou pela rede Wi-Fi.

Na aba **Config** do MultiCNC, no quadro da impressora de resina:

- **Connection**: *Automatic (from the catalog)* usa a coluna "Envio" do catálogo; dá para
  escolher outra (por exemplo, um modelo novo da mesma família).
- **Printer IP**: o endereço mostrado na tela da impressora (menu Rede/Wi-Fi). Aceita `ip:porta`.
- **Network password** (HALOT): a senha de rede da tela da impressora, de 1 a 8 caracteres.
  **API key or password** (PrusaLink): a chave da API, ou a senha com o usuário em
  *User (Digest)*.
- **Test connection**: confere se a impressora responde e se a senha está certa.
- **Search network**: procura impressoras Elegoo/CHITU na rede e preenche o IP.
- **Send over Wi-Fi...**: escolhe o arquivo **nativo** da impressora (`.cxdlp`, `.goo`, `.ctb`,
  `.sl1s`) e envia numa thread, com o andamento na barra de estado. *Start printing after
  sending* inicia a impressão quando o arquivo chega.

Os dados de conexão ficam salvos com o equipamento. A impressora não lê o `.zip` do
MultiSlicer pela rede: na HALOT o MultiCNC converte sozinho (passo 4); nas demais, converta
antes no software do fabricante.

| Conexão | Modelos do catálogo | Como funciona | Referência |
|---|---|---|---|
| Creality HALOT | HALOT-R6, ONE PLUS, SKY, MAGE, MAGE PRO | WebSocket na porta 18188, comandos JSON com token (senha cifrada com DES de chave fixa); arquivo em blocos de 1 MiB comprimidos com zlib, confirmados pela impressora | [ResinDeck](https://github.com/alexandre-pansan/ResinDeck) (MIT, testado na HALOT-R6), que se baseia no HalotMageProSharp e no HALOT BOX 4.7 |
| Elegoo SDCP (WebSocket) | Saturn 4 Ultra (também Mars 5 Ultra e posteriores) | descoberta UDP `M99999` na porta 3000; `POST /uploadFile/upload` na porta 3030 em blocos de 1 MiB com MD5; impressão pelo comando 128 em `ws://IP:3030/websocket` | [OrcaSlicer](https://github.com/SoftFever/OrcaSlicer) (`ElegooLink.cpp`), [OpenCentauri](https://suchmememanyskill.github.io/OpenCentauri/software/api), [elegoo-homeassistant](https://github.com/danielcherubini/elegoo-homeassistant) |
| Prusa PrusaLink | SL1S SPEED | `POST /api/files/local` (multipart, compatível com OctoPrint) com `X-Api-Key` ou HTTP Digest | [PrusaSlicer](https://github.com/prusa3d/PrusaSlicer) (`PrintHostPrusaLink.cpp`), [manual do PrusaLink SL1/SL1S](https://help.prusa3d.com/article/prusalink-sl1-sl1s_146094) |
| Só pendrive | demais modelos | cópia para o pendrive | — |

Limitações conhecidas:

- Os protocolos foram implementados a partir das referências acima e testados contra
  impressoras simuladas (`tests/fake_resin_printers.py`), **não em impressora real**. Na
  primeira vez, envie uma peça pequena e confira na tela da impressora.
- Elegoo mais antigas com Wi-Fi (Saturn 3 Ultra, Mars 4 Ultra, Jupiter) usam outra versão do
  SDCP (a impressora se conecta a um servidor MQTT no computador). Ainda não é suportada:
  essas impressoras continuam pelo pendrive.
- Anycubic Photon Mono X 6K e M5s têm Wi-Fi, mas recebem arquivos só pelo aplicativo/nuvem da
  Anycubic, sem envio local documentado: ficam como pendrive.
- HALOT-ONE (CL-60) ficou como pendrive porque não foi confirmado que tem Wi-Fi; se a sua
  tiver, escolha *Wi-Fi: Creality HALOT* em Connection.
- Para iniciar a impressão na Elegoo, o MultiCNC pede o arquivo como `/local/nome`; se a
  impressora responder "arquivo não encontrado", tenta só `nome`.
- A senha ou chave fica no arquivo de equipamentos do usuário (`multicnc.json`), sem cifra.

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
- `tests/test_resin_export.lpr` + `tests/verify_cxdlpv4.py`: RLE7, RGB15 e CRC; peça
  fatiada no MultiSlicer convertida para `.cxdlpv4` (HALOT-R6 e HALOT-MAGE PRO) e conferida
  camada por camada e por um leitor independente.
- `tests/test_resin_net.lpr` + `tests/fake_resin_printers.py`: DES (vetor do FIPS 46), token
  da HALOT conferido com biblioteca independente, chave de envio, qCompress, HTTP Digest
  (exemplo da RFC 2617), cadastro com IP e senha; com as impressoras simuladas, envio completo
  para HALOT, Elegoo SDCP e PrusaLink, início da impressão e recusa de senha errada.
- `multislicer/tests/test_slicer_app.lpr`: equipamento de resina do MultiCNC abre a etapa 8, a
  tela vira a mesa, exporta o ZIP com hastes e volta à mesa FDM.
