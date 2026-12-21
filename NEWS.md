# MultiSuite — Notas de Lançamento / News

## [Em desenvolvimento]

- **MultiArm — tradutor de comandos e equipamento real**: a sintaxe do firmware Doctor virou o
  padrão de comandos do MultiArm, e um tradutor converte cada comando para o protocolo de outros
  braços (prontos: Doctor, padrão MultiArm, SSC-32 e G-code; o usuário cria os seus no **Editor
  de comandos**, junto com comandos próprios com argumentos). A página Script edita, abre, salva,
  traduz e converte scripts em sequência. A etapa Conexão lista só equipamentos reais (Doctor e
  braço serial com tradutor); a simulação virou uma opção separada, e habilitar o braço real pede
  a confirmação do operador. O Doctor do catálogo agora segue o firmware: 3 servos e pinça no
  servo 4. Interface do MultiArm traduzida nos 11 idiomas da suíte.
- **MultiArm** (novo, primeira versão): aplicativo da MultiSuite para programar processos de
  manipulação e montagem com braços robóticos. Catálogo de robôs (braço Doctor de 4 servos e
  perfis didáticos articulado de 6 eixos, SCARA e cartesiano), conexão pelo driver de teste da
  biblioteca CHATGPT, operação manual das juntas e da garra, ensino de posições, sequência
  `.marm` com execução completa, repetida ou passo a passo, PARAR/Esc e prévia do roteiro
  Pascal. Só simulação: nenhum driver físico e nenhum perfil que libere movimento real.
  Visão, IA, scripts e simulador 3D seguem a fila em `multiarm/docs/tasks.md`.
- **MultiProject**: menu **IA** com *Configurar IA...* (provedor, modelo e chave da biblioteca
  CHATGPT, com teste de conexão), *Gerar tarefas com IA* com nova tentativa automática quando a
  resposta vem fora do contrato e **O que faço agora?** (Ctrl+F1): próximo passo, riscos e
  ajustes de duração a partir do estado do projeto.
- **MultiProject + MultiCNC**: a máquina avisa o fim do trabalho. O MultiCNC grava o resultado
  ao terminar, parar, falhar ou enviar para a impressora de resina, e o MultiProject conclui a
  tarefa de fabricação sozinho quando o arquivo executado é o mesmo da tarefa. Pacotes de resina
  (.zip, .cxdlpv4) passaram a ser verificados como artefato.
- **MultiCAD**: *Modelar peça por IA* já abre com a descrição e a especificação da tarefa do
  MultiProject.
- **MultiCAM**: lê a peça 3D (STL/OBJ) e usina o que ela tem de verdade: contorno externo real com
  pontes, furos (furação ou esvaziamento conforme a fresa), recortes passantes, bolsões de fundo
  plano (inclusive com degrau) e faceamento do material excedente. Cada operação pode ser
  desmarcada; superfícies inclinadas ou curvas são avisadas.
- **MultiCAM**: aberto pelo MultiProject, lê as medidas da peça exportada do MultiCAD e a
  especificação da tarefa e grava o G-code direto no arquivo da tarefa, no padrão da suíte.

## [0.22] — 19/12/2026 ([Setup 022](docs/SETUP_022.md))

- **MultiCAD**: **Desenho 2D** (aba Arquivo/Exportar): folha A4 ou A3 com as vistas frontal,
  superior e lateral esquerda no 1º diedro (ABNT), a isométrica, cotas gerais e carimbo
  (título, material, escala, data), gravada em SVG ou DXF.
- **MultiCAD**: **Nervura** na aba Operações: um esboço aberto vira uma parede com a espessura
  escolhida, simétrica ao plano do esboço, que cresce até encontrar a peça (com ou sem o
  OpenCascade); opção de inverter o sentido.
- **MultiCAD**: **Inclinação** (ângulo de saída) na aba Operações: as faces escolhidas giram a
  partir de um plano neutro (face plana), pelo OpenCascade; opção de inverter a direção.
  Filete e chanfro em arestas curvas e gerais já eram feitos pelo OpenCascade.
