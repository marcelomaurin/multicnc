# Ensaio de flexão: pontos de apoio, pontos de força e ruptura

Pedido do usuário em 29/12/2026, feito pelo Claude, com o MultiPhysics ainda parado para os outros.

## O que entrou

- **Fixações e cargas > Ensaio de flexão:** biapoiada, multiapoiada (3 a 20 apoios) ou um apoio (engastada). **Montar ensaio** põe os apoios embaixo e a força em cima, no lugar das fixações e forças que a peça tinha. **Desfazer** volta.
- **Uma condição por vez:** fixação, deslocamento e força na face inteira, num ponto ou numa linha. Clicar na peça preenche o ponto.
- **Força variável:** cresce da força inicial até a final. O resultado mostra a curva força x flecha, a força em que a peça começa a deformar de vez e a força de ruptura, sempre como ESTIMATIVA.
- **Resultado:** reação de cada apoio, quanto a peça cede embaixo da força e avisos (a peça levantaria do apoio, flecha grande demais, peça calculada como bloco maciço).
- **Materiais:** campo **Ruptura (MPa)**, com 0 = não sei. A biblioteca traz o valor onde há fonte citada em `multiphysics_materials.pas`; nos outros fica 0 e o programa pede.
- **Força em zero** não entra na lista nem é calculada. Um apoio simples sozinho é recusado, com o motivo.
- Consertos no caminho: data 30/12/1899 em teste sem data, e botões cortados na barra da vista.

## Vista e marcação na peça (29/12/2026)

- Vistas Superior, Inferior, Frente, Trás, Esquerda e Direita, setas de giro e a dica de como girar escrita na vista. O giro com o mouse já existia, sem explicação visível.
- **Marcar na peça:** apoio fixo, rolete ou força com um clique, em qualquer face (`PlacedCondition`). Arrastar só gira, não marca.
- `test_wizard_ui` marca nas seis faces pelo clique; `test_bending` confere a flecha de um vão marcado assim.

## Gráficos do ensaio (29/12/2026)

- Barra **Gráfico do ensaio** nos Resultados, com nove gráficos: força x flexão, esforço em cada apoio, esforço e momento nos apoios x força, flecha, cortante, momento fletor e tensão ao longo da peça, e fator de segurança x força. Todos vão para o documento.
- `multiphysics_study.pas` tira cortante e momento do equilíbrio das forças de cada lado da seção, não de fórmula pronta: vale para qualquer número de apoios.
- `test_bending` confere F/2, FL/4, FL no engaste, qL²/8 e a recusa em peça só puxada.
- Sem **Força variável** marcada, força x flexão vai até o escoamento, sem a ruptura.

## Documento de cada estudo (29/12/2026)

- Botão **Documento** no fim dos 14 tipos de teste: PDF ou HTML com conclusões, dados, imagens, gráficos, resultados, limites e registro (`multiphysics_studydoc.pas`, `multiphysics_conclusions.pas`, `multiphysics_pdf.pas`).
- Análise por IA opcional, desmarcada ao abrir (`multiphysics_docdialog.pas`). Usa a configuração e a permissão do MultiCAD (`multicad/src/features/multicad_aiask.pas` e `multicad/src/ui/multicad_aiconfig.pas`): por isso os `.lpi` ganharam o caminho `multicad/src/ui`. Vai só texto.
- Consertos no caminho: limite de temperatura do material vinha de memória suja (agora `Default(TMaterial)`), imagem preta quando a vista estava escondida, unidade µm, e acentos em cerca de 450 textos. Nome de material continua sem acento no arquivo.
- Testes: `test_studydoc` (sem janela, com PDF de verdade) e `test_wizard_ui`, que monta o documento dos 14 tipos e usa a janela com uma IA de mentira (resposta, erro, espera, parar e cancelar).
- Não testado: IA de verdade, Linux e computador sem Edge nem Chrome.

## Forma real da peça do MultiCAD (29/12/2026)

- A peça `.mcad` deixou de virar bloco maciço. `multiphysics_solid.pas` guarda a superfície do desenho no projeto (campo opcional `shape` no `.mphys`), e `multiphysics_solidmesh.pas` faz os tetraedros: grade alinhada com as faces planas, mais fina em furos e cantos internos, cortada e encaixada na superfície. Se o volume da malha passar de 1% de diferença, ela se refina sozinha.
- As faces do desenho aparecem na lista de Fixações e cargas, com o nome do MultiCAD.
- Superfície aberta continua como bloco, com aviso. Malha que não sai é erro com o motivo, nunca um bloco em silêncio.
- **Cálculo mais rápido para todos os estudos:** `TSparseCholesky` agora trabalha em blocos (multifrontal, com AVX quando o processador tem) e a ordem dos nós corta nos planos da malha. A chapa furada de 22 mil nós caiu de 108 para 7 segundos no computador do usuário. O limite para usar o método direto subiu em `multiphysics_fem.pas`.
- `test_solidshape`: barra, tubo quadrado e eixo redondo contra a fórmula (até 1%), concentração de tensão no furo (3,09 contra 3,14 da tabela), peça inclinada, furos cruzados, área de cada face, arquivo e os exemplos `placa_furos` e `cantoneira_L`.
- Projeto salvo antes disto guarda o bloco: importe o `.mcad` de novo.
- Limites: detalhe muito menor que o elemento some da malha; tensão em canto vivo cresce sempre que se refina (é assim na teoria). Não testado no Linux.

## Como é calculado

- Apoio e força ficam no lugar exato, mesmo fora dos nós (`multiphysics_region.pas`).
- O primeiro apoio é fixo e os outros são roletes: dois apoios fixos na face de baixo deixariam a peça mais rígida do que é.
- A força variável usa duas soluções, a das cargas fixas e a da que cresce. Material dúctil: von Mises contra a tensão de ruptura. Frágil (vidro, cerâmica, silício, compósito, madeira): maior tração.
- A tensão junto do contato fica fora do máximo.
- Arquivo antigo abre igual: os campos novos são opcionais.

## Testes, no Windows, em 29/12/2026

- `test_bending`: contra as fórmulas da viga (biapoiada, engastada, três apoios), barra redonda, vidro, recusas e arquivo.
- `test_wizard_ui`, `test_board_ui`, `test_document_ui`, `test_i18n_table.py` e os outros testes de console do MultiPhysics.
- Capturas em `capturas/`.

## Não testado e limites

- Linux, monitor em 150% e comparação com ensaio real.
- O cálculo é linear: não mostra o metal dobrando depois do escoamento, nem trinca, flambagem ou impacto.
- CalculiX não aceita ponto, linha nem força variável: o programa recusa e diz por quê.
