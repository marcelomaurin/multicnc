# TAREFA: MultiCAD (modelagem paramétrica de peças, referência SolidWorks 2014)

- **Aberta em:** 09/10/2026
- **Estado:** em implementação. Decisões D1 a D10 aprovadas pelo Marcelo em 09/10/2026, como
  propostas na tabela abaixo.
- **Tarefas atuais:** [tarefas/README.md](tarefas/README.md) (27/12/2026). Este arquivo é histórico: as caixas abertas abaixo foram revistas lá, e parte já está pronta.
- **Visão:** [../README.md](../README.md)
- **Arquitetura:** [ARCHITECTURE.md](ARCHITECTURE.md)
- **Guia para IA:** [AI_GUIDE.md](AI_GUIDE.md)

## Ponto de partida

O código atual é um esqueleto de cerca de 120 linhas: `multicad_types`, `multicad_feature`
(Id pelo endereço do objeto, que não persiste), `multicad_document`, `multicad_sketch`
(linha, círculo, retângulo e restrições guardadas, sem solver), `multicad_extrude` (guarda só a
profundidade), `multicad_viewport` (2D) e `tests/test_document` (substituído por
`tests/test_multicad` na fase 0). O registro da suíte já tem
`stiMultiCAD`, no grupo **Projetar**. Quase tudo será reescrito; o que serve é a divisão em
documento, *feature* e *sketch*.

## Progresso