- **MultiCAD**: **importação de outros CADs**. *Importar CAD...* lê STEP, IGES e BREP (pelo
  OpenCascade) e malhas STL, OBJ, PLY, OFF e 3MF (com giro de Z para cima; viram sólido pelo
  OpenCascade). *Importar DXF em esboço...* traz desenhos 2D (linhas, arcos, círculos,
  polilinhas com arcos, elipses, splines e blocos, em mm ou polegadas) para um esboço.
  Formatos fechados (SolidWorks, Inventor, CATIA, Creo/NX, Parasolid, DWG) recebem a
  orientação de exportar STEP/DXF no programa de origem. A ponte `mcad_occt` ganhou
  `mcad_cad_read` (IGES/BREP).
- **MultiCAD**: ferramentas de esboço Filete, Polígono, Rasgo, Estender, Elipse, Spline,
  Deslocar, Espelhar e Converter entidades; Eixo de referência; Ressalto por loft; momentos de
  inércia nas propriedades de massa; janela Equações e variáveis. Removido o solver de
  restrições duplicado.
- **MultiCNC**: **impressoras de resina pela rede (Wi-Fi)**. Além do pendrive, o MultiCNC
  envia o arquivo nativo para Creality HALOT (R6, ONE PLUS, SKY, MAGE, MAGE PRO), Elegoo
  Saturn 4 Ultra (SDCP) e Prusa SL1S (PrusaLink), com teste de conexão, busca na rede (Elegoo),
  andamento do envio e opção de iniciar a impressão. IP, senha e tipo de conexão ficam salvos
  no equipamento. Detalhes e limitações em [docs/IMPRESSORAS_RESINA.md](docs/IMPRESSORAS_RESINA.md).
- **MultiCNC**: **arquivo nativo da Creality HALOT (.cxdlpv4)** gravado direto do pacote do
  MultiSlicer, sem HALOT BOX: *Export printer file*, cópia já convertida para o pendrive e
  conversão automática antes do envio por Wi-Fi. Ainda não impresso numa HALOT real: confira a
  primeira peça.
- **MakeRouter**: **V-Carve** (fresa V com profundidade pela largura da forma, para
  letreiros), com fundo plano na profundidade máxima e **Limpeza do V** opcional (bolsão com
  fresa reta ligado ao V-Carve). **Importação DXF/SVG** na etapa 2 Desenho. A lista de formas
  passou a aceitar seleção múltipla de verdade.

---

## [0.20] — Setup 020 (08/12/2026)

- **MultiCAD 0.0.9.1**: **Ressalto/Base varrido** e **Corte varrido**. Um perfil
  fechado percorre um caminho de linhas e arcos (cotovelos, tubos curvados, alças).
  O perfil vem de um esboço (círculos concêntricos = tubo) ou do **Perfil circular**,
  só com diâmetro e diâmetro interno. Avisa quando o perfil passa do raio da curva.
  Exemplo em `multicad/examples/cotovelo.mcad`.
- **MultiPhysics 0.2.2**: escoamento externo 3D (CFD) e gráficos de resultado.
- Mantém as impressoras de resina (MSLA) e os demais recursos do Setup 019.

[Instalador e rastreabilidade](docs/SETUP_020.md).

---

## [0.19] — Setup 019 (07/12/2026)

- **Impressoras 3D de resina (MSLA)**: catálogo de 18 modelos (Creality HALOT-R6,
  HALOT-ONE/ONE PLUS/SKY/MAGE/MAGE PRO e LD-002H; Elegoo Mars/Saturn; Anycubic
  Photon Mono; Phrozen Sonic; Prusa SL1S) e 6 tipos de resina.
- **MultiSlicer 0.1.0.2**: etapa 8 Resina (MSLA) com camadas em imagem, suavização,
  hastes e jangada automáticas, prévia da camada e pacote ZIP (PNG + run.gcode).
