# Atualizacao de 01/11/2026

O catalogo tecnico do MultiSlicer passa de **28 para 42 modelos, em 11 marcas**. O MultiCNC passa de 26 para 40 modelos. Foram incluidos 14 modelos e cinco marcas: Sovol, QIDI, Flashforge, UltiMaker e Raise3D. Cada novo cadastro registra fonte oficial e data de verificacao; os anteriores preservam a data original.

Corrigidos limites divergentes: Ender-3/Pro/V2 (velocidade maxima de impressao 100 mm/s), V2 (bico 260 C e mesa 100 C), Ender-5 Pro (mesa 110 C nos dois aplicativos e velocidade 100 mm/s), CR-10 (mesa 100 C, limite conservador ja usado pelo controlador), MK4 (bico 290 C nos dois aplicativos) e Mega S (250 C, limite conservador ja usado pelo slicer).

O importador agora preserva bico, diametro de filamento e extrusora Bowden/direta. Velocidade de deslocamento tem campo separado: 600 mm/s de deslocamento da Flashforge nao vira velocidade maxima de impressao. Zero significa nao cadastrado. Velocidades recomendadas e limites desconhecidos estao nas observacoes; nao sao tratados como limites publicados.

| Marca/modelo novo | Volume X/Y/Z (mm) | Bico/mesa max. (C) | Filamento (mm) | Extrusora | Fonte |
|---|---|---|---|---|---|
| Creality Ender-3 V2 Neo | 220 x 220 x 250 | 260/100 | 1.75 | Bowden | [Fabricante](https://www.crealitycloud.com/es/product/fff-3d-printer/Ender-3-V2-Neo-62dfc03df7f9b52fafaa86d6) |
| Creality Ender-3 V3 KE | 220 x 220 x 240 | 300/100 | 1.75 | Direct | [Fabricante](https://www.creality.com/compare/compare-ender-3-v3-series) |
| Sovol SV06 | 220 x 220 x 250 | 300/100 | 1.75 | Direct | [Fabricante](https://www.sovol.tech/products/sovol-sv06-3d-printer) |
| Sovol SV06 Plus | 300 x 300 x 340 | 300/100 | 1.75 | Direct | [Fabricante](https://www.sovol.tech/products/sovol-sv06plus-3d-printer) |
| Sovol SV07 Plus | 300 x 300 x 350 | 300/100 | 1.75 | Direct | [Fabricante](https://www.sovol3d.com/blogs/news/sovol-sv07-vs-sv07-plus-comparison) |
| QIDI Q1 Pro | 245 x 245 x 240 | 350/120 | 1.75 | Direct | [Fabricante](https://us.qidi3d.com/products/q1-pro-3d-printer) |
| QIDI Plus4 | 305 x 305 x 280 | 370/120 | 1.75 | Direct | [Fabricante](https://us.qidi3d.com/blogs/news/qidi-3d-printer-comparison) |
| Flashforge Adventurer 5M | 220 x 220 x 220 | 280/110 | 1.75 | Direct | [Fabricante](https://en.fss.flashforge.com/10000/software/3e6cd3b54f2c29a7a662c8f397e1ecc6.pdf) |
| Flashforge Adventurer 5M Pro | 220 x 220 x 220 | 280/110 | 1.75 | Direct | [Fabricante](https://en.fss.flashforge.com/10000/software/3e6cd3b54f2c29a7a662c8f397e1ecc6.pdf) |
| UltiMaker S5 | 330 x 240 x 300 | 280/140 | 2.85 | Bowden | [Fabricante](https://ultimaker.com/3d-printers/s-series/ultimaker-s5/) |
| UltiMaker S7 | 330 x 240 x 300 | 280/140 | 2.85 | Bowden | [Fabricante](https://um-support-files.ultimaker.com/manuals/user-manual/S7/PT-UltiMaker-S7-V1.2.pdf) |
| Raise3D E2 | 330 x 240 x 240 | 300/110 | 1.75 | Direct | [Fabricante](https://www.raise3d.com/public/media/2023/06/Raise3D_E2-Technical-Specifications_V3.0.pdf) |
| Raise3D Pro3 | 300 x 300 x 300 | 300/120 | 1.75 | Direct | [Fabricante](https://www.raise3d.com/pro3-series/) |
| Bambu Lab P1P | 256 x 256 x 256 | 300/100 | 1.75 | Direct | [Fabricante](https://public-cdn.bambulab.com/store/bambulab-P1P-tech-specs.pdf) |

A Ender-3 V2 Neo recebe perfil Marlin proprio, sem herdar o da V2. Os outros 13 novos cadastros exigem o fluxo oficial indicado. Todos os 42 modelos agora aparecem tambem como perfis na lista principal do MultiSlicer (mais dois genericos). Dimensoes e limites cadastrados nao representam validacao fisica, integracao de protocolo, controle de camara, troca de ferramentas ou suporte a duas extrusoras. E2 e Pro3 registram o volume nominal de uma extrusora; as restricoes de duas extrusoras constam nas observacoes e devem ser aplicadas no software oficial. Nenhum teto global de temperatura do controlador foi elevado. Variantes desconhecidas deixam de herdar silenciosamente os parametros de um modelo base.

A documentacao anterior permanece abaixo como historico.

---

# Catálogo de impressoras FDM/FFF

Pesquisa e implementação: 15/10/2026. Modelos de resina excluídos por solicitação do usuário.

Foram acrescentados 11 modelos a uma base compartilhada pelos aplicativos. O MultiCNC passa de 15 para 26 modelos; o catálogo técnico do MultiSlicer, de 17 para 28. A lista de perfis prontos do MultiSlicer passa de 3 para 14 (inclui os genéricos).

## Seleção e fontes

A seleção prioriza modelos de marcas amplamente presentes no segmento de entrada e em comparativos de impressoras. Não é um ranking de unidades instaladas: não foi encontrada uma base pública comparável por modelo. As especificações abaixo vêm dos fabricantes, e não de anúncios de revendedores. A Creality K2 foi incluída por pedido explícito, com Pro e Plus separados.

Referências de seleção: [comparativo atual de modelos](https://www.creativebloq.com/buying-guides/best-3d-printers) e [contexto de participação das marcas](https://www.tomshardware.com/3d-printing/bambu-lab-overtakes-creality-as-the-worlds-top-selling-budget-3d-printer-brand). Nenhuma classificação de vendas foi atribuída a um modelo individual.

| Marca / modelo | Volume nominal X × Y × Z (mm) | Bico máximo (°C) | Mesa máxima (°C) | Velocidade máxima publicada (mm/s) | Fonte oficial |
|---|---|---:|---:|---:|---|
| Creality K2 | 260 × 260 × 260 | 300 | 100 | 600 | [Ficha/manual](https://www.creality.com/es/support/k2-series-3d-printer) |
| Creality K2 Pro | 300 × 300 × 300 | 300 | 110 | 600 | [Ficha/manual](https://www.creality.com/support/k2-series) |
| Creality K2 Plus | 350 × 350 × 350 | 350 | 120 | 600 | [Ficha/manual](https://www.creality.com/products/creality-k2-plus-cfs-combo) |
| Creality K1C | 220 × 220 × 250 | 300 | 100 | 600 | [Ficha/manual](https://www.creality.com/products/k1c-carbon-3d-printer) |
| Bambu Lab A1 mini | 180 × 180 × 180 | 300 | 80 | 500 | [Ficha/manual](https://us.store.bambulab.com/products/a1-mini?id=543566369394393101) |
| Bambu Lab A1 | 256 × 256 × 256 | 300 | 100 | 500 | [Ficha/manual](https://us.store.bambulab.com/products/a1?variant=41583355232392) |
| Bambu Lab P1S | 256 × 256 × 256 | 300 | 100 | 500 | [Ficha/manual](https://us.store.bambulab.com/products/p1s?id=583855874739507213) |
| Bambu Lab X1 Carbon | 256 × 256 × 256 | 300 | 110 | 500 | [Ficha/manual](https://public-cdn.bambulab.com/store/bambulab-X1-carbon-tech-specs.pdf?v=20250715085516) |
| Prusa Research Original Prusa MK4S | 250 × 210 × 220 | 290 | 120 | Não cadastrada | [Ficha/manual](https://www.prusa3d.com/product/original-prusa-mk4s-3d-printer-7/?gQT=2) |
| Elegoo Neptune 4 Pro | 225 × 225 × 265 | 300 | 110 | 500 | [Ficha/manual](https://www.elegoo.com/en-gb/products/elegoo-neptune-4-pro-fdm-3d-printer) |
| Anycubic Kobra 3 V2 | 255 × 255 × 260 | 300 | 110 | 600 | [Ficha/manual](https://www.anycubic.com/en/kobra-3-v2-combo) |

Todos os novos perfis usam bico padrão de 0,4 mm e filamento de 1,75 mm. Temperaturas e velocidades da tabela são máximos publicados, não recomendações para qualquer material. Não foi alterada a vazão do material nem aplicada a velocidade máxima como velocidade inicial de impressão. A velocidade ausente da MK4S não é convertida em avanço zero: a prévia usa os limites locais padrão, sem atribuí-los ao fabricante.

- K2: 260 × 260 × 260 mm, bico 300 °C, mesa 100 °C; K2 Pro: 300 × 300 × 300 mm, 300/110 °C; K2 Plus: 350 × 350 × 350 mm, 350/120 °C. O limite publicado da Plus não aumenta o teto de 300 °C do controlador Marlin genérico.
- X1 Carbon: a ficha informa mesa até 110 °C em 220 V e 120 °C em 110 V. Foi cadastrado 110 °C, com a diferença registrada na observação.
- P1S/X1 Carbon: volume nominal não elimina a área de exclusão do cortador; essa geometria deve vir do perfil oficial.
- Neptune 4 Pro: área útil 225 × 225 mm, diferente da placa PEI de 235 × 235 mm.
- Kobra 3 V2: 255 × 255 × 260 mm; não reutiliza as dimensões da Kobra 3 original.

## O que está disponível

Os novos modelos aparecem em **MultiCNC → Impressora 3D → Marca/Modelo** e **MultiSlicer → Impressora → Perfil**. Dimensões, bico, filamento e limites ficam disponíveis para consulta e preparação/prévia. Os modelos existentes continuam com o comportamento anterior.

A ampliação do catálogo não implementa os protocolos de rede dos fabricantes, AMS/CFS/ACE, macros de inicialização, calibração de malha ou zonas de exclusão. Por isso os novos perfis são identificados como **catálogo dimensional**. O MultiSlicer preserva essa identificação em JSON e `.mslice` e não exporta um programa genérico como se fosse um perfil oficial. O MultiCNC informa o software indicado antes de tentar conexão serial/TCP; o simulador local continua disponível. Prusa MK4S e Neptune 4 Pro também aguardam a validação dos respectivos perfis de inicialização e envio nesta aplicação.

| Modelos | Fluxo indicado para imprimir |
|---|---|
| Creality K2, K2 Pro, K2 Plus e K1C | Creality Print |
| Bambu Lab A1 mini, A1, P1S e X1 Carbon | Bambu Studio |
| Original Prusa MK4S | PrusaSlicer |
| Elegoo Neptune 4 Pro | Elegoo Cura / perfil Klipper oficial |
| Anycubic Kobra 3 V2 | Anycubic Slicer Next |

A busca dá prioridade ao modelo exato. “K2 Pro Combo” encontra K2 Pro; “K2 Unknown” não herda silenciosamente o perfil K2. Nenhum teste físico foi executado e nenhum dispositivo recebeu comandos.

## Implementação e verificação

- Fonte única dos novos dados: `src/shared/multisuite_fdm_catalog.pas`.
- Adaptadores: `multicnc_printer_profiles.pas`, `multislicer_machines.pas` e `multislicer_printers.pas`.
- Metadados de origem e fluxo persistidos; seleção e bloqueio de exportação/conexão indevida cobertos por testes de interface.
- Testes específicos: `test_fdm_catalog`, `test_machines`, `test_printer_temperatures`, `test_equipment`, `test_print_safety`, `test_multislicer_print`, além dos testes de interface de ambos os aplicativos.
- Resultados finais e hashes em `docs/qa/catalogo-fdm-2026-10-15/`. Reproduzir os testes de console com `tools/verify_suite.py console multislicer .` (TCP externo requer servidor próprio e não é necessário para validar este catálogo).

O estacionamento do catálogo antigo passou a usar `{park_z}`, respeitando o limite de Z já implementado no fatiador.

Resultado final: **8 testes aprovados** (6 de console e 2 de interface); MultiCNC e MultiSlicer recompilados e atualizados em `bin/`. Alterações locais, sem commit ou push. Validação física da Ender 3 permanece pendente.