| Fase | Estado | O que foi feito |
|---|---|---|
| 0 Base | concluída (09/10) | `multicad_types` (vetores, matrizes, referenciais dos planos padrão como no SolidWorks, regra das faces), `multicad_units` (mm, cm, m, in, ", graus, rad, vírgula ou ponto, expressões, `D1@Esboço1`), `multicad_materials` (12 materiais, extensão por JSON), `multicad_feature` (Id persistente, estado ok/aviso/erro, registro de tipos), `multicad_refgeom` (origem, planos e eixos com os tipos da seção 3A), `multicad_sketch` (entidades com Id, restrições e cotas `D1`), `multicad_extrude` (PropertyManager completo da seção 3B e regras de validação), `multicad_document` (`.mcad` JSON, planos padrão Ids 1-3 e origem 4, nomes automáticos "Esboço1"/"Ressalto-Extrusão1", dependências, barra de retrocesso, gravação segura), `multicad_mesh` (malha rotulada, solda a 0,001 mm, malha fechada, volume, área, centro de massa, bloco e cilindro) e `multicad_kernel` (`ICadKernel` + núcleo Pascal). Central de Testes e CI `multicad-ci.yml`. |
| 1 Sketch e solver | concluída (09/10) | `multicad_sketch` (ponto, linha, arco por centro e por 3 pontos, círculo, retângulo, ranhura, polígono, construção, linha de centro; 11 restrições e 6 tipos de cota com `D1@Esboço1`, dirigente/dirigida, fixa guardando a posição, simétrica pela linha), `multicad_solver` (passo de norma mínima amortecido, GL pelo posto do jacobiano, redundância e conflito por restrição, azul/preto/vermelho por entidade, conflito não deforma o esboço), `multicad_profile` (laços fechados, ilhas, região com Id estável, entidade de cada segmento, erros de contorno aberto, ramificação e cruzamento), documento avalia expressões e resolve os esboços. |
| 2 Operações básicas | concluída (10/10) | `multicad_triangulate`, `multicad_sweep` (extrusão com inclinação, revolução), `multicad_csg` (booleanas BSP com nomes de face e malha fechada), `multicad_revolve`, `multicad_rebuild` (planos, eixos, esboço em face, todas as condições finais, recurso fino, contornos, inverter lado, multicorpo, avisos, cache, retrocesso, supressão). Limites anotados abaixo. |
| 3 Vista 3D e árvore | concluída (10/10), com pendências na 3E | `multicad_camera` (Y para cima, vistas padrão, Normal a, orbitar, deslocar, zoom no cursor, enquadrar, raio do pixel), `multicad_softrender` (z-buffer por software, 5 estilos, arestas de recurso e silhuetas, seleção exata por buffer de Id, seção), `multicad_view3d` (controle da vista, cubo de vistas, tríade, planos, esboços, origem, prévia), `multicad_sketchtools` (ferramentas do esboço sem LCL: linha em cadeia com H/V automáticas, retângulo, círculo, arco 3 pontos, linha de centro, ponto, captura com coincidente, cota inteligente, relações, apagar), `multicad_sketchedit` (modo esboço na vista), `multicad_propman` (PropertyManager de extrusão, corte, revolução e plano) e janela principal no padrão da suíte. `multicad.exe` Win64 em `bin/`. |
| 4 Exportação e suíte | concluída (10/10) | `multicad_export` (STL binário e texto com orientação Y→Z, face na mesa ou como no modelo, apoiado em Z = 0 e centrado; DXF R12 do esboço e do contorno de face plana), `multicad_measure` (área, diâmetro, distância entre planos e eixos, ângulos), aba Exportar com "Abrir no MultiSlicer", Medir na aba Avaliar, booleana tenta de novo com a árvore BSP em outra ordem quando a malha sai aberta, critério de pronto coberto por `TestExport`. Instalador e bandeja já incluem o MultiCAD; Central de Testes com o teste do núcleo e o de interface. |
| 5A Esboço com medidas e mouse | concluída (10/10) | Pedido do usuário antes do furo: cotas desenhadas em mm (linhas de chamada, setas, arrastar o texto), digitar a medida durante o desenho, grade em mm com captura, linhas de inferência, ponto médio, construção, arco tangente e pelo centro, filete e chanfro de esboço com canto virtual, mouse e teclado como no SolidWorks (roda para frente afasta, giro em torno do centro da peça ou da entidade clicada com o botão do meio, rolar, duplo clique do meio enquadra, Z/Shift+Z, vista anterior). |
| 5B Furo, padrões, espelho | concluída (11/10) | Desfazer/refazer (Ctrl+Z / Ctrl+Y), assistente de furo com tabelas ISO (`multicad_threads`, `multicad_hole`), padrão linear, padrão circular e espelhar (`multicad_pattern`), rosca cosmética na vista, filete/chanfro de esboço pela seleção com prévia (BUG-017). |
| 6 Filete, chanfro, casca | concluída (11/10) | `multicad_blend` (Filete, Chanfro com distância igual, distância-distância e ângulo-distância, Casca para dentro/fora), `multicad_blendgeom` (arestas da malha entre faces rotuladas, ferramenta de seção tangente varrida na aresta reta ou revolucionada na circular, malha deslocada da casca), seleção de arestas na vista (perto da borda da face, destaque azul/laranja), PropertyManager com lista de itens e prévia do material tirado/acrescentado com o modelo antes da operação. Booleana: ordem da árvore BSP pelos planos de maior área (10x mais rápida), tentativas sem picar polígonos longe da interseção e com faces curvas planificadas. |
| 5C Rosca, engrenagem, variáveis | concluída (31/10) | Pedido do usuário: rosca real em hélice (externa/interna, ISO 60°, automática pela face, folga para impressão), engrenagens (externa, interna, cremalheira; retas, helicoidais, espinha de peixe; furo e chaveta), eixo da revolução por clique (linha do esboço, aresta, eixo, face cilíndrica), medidas com conta (`35-10mm`) e variáveis nomeadas (`aresta=25`, `Cubo.aresta`), com recálculo dos campos das operações. Ponte OCCT v2 (`mcad_bool_ex`). 678 checks com OCCT, 659 Pascal, `test_thread_gear_ui`. |
| 7 Desenho 2D | primeira versão | `multicad_drawing`: folha A4/A3, quatro vistas, cotas gerais, carimbo, DXF e SVG; `test_drawing` com 10 conferências. O resto está em [tarefas](tarefas/README.md), CAD1 a CAD4. |
| 8 OpenCascade | concluída (11/10) | Ponte C `occt/mcad_occt` (OCCT 7.6.3) carregada em tempo de execução; sem ela segue o núcleo Pascal. Corpos com sólido B-Rep exato e nome de cada face pelo histórico; extrusão, revolução, furos e padrões com ferramentas exatas (inclinação, recorte e tampas vão pela malha como sólido poliédrico); filete, chanfro e casca do OCCT em qualquer aresta; furos que se cruzam; volume exato; Importar/Exportar STEP; alternar núcleo em Ferramentas. 584 checks com OCCT (Linux e Win64 no Wine), 568 sem. `bin/mcad_occt.dll` (28 MB, OCCT estático, só DLLs do Windows) vai no instalador. |

## Decisões (aprovadas em 09/10/2026)

| # | Pergunta | Proposta |
|---|---|---|
| **D1** | Núcleo geométrico | **Híbrido:** núcleo próprio em Pascal (malha com faces rotuladas) atrás da interface `ICadKernel` agora; adaptador OpenCascade opcional na fase 8. Alternativas: só OCCT desde o início (robusto, mas ponte C++, dezenas de MB e build difícil no Win64/Linux) ou só Pascal para sempre (sem STEP exato nem filete geral). |
| **D2** | Booleanas em malha | CSG por árvore BSP com tolerância e solda de vértices, em Pascal puro. Bom para peças prismáticas e torneadas. |
| **D3** | Vista 3D | OpenGL 2.1 pelo **LazOpenGLContext** (`TOpenGLControl`), com renderização por *software* para miniaturas, testes e máquinas sem OpenGL. |
| **D4** | Solver de restrições | Solver próprio Newton/Levenberg-Marquardt, com graus de liberdade pelo posto do jacobiano e as cores do SolidWorks (azul, preto, vermelho). |
| **D5** | Formato de arquivo | `.mcad` em JSON com Ids persistentes (contador gravado), no lugar dos Ids por ponteiro. Referências a faces e arestas por nome estável (`Extrude2/topo`). |
| **D6** | Nomes na interface | Português, no estilo do SolidWorks em PT: "Ressalto/Base extrudado", "Corte extrudado", "Ressalto revolucionado", "Furo", "Filete", "Chanfro", "Casca", "Padrão linear", "Padrão circular", "Espelhar". |
| **D7** | Primeira entrega | Fases 0 a 4: *sketch* com restrições, extrusão (ressalto e corte), revolução, vista 3D com árvore, STL/DXF e propriedades de massa. |
| **D9** | Sistema de unidades e normas | Só métrico (mm, graus, kg), com conversão de polegadas na digitação. Roscas ISO 261/262, ajustes ISO 286, tolerância geral ISO 2768, desenho ABNT/ISO no 1º diedro. Tabelas em arquivos de dados. Detalhes em `ARCHITECTURE.md`, seção 6A. |
| **D10** | Vistas e navegação | Como no SolidWorks: Y para cima, atalhos Ctrl+1..8, F, barra de espaço, cubo de vistas, barra de vista, 5 estilos de exibição, seção dinâmica, vistas com nome, tela dividida. Exportação com orientação Y→Z para o MultiSlicer. Detalhes em `ARCHITECTURE.md`, seção 6. |
| **D8** | Integração | STL → MultiSlicer e MultiCAM; DXF (sketch ou face plana) → MakeRouter e LaserArt; `.mcad` → MultiAssembly; propriedades de massa → MultiPhysics e MultiAssembly. O MultiCAD nunca gera G-code. |

## Fases (depois das decisões)

Cada fase termina com testes no Linux e no Win64 (`-Cr -gt`), commit e push na `fila`, e o
andamento registrado neste arquivo. Mesmo procedimento do RouterPCB e do MakeRouter.

### Fase 0: base (≈ 2 h) — concluída em 09/10/2026
- [x] Árvore `multicad/src/{core,sketch,kernel,features,ui,app}` e `tests` (`export`, `standards`
      e `drawing` entram nas fases em que forem usadas).
- [x] Ids persistentes, parâmetros por operação, estado de erro, JSON `.mcad` ida e volta.
- [x] `multicad_types`: vetores, matrizes 4×4, planos, tolerância interna de 0,001 mm.
- [x] `multicad_units` (mm, graus, conversão de `in` na entrada, expressões nas cotas) e
      `multicad_materials` (biblioteca com densidade e módulo de elasticidade; arquivo JSON
      opcional, por exemplo `data/materials.json`, acrescenta ou substitui pelo nome).
- [x] Interface `ICadKernel` e malha rotulada (`multicad_mesh`) com verificação de malha fechada.
- [x] Testes: JSON, Ids estáveis entre execuções, malha de um cubo fechada e com volume certo.

Testes da fase 0: `tests/test_multicad.lpr`, **142 checks** passando no Linux e no Win64 (Wine),
com checagem de faixa, de estouro e variáveis locais embaralhadas (`-Cr -Co -gt`):
referenciais dos 3 planos padrão (a tabela da seção 3A), regra da face, matrizes; expressões
(`80/2`, `1in`, `2"`, `12,5`, `D1@Esboço1 + 5`, erros com mensagem); materiais (massa de
1000 cm³ de alumínio = 2,7 kg, arquivo inválido recusado sem alterar a biblioteca); documento
(Ids fixos dos planos, nomes automáticos, regras de ressalto e corte, dependências diretas e
indiretas, JSON idêntico na ida e volta, contador de Ids que não volta, arquivos inválidos
recusados sem alterar o documento aberto, referência perdida vira erro na árvore, gravação sem
deixar `.tmp`/`.bak`, barra de retrocesso); malha (bloco 80 × 50 × 10 com volume, área, centro
de massa e normais para fora, solda, malha aberta detectada, cilindro dentro de 0,5%,
transformação rígida, sólido invertido recusado pelo núcleo).

Observações:
- A tela atual (`multicad_main`) continua a provisória do esqueleto, só adaptada à nova API;
  a interface real é a fase 3.
- O programa e os testes definem a página de código como UTF-8 (`multicad_types`), como o LCL
  faz, para os nomes com acento ("Esboço1", "Aço 1020") baterem ao ler o JSON.

### Fase 1: sketch e solver (≈ 5 h) — concluída em 09/10/2026
- [x] Entidades: ponto, linha, arco, círculo, retângulo, ranhura, polígono, construção e
      linha de centro.
- [x] Restrições: coincidente, horizontal, vertical, paralela, perpendicular, tangente, igual,
      concêntrica, ponto médio, fixa, simétrica.
- [x] Cotas: distância, horizontal, vertical, raio, diâmetro, ângulo; nome `D1@Sketch1`.
- [x] Solver Newton/LM e graus de liberdade (sub, total, superdefinido).
- [x] Perfis: laços fechados com ilhas (a Clipper2 entra na fase 2, nos *offsets* da inclinação
      e do recurso fino; o perfil usa geometria própria, sem dependência).
- [x] Testes: retângulo 80×50 totalmente definido, mudança de cota move só o que deve, conflito
      detectado, tangência linha-arco, perfil com furo vira região com ilha.

Como ficou o solver (`multicad_solver`):
- Variáveis: pontos e raios; o arco guarda centro, início e fim com a equação interna
  |início − centro| = |fim − centro|.
- Passo de norma mínima amortecido `dx = −Jᵀ(JJᵀ + λI)⁻¹F`, partindo da posição atual: muda o
  mínimo possível, por isso mudar uma cota mexe só o que depende dela (testado: base de 80 para
  100 mm não move o lado esquerdo).
- Graus de liberdade pelo posto do jacobiano (Gram-Schmidt): restrição que não aumenta o posto
  é **redundante** (superdefinido, como o SolidWorks pede para tornar a cota dirigida);
  equação que não zera é **conflito**, e aí o esboço volta como estava.
- Cor por entidade: azul (livre), preto (definida), vermelho (em restrição redundante ou em
  conflito).
- Tangência com extremidade comum usa a forma de primeira ordem (direção perpendicular ao
  raio no ponto comum). A forma pela distância tem derivada nula quando o ponto já está na
  curva e derrubava o posto (a ranhura aparecia como superdefinida).
- Cotas com sinal "pegajoso" (distância à reta, horizontal, vertical, ângulo): o lado em que a
  geometria está ao resolver é mantido, para não espelhar o desenho.
- Desempenho: polígono de 40 lados em menos de 0,1 s.

Perfis (`multicad_profile`): laços pelos nós das extremidades (tolerância 0,0001 mm), arcos
discretizados pelo erro de corda, externos anti-horários e ilhas horárias, Id da região
`region:<menor Id de entidade do laço externo>`, entidade de origem por segmento (nome da face
lateral na fase 2). Recusa contorno aberto, ramificação (3 ou mais entidades num ponto) e
contornos que se cruzam ou se tocam.

Testes: **223 checks** (142 da fase 0 + 81 novos), Linux e Win64 (Wine), `-Cr -Co -gt`, sem
vazamento de memória (heaptrc).

Fica para depois:
- Ramificação com escolha de contorno (regiões pelo grafo planar), para "Contornos
  selecionados" em esboços com linhas que se cruzam.
- *Spline* e elipse (os tipos existem no arquivo, o solver ainda as ignora).
- Ferramentas de desenho na tela (arco tangente, aparar, estender, Converter entidades,
  Offset de entidades) entram com a interface, na fase 3.

### Fase 2: operações básicas (≈ 6 h) — concluída em 10/10/2026
- [x] Referencial local dos planos padrão e de faces planas (tabela em `ARCHITECTURE.md` 3A).
- [x] Plano de referência: deslocado (com número de planos), paralelo por ponto, em ângulo,
      plano médio, por três pontos, por linha e ponto, normal à curva, tangente à face
      cilíndrica. Eixo de referência e eixos temporários.
- [x] Ressalto/Base e Corte extrudado com o PropertyManager completo (`ARCHITECTURE.md` 3B):
      De (plano do esboço, face, vértice, deslocamento); condições Cego, Passante, Passante -
      ambos, Até o próximo, Até o vértice, Até a superfície, Deslocamento da superfície, Até o
      corpo, Plano médio; inverter direção; direção por aresta; inclinação; Direção 2;
      Mesclar resultado; Inverter lado a cortar; Recurso fino; Contornos selecionados;
      Escopo do recurso.
- [x] Mensagens de erro e aviso do SolidWorks (perfil aberto, corte sem interseção,
      multicorpo, inclinação grande, "até" sem face).
- [x] Ressalto e corte revolucionado no mesmo padrão.
- [x] Booleanas BSP (D2) e nomes estáveis das faces.
- [x] Reconstrução com cache a partir da primeira operação alterada; erros por operação.
- [x] Testes:
  - volume de cada condição final (cego, plano médio, até o próximo, até a superfície
    inclinada, deslocamento da superfície, passante - ambos);
  - inclinação de 5° em bloco: volume do tronco de pirâmide;
  - recurso fino de um retângulo aberto e de um fechado com tampas;
  - contornos selecionados (só uma das regiões extrudada);
  - inverter lado a cortar; corte sem interseção gera aviso; perfil aberto gera erro;
  - plano deslocado, em ângulo e plano médio na posição exata; referencial local da tabela;
  - nome de face `lat:E` mantido ao acrescentar entidade no sketch;
  - malha sempre fechada; cota alterada reconstrói.

Como ficou (fase 2):
- **Varredura** (`multicad_sweep`): extrusão com direção qualquer, deslocamento do início e
  inclinação para dentro/fora (laterais planas, cantos em esquadria); revolução parcial ou de
  360° (cilindro, cone, plano, esfera e toro rotulados). Tampas por triangulação com furos
  (`multicad_triangulate`: pontes + recorte de orelhas).
- **Booleanas** (`multicad_csg`): BSP iterativa (algoritmo do csg.js). Depois de cada
  booleana: solda a 0,2 µm, fusão de cada face plana pelo contorno (arestas quebradas em todos
  os vértices em uso, cancelamento a→b/b→a, retriangulação), reparo de junções em T só nas
  faces curvas, em uma passada, com triangulação validada contra inversão. Placa com 4 furos
  sucessivos: ~0,5 s por furo, volume exato.
- **Reconstrução** (`multicad_rebuild`): planos (deslocado, paralelo por ponto, em ângulo,
  plano médio paralelo e bissetor, 3 pontos, linha e ponto, normal à curva, tangente a
  cilindro, coincidente), eixos (face cilíndrica, linha, 2 planos, 2 pontos, ponto e face),
  esboço em face plana (`face:<nome>`), todas as condições finais (inclusive "Até a
  superfície" inclinada por recorte em semiespaço e "Até o próximo" por raios), Direção 2,
  inclinação, recurso fino aberto e fechado com "Tampar extremidades", contornos
  selecionados, inverter lado a cortar, mesclar/multicorpo, escopo, revolução com linha de
  centro ou eixo, avisos e erros do SolidWorks, cache por assinatura, retrocesso e supressão.
- Corte extrudado entra na peça por padrão (contra a normal do esboço), como no SolidWorks.
- Testes: **352 checks**, Linux e Win64, sem vazamento.

Limites desta versão (próximas fases):
- **Furos que se cruzam** (cilindro cortando cilindro) ainda são recusados com mensagem: as
  lascas da BSP nas faces curvas passam da tolerância. Solução prevista: fundir também as
  faces curvas no espaço paramétrico (cilindro desenrolado) ou usar o OpenCascade (fase 8).
- "Até o próximo"/"Até o corpo" em face curva terminam num plano (com aviso).
- Vértices e arestas do sólido ainda não são referências (pontos e linhas vêm dos esboços).
- Início em superfície não paralela ao esboço; recurso fino na revolução; "número de
  planos" > 1 cria só o primeiro plano.

### Fase 3: vista 3D e árvore (≈ 6 h)
- [x] Vista com Y para cima; orbitar (botão do meio ou Alt + esquerdo), deslocar (Ctrl + meio),
      zoom (Shift + meio, roda no cursor), setas giram 15°.
- [x] Orientação: Ctrl+1..7 (vistas padrão e isométrica), Ctrl+8 (Normal a; de novo vira o
      lado), F (enquadrar).
- [x] Cubo de vistas (clicar numa face muda a vista) e tríade de eixos.
- [x] Estilos: sombreado com arestas, sombreado, linhas ocultas removidas, linhas ocultas
      visíveis, arame; ortográfica/perspectiva.
- [x] Vista de seção pelo plano selecionado (ou Frontal pelo centro), faces internas na cor
      de seção.
- [x] Seleção de face, plano, esboço e origem com pré-seleção laranja e seleção azul
      (Ctrl soma).
- [x] Modo *sketch*: Normal a ao entrar, linha (cadeia, H/V automáticas), retângulo,
      círculo, arco 3 pontos, linha de centro, ponto, captura (coincidente na origem, em pontos
      e sobre curvas), cota inteligente (comprimento, diâmetro, raio, ângulo, distância; a que
      superdefine vira dirigida), clicar na cota edita o valor (aceita expressão), relações
      pela seleção, apagar, cores azul/preto/vermelho e estado na barra.
- [x] PropertyManager no painel esquerdo com OK/Cancelar, prévia ao vivo (a peça é
      reconstruída a cada mudança e as faces da operação ficam amarelas), campos de
      referência rosa que recebem o clique na vista, expressões nos campos numéricos;
      esboço absorvido sob a operação; Editar operação / Editar esboço.
- [x] *Sketch* sobre face plana (escolher a face na vista ao criar o esboço).
- [x] Árvore de operações: editar, suprimir, ocultar, excluir, renomear (atualiza nomes de
      faces e cotas), barra de retrocesso, cores de erro/aviso/suprimida, material.
- [x] Abas de comandos (Operações, Esboço, Avaliar, Exibir) no padrão visual da suíte;
      Novo/Abrir/Salvar/Salvar como; propriedades de massa; Ctrl+S/N/O/B.
- [x] Renderização por *software* (a mesma no Windows e no Linux, sem driver de vídeo).
- [x] Teste de interface `tests/test_multicad_ui` (Xvfb no Linux, Wine/Windows) com
      capturas de tela; `examples/suporte.mcad`.

Como ficou (fase 3):
- A vista usa só o renderizador por software (z-buffer em Pascal, `TLazIntfImage` para
  copiar). Funciona igual no Windows, no Linux e em máquina sem OpenGL; peças de alguns
  milhares de triângulos giram sem atraso. O caminho OpenGL (D3) ficou para a 3E.
- O Id de cada pixel diz qual face/plano/esboço está ali, então a seleção é exata e sem
  custo; `CadRayMesh` faz o mesmo por raio (usado nos testes).
- Silhuetas de faces curvas usam folga de profundidade proporcional ao pixel, para não
  sumirem quando a face vizinha está quase de perfil.
- Profundidade digitada como expressão (`D1@Esboço1*2`) é recalculada a cada reconstrução.
- Cancelar no PropertyManager restaura os parâmetros (ou apaga a operação nova).

### Fase 3E: pendências da vista (próximas)
- [ ] Caminho OpenGL (`TOpenGLControl`) com o software como reserva.
- [ ] Barra de espaço (vistas com nome no `.mcad`), vista anterior, transição animada,
      girar em torno de aresta/vértice, rolar, tela dividida 1/2/4.
- [ ] Seleção de arestas e vértices (hoje: faces, planos, esboços e origem).
- [ ] Seção com deslocamento/ângulo arrastáveis e face hachurada.
- [ ] Esboço: grade, Converter entidades, Offset de entidades, ranhura e polígono pela
      interface, aparar/estender, peça semitransparente, canto de confirmação na vista,
      desenhar relações (glifos) na tela.
- [ ] Seta de arraste e cota na tela na prévia; prévia separada em amarelo/vermelho.
- [ ] Desfazer/refazer.

### Fase 4: exportação e suíte (≈ 3 h)
- [x] STL binário e ASCII com orientação (Y→Z, face selecionada na mesa ou sem girar),
      apoiado em Z = 0 e centrado; DXF R12 (mm, ponto decimal) do *sketch* (camadas
      CONTORNO e CONSTRUCAO) ou do contorno de face plana (POLYLINE por laço).
- [x] Propriedades de massa (volume, área, centro de massa, massa pelo material) e Medir
      (área, diâmetro e eixo, distância entre planos paralelos e entre eixos, ângulos).
- [x] "Abrir no MultiSlicer" (grava o STL em pé ao lado do `.mcad` e abre pelo
      `TSuiteLauncher`, como no MakePCB).
- [ ] "Abrir no MakeRouter": o DXF já sai, mas o MakeRouter e o LaserArt ainda não importam
      DXF (trabalho desses aplicativos; fica anotado para eles).
- [x] Suíte: ícone, bandeja, MultiSuite e instalador já incluem o MultiCAD; Central de Testes
      com `test_multicad` e `test_multicad_ui`; CI; documentação.
- [x] **Primeira entrega**: critério de pronto abaixo coberto por `TestExport` (suporte
      80 × 50 × 10 com furos Ø8, bolso e ressalto revolucionado; base 80 → 100; STL lido pelo
      importador do MultiSlicer com volume a 0,5% e altura em pé; salvar/abrir com mesma
      árvore, Ids e sólido) e pelo teste de interface (navegação, estilos, seção).

### Fase 5A: esboço com medidas e mouse do SolidWorks (pedido em 10/10)
- [x] Cotas desenhadas como no SolidWorks: linhas de chamada, linha de cota com setas (por
      fora quando não cabem), valor com unidade ("80 mm", "Ø12 mm", "R6 mm", "45°"), fora do
      desenho por padrão; arrastar o texto muda a posição (gravada no `.mcad`), clicar edita.
- [x] Digitar a medida durante o desenho: com a linha começada, digitar 80 e Enter (ou 80<30
      para 30°), no retângulo "80 x 50", no círculo o diâmetro; a cota já é criada (aceita
      expressões). Medida ao lado do cursor enquanto desenha e coordenadas em mm no rodapé.
- [x] Grade em mm com passo pelo zoom (linhas fortes a cada 5) e "Capturar na grade".
- [x] Linhas de apoio: inferência pontilhada alinhando com pontos existentes, captura de ponto
      médio (relação Ponto médio), botão Construção (tracejada, não vira sólido).
- [x] Arco pelo centro (centro, início, fim) e arco tangente (do fim de linha ou arco, com
      relação Tangente), além do arco de 3 pontos.
- [x] Filete de esboço (raio) e chanfro de esboço (distância ou "d1 x d2") no canto entre duas
      linhas; um ponto de construção guarda o canto virtual, então as cotas da peça não mudam.
- [x] Cota inteligente como no SolidWorks: escolher a linha/círculo/arco (ou dois itens), a
      cota segue o mouse e o clique a coloca; a caixa de valor tem "Só marcar a medida"
      (cota de referência entre parênteses, não muda o desenho); Esc desiste.
- [x] Painel do esboço no lado esquerdo: mostra o que está selecionado (linha com comprimento
      e ângulo, círculo, arco, ponto) e "Tipo de linha": linha normal ou linha de apoio
      (tracejada). Sem seleção, a escolha vale para as próximas linhas.
- [x] Mouse como no SolidWorks: meio gira (em torno do centro da peça; clique do meio numa
      face muda o centro de giro, no fundo volta), Ctrl+meio desloca, Shift+meio zoom
      (para cima aproxima), Alt+meio rola, duplo clique do meio enquadra, roda com zoom no
      cursor (para frente afasta; "Inverter zoom da roda" na aba Exibir, guardado na
      configuração). Teclado: setas 15°, Shift+setas 90°, Alt+←/→ rola, Ctrl+setas desloca,
      Z/Shift+Z afasta/aproxima, Ctrl+Shift+Z vista anterior.

### Fase 5A2: material, aparência e planos (pedido em 10/10)
- [x] Árvore: renomear a peça (botão direito ou F2); botão direito em "Material" →
      "Editar material..." (ou duplo clique) abre a escolha por categoria: Metais (aços 1020,
      1045, inox 304/316, alumínios 6061 e 5052, latão, cobre, ferro fundido), Plásticos (PLA,
      ABS, PETG, TPU, Nylon, POM, acrílico, policarbonato), Madeiras (pinus, eucalipto,
      compensado, MDF) e Outros (borracha, vidro), com amostra, densidade, E e Poisson.
- [x] Plásticos de impressão 3D escolhem a cor (12 cores prontas ou "Outra cor..."); a cor
      fica gravada no `.mcad` (`material_color`).
- [x] Texturas guardadas em `data/textures/*.png` (geradas por `tools/gen_textures.py`) e
      embutidas no executável: aço, escovado (inox, alumínio, latão, cobre), ferro fundido,
      plástico, borracha, madeira, madeira escura, compensado e MDF. A vista 3D mostra a peça
      com a cor e a textura do material (projeção pelos três planos).
- [x] Botão direito num plano: "Vista (normal ao plano)" (de novo vira o lado) e "Novo esboço
      neste plano".
- [x] Esboço: o plano marcado (árvore ou vista) é o plano do esboço; sem plano marcado abre a
      lista de planos (ou "Clicar numa face plana da peça...").

### Fase 5B: furo, padrões e espelho (concluída em 11/10)
- [x] Desfazer / refazer de tudo (Ctrl+Z, Ctrl+Y e botões ao lado de Novo): até 100 estados
      do documento; no modo esboço volta a editar o mesmo esboço.
- [x] Tabelas (`multicad_threads`, valores típicos): roscas M2 a M24 com passo normal e fino,
      broca para rosca (D − passo), passagem ISO 273 (fino, normal, largo), rebaixo para
      ISO 4762 (DIN 974-1) e escareado 90° ISO 10642.
- [x] Assistente de furo (`multicad_hole`): simples, passagem para parafuso, roscado,
      rebaixado, escareado; cego (ponta 118° opcional) ou passante; posições = pontos de um
      esboço (comando Furo numa face cria o esboço com o ponto no centro da face; edite o
      esboço para cotar ou acrescentar furos). Faces com nome (`Furo1/2/parede`,
      `rebaixo`, `escareado`, `ponta`...).
- [x] Rosca cosmética: círculo tracejado no diâmetro nominal na entrada do furo roscado.
- [x] Testes: M8 broca 6,75 (≈6,8), M8 fino 7,0; passagem M8 normal Ø9,0; rebaixo M8
      Ø15 × 8,6 (DIN 974-1; o Ø13 citado antes era o da cabeça); volumes do furo passante,
      cego com ponta, rebaixado, padrões e espelho.
- [x] Padrão linear (1 ou 2 direções: x, y, z, linha, eixo ou face plana), padrão circular
      (eixo x/y/z, linha, eixo ou face cilíndrica; espaçamento igual) e espelhar (plano ou face
      plana) das operações escolhidas (nomes ou clique numa face da operação). Cópias fora
      da peça viram aviso.
- [x] BUG-017: filete/chanfro de esboço com duas linhas ou o ponto do canto já selecionados
      aplica direto (pede o raio); na ferramenta Filete a prévia do arco aparece no canto sob o
      mouse.

### Fase 6: filete, chanfro e casca (≈ 6 h)
- [x] Filete e chanfro em arestas retas e circulares entre faces planas e cilíndricas
  (convexa corta, côncava acrescenta; "face:" = todas as arestas da face).
- [x] Casca com espessura constante e faces removidas (para dentro ou para fora).
- [x] Teste: volume do filete de um cubo dentro de 0,5% do valor analítico (`TestBlend3D`).
- [x] Interface: botões Filete/Chanfro/Casca, arestas clicáveis, lista de itens, prévia.
- Limites: arestas entre faces curvas (cilindro-cilindro, cone), arco circular parcial e
  cantos com três filetes (sem concordância esférica: as ferramentas se cruzam como no
  "canto em mitra"). A ferramenta encosta nas faces só nos anéis de tangência (a booleana
  BSP não aguenta faces quase paralelas).

### Fase 7: desenho 2D e tolerâncias (≈ 10 h)
- [ ] Folhas A4 a A0 (ISO 5457 / NBR 10068) com legenda: título, material, escala, autor,
      data, tolerância geral ISO 2768.
- [ ] 1º diedro (NBR 10067, padrão) e 3º diedro opcional.
- [ ] Vistas: 3 vistas padrão, vista do modelo, projetada, seção A-A (total, meia, alinhada),
      detalhe, auxiliar, interrompida e corte parcial.
- [ ] Linhas ISO 128 (contorno, oculta, centro, hachura), linhas e marcas de centro automáticas.
- [ ] Cotas ISO 129 / NBR 10126, importadas do modelo ou criadas no desenho.
- [ ] Tolerâncias por cota (±, bilateral, limites, ajuste ISO 286 H7/g6... com desvios pela
      tabela), tolerâncias geométricas ISO 1101 com referências e acabamento Ra (ISO 1302).
- [ ] Desenho associativo: mudar a peça atualiza as vistas.
- [ ] Saída DXF e PDF.
- [ ] Teste: Ø20 H7 dá +0,021/0; Ø20 g6 dá −0,007/−0,020.

### Fase 8: OpenCascade (opcional, ≈ 10 h ou mais)
- [x] `mcad_occt` (DLL/SO com API C); STEP ler/gravar, filete e casca gerais
      (`multicad_occt.pas`, carga dinâmica; `MULTICAD_KERNEL=pascal` desliga).
- [x] Linux: `occt/build_linux.sh` com `libocct-*-dev` (CI compila e testa com OCCT).
- [x] Win64: `occt/build_win64.sh` (OCCT 7.6.3 estático com MinGW, uma DLL só, 28 MB) e
      `bin/mcad_occt.dll` no instalador (`build_release.ps1` e `multisuite.iss`).
- Limites: inclinação na extrusão, recorte por superfície inclinada e tampas do recurso
  fino viram ferramenta poliédrica (facetas); o núcleo Pascal continua como reserva.

## Critério de pronto (primeira entrega, fases 0 a 4)
1. Modelar um suporte: base 80 × 50 × 10 mm, dois furos Ø8 (padrão), um corte retangular e um
   ressalto revolucionado.
2. Mudar a cota da base de 80 para 100 mm e ver a peça reconstruir sem erro, com os furos no
   lugar.
3. Exportar STL que o MultiSlicer abre; volume dentro de 0,5% do valor analítico.
4. Salvar, fechar e abrir o `.mcad`: mesma árvore, mesmos Ids, mesmo sólido.
5. Navegar como no SolidWorks: Ctrl+1..8, F, cubo de vistas, estilos e seção dinâmica.
6. O STL exportado chega em pé no MultiSlicer (orientação Y→Z).
7. Testes passando no Linux (GTK2) e no Win64 (Wine).

## Riscos
- **Nomes estáveis de faces:** é o ponto mais delicado de qualquer CAD paramétrico. Mitigação:
  rótulo pela operação de origem, e operação marcada com erro (sem quebrar o arquivo) quando a
  referência some.
- **Robustez da CSG em malha:** faces coplanares e arestas coincidentes geram lixo numérico.
  Mitigação: tolerância, solda de vértices, testes de malha fechada em toda booleana e o
  adaptador OCCT como saída.
- **OpenGL no Wine e em placas antigas:** pipeline fixo 2.1 e alternativa por *software*.
- **Convergência do solver:** partir da posição atual, amortecimento LM e detecção de conflito
  pelo posto do jacobiano.
- **Tabelas de normas:** valores errados em roscas e ajustes geram peças que não montam.
  Mitigação: tabelas em arquivo de dados, conferidas contra as normas e com testes de valores
  conhecidos.
- **Linhas ocultas no desenho 2D:** custo alto em peças grandes. Mitigação: cálculo por
  arestas visíveis com z-buffer e cache por vista.
- **Escopo:** o SolidWorks tem décadas de trabalho. A entrega cobre peças prismáticas e
  torneadas; superfícies livres, chapas metálicas e soldas ficam fora.