- **MultiCNC 0.1.0.8**: tipo de máquina Resin 3D Printer (MSLA), conferência do pacote
  contra a impressora e cópia para o pendrive.
- **MultiCAD**: modelar peça por IA (Meshy ou Tripo, por texto ou imagem), com controle
  de compatibilidade e diagnóstico no log.
- **MultiPhysics 0.2.1**: STL, histórico desfazer/refazer, documentos `.mphys` e
  gerenciador CalculiX verificado (SHA-256, rollback e teste antes de ativar).
- **MultiPhysics 0.2.2**: escoamento externo 3D (túnel de vento virtual, Lattice
  Boltzmann) com trajetórias, cortes, pressão na superfície e Cd (ESTIMATIVA);
  gráficos de resultado com cabeçalho do estudo, legenda graduada, setas de fixação
  e carga, contorno da forma original e componentes UX/UY/UZ.
- **Atualizador Windows**: verificação de novas versões pelas GitHub Releases.

[Instalador e rastreabilidade](docs/SETUP_019.md).

---

## [0.18] — Setup 018 (01/11/2026)

- **MultiCNC 0.1.0.7**: aba Calibração para ajuste manual da mesa pelos quatro
  cantos, com distância da base de 2 mm, margens X/Y de 5 mm e altura de
  movimentação configurável (padrão e mínimo de 10 mm).
- Navegação por próximo canto, canto anterior e finalizar; elevação de Z antes
  de mover X/Y, espera pela controladora e bloqueio dos demais movimentos.
- Corrigido o início após homing Marlin em posições X/Y negativas, como
  X −3 e Y −10: a primeira elevação movimenta somente Z.
- Corrigidos textos com acentos corrompidos nas configurações e mensagens.
- Inclui **MultiCAD 0.0.9.0**, com roscas, engrenagens e variáveis.

[Instalador e rastreabilidade](docs/SETUP_018.md).

---

## [0.17] — Setup 017 (31/10/2026)

### MultiCAD 0.0.9.0: rosca, engrenagens, revolução e variáveis

- **Rosca real em hélice** (externa e interna, ISO 60°): medida automática pela face
  (diâmetro do pino ou broca do furo), tabela M2 a M24 ou personalizada, rosca esquerda,
  comprimento e início, **folga radial para impressão 3D**; termina antes de ombros e
  fundos de furo.
- **Engrenagens**: cilíndrica externa, interna (anel) e cremalheira, com dentes retos,
  helicoidais ou espinha de peixe; perfil evolvente, correção do perfil, folga, furo com
  chaveta e posição por plano/ponto. O painel mostra diâmetros e distância entre centros.
- **Revolução**: eixo escolhido com o clique (linha do esboço, aresta reta, eixo ou face
  cilíndrica) e ícone próprio.
- **Medidas com conta e variáveis**: `35-10mm`, cotas com nome (`aresta=25`) e referências
  `Esboço1.aresta`, `Cubo.aresta`, `[Ressalto-Extrusão1].aresta`; mudar a variável
  recalcula esboços, profundidades e campos das operações.
- Ponte OpenCascade versão 2 (`mcad_occt.dll` recompilada, booleana sem unificar faces).
- Instalador Win64 com os 14 aplicativos; 120 testes de console aprovados.

[Instalador e rastreabilidade](docs/SETUP_017.md).

---

## [0.16] — Setup 016 (22/10/2026)

### MultiProject: integração, sugestões e modelos

- Integração com arquivos das ferramentas, contexto `.task.json`, `--new`/`--task` no
  MultiCAD e MakePCB e verificadores de entrega com acompanhamento de alterações.
- Regras A01 a A08 propõem fabricação, compra, montagem, validação, liberação e
  fechamento. Aceitar e recusar sugestões em lote é um único passo de desfazer.
- Origem de cada tarefa e deduplicação, inclusive após recusar uma proposta.
- Liberação antes da fabricação configurável por projeto; revisão por reprovação sem ciclos.
- Modelos Peça impressa, Placa eletrônica e Motor DC, com IDs novos ao criar o projeto.
- Exemplo Motor DC gerado pelas regras: 15 tarefas e 21 vínculos, com as entregas de arquivos.
- Folha de processo de torno em Markdown e checklist da montagem física a partir do manual MultiAssembly.
- Guia rápido, modelos, exemplos e capturas incluídos no pacote e na documentação offline.
- Compilação Win64 dos 14 aplicativos e 119 testes de console aprovados (1 integração separada).

[Instalador e rastreabilidade](docs/SETUP_016.md).

---

## [0.15] — Setup 015 (21/10/2026)

### 🗂️ MultiProject: gestão de projetos mecânicos e eletrônicos (novo)
- **Objetivo dividido em tarefas** com EAP: peça (MultiCAD), eletrônica (MakePCB), montagem (MultiAssembly), validação (MultiPhysics), impressão 3D, router, corte e arte laser, torno, placa, montagem física e teste.
- Cada tarefa com descrição curta e longa, **especificação técnica** e **especificação funcional** (critérios de aceite).
- **Grafo de tarefas** com vínculos TI/II/TT/IT e latência, cadeias e paralelismo, ciclo recusado com o caminho.
- **Caminho crítico** com calendário padrão e feriados do Brasil, restrições, data limite, margens e avisos.
- Vistas **Gantt**, **Rede**, **Quadro** e **Equipe** no padrão da suíte, exemplo do motor DC e novo grupo **PLANEJAR** na bandeja.
- **Recursos e conflitos**: pessoas, máquinas (importadas do MultiCNC) e materiais atribuídos às tarefas, máquina compatível com o tipo da tarefa, **superalocação** com o recurso, o período e as tarefas, **nivelamento** e limpeza do nivelamento.
- Referência funcional: Microsoft Project (requisitos em `multiproject/docs/REQUISITOS.md`).

---

## [0.14] — Setup 014 (19/10/2026)

### 🧪 MultiPhysics: simulação física de verdade
- **FEM próprio** (tetraedros TET4/TET10) para análise **estática**, **térmica**, **termomecânica** e **modal**, com reações, fator de segurança e massa efetiva. Conferido contra soluções analíticas: flecha de viga 0,6%, frequência 0,4%, aleta térmica 0,01%.
- **Fidelidade sempre visível**: ENGENHARIA só com estudo de convergência de malha (< 5%); o resto sai como ESTIMATIVA.
- **Montagem do MultiAssembly**: o botão MultiPhysics abre a montagem direto; peças, geometria, fixos, gravidade e contatos colados entram sozinhos.
- **Interface nova** no padrão da suíte: 10 etapas, vista 3D com mapa de cores, deformada e modos animados, seleção de face pelo clique, cálculo em segundo plano com Cancelar, relatório HTML, CSV e VTK (ParaView).
- **CalculiX opcional** para comparação (deck `.inp`, execução e leitura do `.frd`).
- **Sistema e máquina**: motor DC com indutância e controle PI, CNC virtual com rampa, curva de torque, homing e falhas; circuitos por netlist SPICE; atmosfera ISA; flutuação com calado e altura metacêntrica.
- Exemplos em `models/multiphysics` e manual em `multiphysics/docs/MANUAL.md`.

---

## [0.13] — Setup 013 (18/10/2026)

### 🌟 Destaques da Versão 0.13

O **LaserArt** ganha recursos pensados para corte e gravação a laser: caixa com encaixes, pontes no corte, estimativa de potência e novos efeitos de imagem. O **LaserPCB** estima potência pelo laser e grava um gabarito de teste de material.

---

### 📦 LaserArt: caixa com encaixes (finger joint)
- Botão **Caixa com encaixes...** na barra superior: medidas internas ou externas, espessura do material, largura do dente, compensação de kerf e com ou sem tampa.
- Gera as 5 ou 6 faces lado a lado na mesa, na camada atual em modo Linha. Os dentes de faces vizinhas se complementam e cada canto pertence a uma face só.
- O kerf alarga os dentes e estreita as fendas; depois do corte as medidas voltam ao nominal. Teste `laserart/tests/test_laserart_box.lpr` confere a parede inteira em 3D.

### 🔥 LaserArt: corte, potência e imagem
- **Pontes no corte** por camada Linha (largura e distância), para a peça não cair da chapa.
- **Estimar potência pelo laser...**: potência, velocidade e passadas pelos W do laser, material e espessura.
- **Foto recorte (estêncil)**, retícula de jornal, gravura riscada e esboço nas imagens; texto inclinado e em arco; engrenagem por módulo; nova camada/excluir camada na lista.

### 🔌 LaserPCB e MakePCB
- **LaserPCB:** estimativa de potência pela potência óptica do laser e espessura do cobre; **gabarito de teste de material** (grade potência × passadas); menu de componentes.
- **MakePCB:** travar componente, menu de contexto com clique direito e galeria atualizada.

---

## [0.12] — Setup 012 (17/10/2026)

### 🌟 Destaques da Versão 0.12

O **MultiAssembly** passa a mostrar as peças com geometria real e a unir peças clicando em faces, furos e eixos, no estilo do SolidWorks Composer. O setup instala a biblioteca de 135 componentes 3D.

---


### 🔩 MultiAssembly: componentes com aparência real
- **Vista mecânica 3D:** as peças deixam de ser caixas. Cilindros, tubos, cones, setores, prismas com perfil e decalques (furos, LEDs) são desenhados com sombreamento, brilho especular, rotação e ordenação por face.
- **Biblioteca ampliada de 50 para 135 componentes** com dimensões de norma/datasheet: perfis V-Slot 2020–4040 e C-Beam, parafusos DIN 912/ISO 7380/ISO 10642/DIN 933, porcas, arruelas, T-nuts, rolamentos (608, 625, 623, 6000, 6205, F623, LM8UU/LM8LUU/LM12UU), mancais KP08/KFL08/BK12/BF12/SK/SCS, guias MGN12H e HGR15 com carros, fusos T8 e SFU com castanhas, NEMA 17/23/34, DC 775, motorredutor, spindles 500 W e 1,5 kW, laser 10 W, acoplamentos, polias e correias GT2, rodas V-Slot, drivers TB6600/DM542/A4988/DRV8825/TMC2209, controladoras grblHAL/FluidNC/Arduino CNC Shield, ESP32, fontes, inversor VFD, relé, sensores, ventoinhas e conectores.
- **Formas por tipo:** peças sem geometria (projetos antigos e componentes criados no programa) recebem uma forma coerente com o tipo; projetos antigos recuperam a geometria pelo arquivo de origem.
- **Formato:** bloco `geometry` documentado em `models/components/README.md`, gerado por `tools/components/generate_components.py`.

### 🧩 MultiAssembly: Unir Peças por face, furo e eixo (estilo SolidWorks Composer)
- Clique na face/furo/eixo da peça que se move e na referência da outra: a união é sugerida (Inserir, Concêntrico, Coincidente, Distância, Paralelo) e mostrada em prévia antes de confirmar.
- Realce da referência sob o mouse (contorno da face, eixo tracejado, círculo do furo e normal), inverter lado, girar 90° e distância pelo teclado.
- Relações por referência salvas no projeto e reaplicadas pelo solver; teste automatizado `multiassembly/tests/test_mates.lpr`.

---

## [0.11] — Setup 011 (15/10/2026)

### 🌟 Destaques da Versão 0.11

A versão 0.11 traz avanços significativos na experiência de impressão 3D da suíte com a atualização do **MultiSlicer 0.1.0.1**, introduzindo seletores de marca e modelo tanto para equipamentos quanto para filamentos comerciais com parâmetros térmicos reais de fábrica, além de persistência de ajustes de preenchimento.

---

### 🖨️ 1. MultiSlicer: Impressoras 3D por Marca e Modelo (Etapa 1)
- **Seleção Direta:** O painel lateral da Etapa 1 agora oferece seletores rápidos de **Marca da impressora** e **Modelo**, consultando o catálogo integrado (`multislicer_machines`).
- **Marcas Suportadas:** Creality (Ender-3, Ender-3 V2, S1, V3 SE, CR-10, Ender-5 Pro), Prusa Research (MK3S+, MK4, Mini+), Anycubic (Mega S, Kobra Neo, Chiron), Elegoo (Neptune 3 Pro/Plus, 2S) e Artillery (Sidewinder X2).
- **Criação de Perfil a partir do Modelo:** Com um clique no botão *"Criar perfil a partir do modelo..."*, o usuário gera um perfil nomeado e cadastrado com dimensões da mesa (X, Y, Z), tipo de extrusora (Bowden ou Direta), diâmetro de bico e filamento, velocidades e G-code inicial/final.
- **Persistência:** A Marca e o Modelo selecionados são lembrados na próxima vez que o software for aberto.

---

### 🧵 2. MultiSlicer: Catálogo Comercial de Filamentos (Etapa 3)
- **Catálogo Especializado (`multislicer_filaments`):** Base de dados com marcas e linhas consagradas no mercado brasileiro e internacional:
  - **Voolt3D:** PLA Premium, PLA High Speed, PLA Silk, ABS Premium, PETG Premium, TPU 95A, ASA.
  - **3D Fila:** PLA EasyFill, PLA Standard Puro, ABS Premium+, ABS Alta Fluidez, PETG XT, PETG High Speed, TPU Flex, ASA.
  - **eSun:** PLA+, ePLA-HS, ABS+, PETG, eTPU-95A, eASA.
  - **Creality:** CR-PLA, Hyper PLA, Ender-PLA, CR-ABS, CR-PETG, CR-TPU.
  - **Sunlu:** PLA+, ABS, PETG, TPU 95A.
  - **Prusament:** Prusament PLA, Prusament PETG, Prusament ASA.
  - **Genérico:** Padrões industriais para PLA, ABS, PETG, TPU e ASA.
- **Seleção Dinâmica por Tipo (Polímero):** O usuário escolhe o tipo de plástico e a interface filtra instantaneamente as marcas e modelos compatíveis.
- **Aplicação Automática de Temperaturas:** Bico na 1ª camada, bico nas demais camadas, mesa aquecida na 1ª camada e demais camadas são configurados de acordo com a ficha técnica de cada material, otimizando adesão e acabamento sem tentativa e erro.
- **Persistência:** A escolha do filamento é salva automaticamente em `multislicer.json`.

---

### 🧱 3. MultiSlicer: Preenchimento Salvo para o Próximo Uso (Etapa 4)
- **Infill Memorizado:** O percentual de preenchimento configurado na Etapa 4 (seja no modo Recomendado via barra deslizante ou no modo Personalizado) é automaticamente persistido para as próximas sessões.
- **Edição Flexível:** O valor salvo serve de ponto de partida e pode ser facilmente ajustado a qualquer momento de acordo com a resistência exigida para a peça.

---

### 📦 4. Instalador e Qualidade
- **Setup 011 Oficial:** Gerado e testado para Windows x64 em `setup/setup_multcnc_011.exe` e `bin/setup_multcnc_011.exe`.
- **Validação de Testes:** 98 testes de console e integração executados e aprovados.
- **Manifestos Rastreáveis:** `setup/build-manifest-011.json` e `setup/qa-tests-011.json` acompanham o lançamento com hashes SHA-256 no arquivo `setup/SHA256SUMS`.
