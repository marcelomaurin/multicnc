# MultiPhysics 0.2.2 — manual do usuário

O MultiPhysics simula fisicamente uma montagem antes de fabricar: deformação e tensão (estrutural), temperatura (térmica), dilatação (termomecânica), frequências naturais (modal), escoamento de ar ou água em volta da peça (CFD), o comportamento de um sistema eletromecânico no tempo, uma CNC virtual, circuitos e flutuação. Ele **não comanda a máquina real**: isso é do MultiCNC.

Todo resultado mostra a **fidelidade**:

| Rótulo | Quando aparece |
|---|---|
| **ENGENHARIA** | Análise por elementos finitos (FEM) com malha sem elementos invertidos e estudo de convergência com variação menor que 5% entre a malha pedida e uma 1,5 vez mais grossa. |
| **ESTIMATIVA** | Convergência não verificada ou acima de 5%, modelos reduzidos (sistema, CNC, fluido, flutuação) e todo escoamento (CFD). |
| **VALIDADO** | Nunca é atribuído pelo programa: exige comparação com ensaio ou referência. |

Os exemplos citados abaixo ficam em `documentation/models/multiphysics` na instalação (no código-fonte, `models/multiphysics`).

## 1. A janela

- **Cabeçalho:** nome do programa e, à direita, o selo do último resultado (análise e fidelidade).
- **Ao abrir:** só **Novo teste** e **Abrir teste**.
- **Novo teste:** escolha um dos 14 tipos, depois a data, a descrição e os arquivos usados. Alguns tipos trazem um exemplo pronto.
- **Lateral esquerda:** as etapas do teste escolhido, e só elas. Verde é etapa cumprida, azul cheio é a atual e branco ainda está preso por uma etapa anterior.
- **Barra de cima:** Novo teste, Abrir, Salvar, Desfazer, Refazer e Documento.
- **Centro:** a vista 3D, a placa ou o gráfico, e o registro embaixo.
- **Direita:** o painel da etapa atual.
- **Rodapé:** situação, **Voltar** e **Avançar**. Na etapa do cálculo, Avançar vira **Analisar** ou **Simular**; na última, **Documento**. Se faltar algo, o programa fica na etapa e diz o que falta.

| Tipo de teste | Etapas depois de Dados do teste |
|---|---|
| Resistência de peça, Montagem com contatos, Térmica, Termomecânica, Vibração | Peças, Contatos (com mais de uma peça), Materiais, Fixações e cargas, Malha, Análise, Resultados |
| Fadiga e corrosão | Material e ambiente, Carga repetida, Vida útil |
| Escoamento 3D | Peças, Malha, Fluido, Túnel de vento, Resultados |
| Arrasto e empuxo | Fluido, Corpo e cálculo |
| Flutuação | Peças, Materiais, Malha, Fluido, Flutuação |
| Motor e controle | Fonte e motor, Ensaio |
| Máquina CNC | Máquina, Programa, Verificação, Falhas e homing |
| Placa eletrônica | Placa e programa, Ligações, Rodar o programa |
| Circuito (netlist) | Netlist, Resultado |

Na vista 3D: arraste com o botão esquerdo para girar, com o direito para deslocar, use a roda para aproximar, clique numa face para selecioná-la. Os botões Iso, Superior, Inferior, Frente, Trás, Esquerda e Direita mostram cada lado da peça, e as quatro setas giram 15 graus por clique. Ajustar centraliza.

Unidades na tela: mm, MPa, °C, N, W. No arquivo do projeto (`.mphys`, JSON) tudo é SI (m, Pa, N).

## 2. Fluxo de uma análise FEM

1. **Peças** — adicione peças (caixa, cilindro, tubo, perfil L) ou **Importar montagem (.massembly)** do MultiAssembly. Posição e rotação em mm e graus. Peças que se tocam viram **contatos colados** (botão Detectar contatos).
2. **Materiais** — escolha o material da biblioteca (25 materiais) e ajuste E, Poisson, densidade, condutividade, dilatação e escoamento.
3. **Cargas e fixações** — escolha o tipo, a peça e a face (ou clique na face na vista 3D) e informe o valor:
   - Fixação (graus X, Y, Z), Deslocamento prescrito (mm), Força total (N, repartida pela área), Pressão (MPa, positiva empurra para dentro), Gravidade (m/s²);
   - Temperatura (°C), Fluxo de calor (W/m²), Convecção (h em W/m²K e temperatura ambiente), Potência dissipada na peça inteira (W).
   A face pode ser só o nome (`xmin`, `lateral`, `lado0` — vale em todas as primitivas da peça) ou o nome completo `PECA/primitiva/face`.
4. **Malha** — tamanho dos elementos em mm, TET10 (recomendado) e estudo de convergência. Gerar malha mostra nós, elementos e qualidade.

   **Peça do MultiCAD (`.mcad`):** a malha segue a forma do desenho, com furos, rasgos, curvas e paredes inclinadas, e fica mais fina em volta de furos e cantos internos. O programa sugere um tamanho para o primeiro cálculo levar segundos; diminua para ganhar precisão. Se a malha ficar mais de 2% diferente do volume do desenho, ou se o tamanho pedido for pequeno demais para a peça, o resultado avisa. Peça com a superfície aberta é calculada como bloco maciço, com aviso. Projeto salvo antes de 29/12/2026 guarda o bloco: importe o `.mcad` de novo.
5. **Análise** — número de modos (na vibração) e solver: **FEM próprio** ou **CalculiX (ccx)** se instalado.
6. **Resultados** — gráfico (deslocamento resultante URES ou componentes UX, UY, UZ, von Mises, fator de segurança, temperatura, modos), deformada com escala automática ou manual e contorno tracejado da forma original, setas verdes nas fixações e vermelhas nas cargas, animação dos modos, resumo com máximos, reações, frequências e massa efetiva. No canto da vista: modelo, estudo, tipo de gráfico e escala de deformação; à direita, a legenda com 11 valores. Exporta CSV, o documento do estudo (PDF ou HTML) e VTK para o ParaView.

## 3. Simulações passo a passo

### S1 — Viga em balanço (estrutural estática)
Exemplo `viga_balanco.mphys` (ou **Novo teste → Resistência de peça** com o exemplo pronto): viga de aço 200 × 10 × 20 mm, engastada na face `xmin`, 100 N para baixo na face `xmax`.
1. Avance até **Análise** e clique em **Analisar**.
2. Resultado esperado: flecha máxima ≈ 0,201 mm (teoria de vigas com cisalhamento: 0,2016 mm), von Mises ≈ 15 MPa no meio do vão (pico de ≈ 32 MPa no engaste, concentração da fixação rígida), fidelidade ENGENHARIA (variação entre malhas ≈ 0,1%).

### Ensaio de flexão, com força variável e ruptura

1. **Novo teste > Resistência de peça.** Em **Materiais**, confira **Escoamento** e **Ruptura**. Deixe 0 na ruptura se não souber.
2. Em **Fixações e cargas**, no quadro **Ensaio de flexão**, escolha biapoiada, multiapoiada ou um apoio (engastada), a força em N e a distância da ponta até o apoio.
3. Com **Força onde a peça mais flete** marcado, a força vai ao meio (na engastada, à ponta; na multiapoiada, ao meio do primeiro vão). Desmarque para digitar a posição.
4. **Força variável** mostra a curva e as forças de escoamento e de ruptura. Clique em **Montar ensaio** e avance até **Resultados**.

Na etapa **Resultados**, embaixo da peça, a lista **Gráfico do ensaio** traz:

- **Força x flexão**, em N e mm, com o fim do ensaio, o escoamento e a ruptura marcados;
- **Esforço em cada apoio** (barras), **Esforço nos apoios x força** e, no engaste, **Momento nos apoios x força**;
- **Flecha**, **Esforço cortante**, **Momento fletor** e **Tensão** ao longo da peça, com os apoios e as forças no lugar;
- **Fator de segurança x força**.

As setas passam de um gráfico a outro, **Ampliar** aumenta e **Exportar CSV** salva os pontos. Os gráficos ao longo da peça só aparecem quando ela tem forma de viga e a força a flexiona; senão, o programa diz o motivo. O documento leva todos.

Para pôr um apoio ou uma força onde quiser, use o quadro **Marcar na peça**: escolha **Apoio fixo**, **Rolete** ou **Força**, gire a peça e clique no lugar, em qualquer face, inclusive a de baixo. O botão fica ligado para marcar vários; clique nele de novo para parar.

Para montar à mão, inclua uma condição por vez: em **Onde se aplica**, escolha face inteira, ponto ou linha, e clique na peça para marcar o ponto. Fixe só o eixo da força para fazer um rolete.

As forças de escoamento e de ruptura são ESTIMATIVA: a conta é linear. Um metal dúctil costuma dobrar e aguentar mais antes de quebrar.

### S2 / S3 — Suporte de motor (térmica e termomecânica)
Exemplo `suporte_motor_termico.mphys`: perfil L de alumínio com um motor de aço colado que dissipa 20 W, base a 25 °C, convecção de 10 W/m²K com o ar a 25 °C.
1. Teste **Térmica**: mapa de temperatura do motor ao suporte.
2. Teste **Termomecânica** com o mesmo arquivo em Arquivos usados: a mesma temperatura entra como carga de dilatação na análise estrutural (com a base parafusada).

### S4 — Frequências naturais (modal)
Teste **Vibração (modal)** com a viga, 4 modos. Esperado: 1º modo ≈ 204,6 Hz (flexão na direção fina; teoria 203,8 Hz), 2º ≈ 406 Hz (flexão na direção alta, 2 × o 1º), massa efetiva do 1º modo ≈ 61% em Y. Marque **Animar** para ver o modo.

### S5 — Peças coladas
Duas peças que se tocam (ou se sobrepõem) com um contato na etapa Contatos se movem juntas: as faces encostadas e os volumes sobrepostos são amarrados, sem atrito e sem separação. Primitivas da mesma peça (corpo e eixo de um motor, por exemplo) são sempre coladas. Sem contato, uma peça sem fixação própria fica solta e o cálculo é recusado com a mensagem "estrutura sem fixação suficiente".

### Montagem do MultiAssembly
No MultiAssembly, o botão **MultiPhysics** salva a montagem e abre o MultiPhysics com ela. Também é possível abrir `cnc_demo.massembly` em Peças → Importar montagem. A importação traz peças, geometria, posições, material sugerido, componentes fixos, gravidade e contatos detectados. Confira materiais e fixações antes de resolver (no exemplo, fixe a face `zmin` da peça `FRAME`).

### S6 — Motor e controle
Informe fonte, motor, carga e controlador em **Fonte e motor**; em **Ensaio**, clique em Ligar. O gráfico mostra tensão, corrente, velocidade, temperatura e PWM. **Causar** põe uma falha com o motor rodando (fonte pela metade, eixo pesado, sensor solto, PWM preso). **Perdas -> termica** abre um teste térmico com o calor do motor naquele instante. ESTIMATIVA.

### S7 — Máquina CNC
Em **Máquina** informe curso, zero da peça, velocidade, aceleração e torque de cada eixo; em **Programa**, abra o G-code. A **Verificação** mostra o caminho dentro do curso, o tempo e cada linha com erro ou aviso (fora do curso, velocidade, torque). **Falhas e homing** move os eixos com defeitos. Nada é enviado para a máquina real. ESTIMATIVA.

### S8 — Circuito (netlist)
Elementos `R`, `C`, `L`, `V` e `I` (DC, SIN, PULSE, AC), `D`, `Q`, `M`, `E`, `S` e `.model`. Uma análise por vez: `.tran passo fim`, `.dc fonte início fim passo` ou `.ac dec pontos início fim`; `.probe` escolhe os nós. Na frequência, o gráfico sai em dB e graus. Exemplos: `filtro_rc.cir` e `retificador.cir`.

### Fadiga e corrosão
Dá a vida pela curva S-N (Basquin), com média de Goodman, dano de Miner e perda de espessura por corrosão. Ruptura e limite de fadiga são sugestões: confira na ficha do material. ESTIMATIVA.

### S9 / S11 — Arrasto e empuxo
Em **Fluido** escolha Ar, Água ou Vácuo, a velocidade e a altitude (atmosfera ISA até 20 km). Em **Corpo e cálculo** informe área, Cd, volume e massa: saem pressão dinâmica, arrasto, potência, peso e empuxo. Acima de Mach 0,3 o programa avisa. ESTIMATIVA, não é CFD.

### S13 — Escoamento externo (CFD, túnel de vento virtual)
Use o exemplo pronto (cilindro de 100 mm em ar a 2 m/s) ou a sua montagem:
1. **Fluido** — fluido, altitude e velocidade.
2. **Túnel de vento** — direção (±X, ±Y, ±Z), resolução (64 é o padrão; 96 a 128 dá mais detalhe e demora mais) e folga dos lados. **Simular** roda em segundo plano e pode ser cancelado.
3. **Resultados** — gráficos:
   - **Trajetórias (velocidade / pressão)**: linhas de corrente que saem de uma grade a montante do corpo, coloridas pelo campo; a esteira aparece como linhas azuis atrás do corpo.
   - **Corte: velocidade / pressão**: plano normal a X, Y ou Z na posição escolhida (%).
   - **Pressão na superfície**: sobrepressão na face frontal (vermelho), sucção nas laterais (azul).
   O resumo traz a força do fluido no corpo, o Cd na direção do escoamento, o bloqueio da caixa e os números de Reynolds físico e da grade. O VTK grava a grade inteira (velocidade, pressão, células sólidas) para o ParaView; o CSV grava a pressão nos nós da superfície.

Como funciona: método de Lattice Boltzmann (D3Q19, colisão BGK com turbulência de submalha Smagorinsky) numa grade de cubos em volta da malha; as células dentro dos tetraedros são parede. A entrada e as laterais impõem a velocidade do escoamento livre, a saída fixa a pressão de referência, e a pressão mostrada é relativa à média da face de entrada. O resultado é a média dos últimos passos (a esteira oscila).

Limites (por isso é sempre ESTIMATIVA): a grade não resolve a camada limite; com ar ou água reais o Reynolds simulado é bem menor que o físico, então o padrão do escoamento é qualitativo e o Cd é indicativo; com folgas laterais de 0,8 corpo o bloqueio fica perto de 15% e eleva pressão e arrasto (o resumo avisa acima de 10%); escoamento incompressível (até Mach 0,3); sem transferência de calor nem acoplamento com a estrutura. O resumo mostra o Cd medido e o corrigido para ar livre (Maskell). Num cubo, com grade grossa, o teste automático mede 2,04 e corrige para 1,24 (referência 1,05).

### S10 — Flutuação de um casco
Exemplo `casco_flutuacao.mphys` (caixa de madeira 1 × 0,4 × 0,3 m): teste **Flutuação**. O programa acha o calado em que o empuxo iguala o peso, o centro de empuxo e a altura metacêntrica GM (inclinação pequena em torno de X): GM > 0 é estável. O gráfico mostra o braço de endireitamento até 180° e o ângulo em que o casco vira.

## 4. CalculiX (opcional)

O CalculiX (ccx) é um solver FEM gratuito que serve de comparação. Ele não vem no instalador. Baixe em calculix.de (ou pelo pacote bConverged/PrePoMax no Windows), informe o executável na etapa **Análise** (fica guardado) ou na variável `CALCULIX_EXE`, e escolha o solver CalculiX. O MultiPhysics escreve o mesmo modelo em `.inp` (malha, materiais, contatos como `*EQUATION`, cargas), executa o ccx e lê o `.frd`.

## Documento do estudo

No fim de qualquer tipo de teste, clique em **Documento** e em **Criar documento**. O programa monta tudo sozinho: conclusões, dados informados, imagens da peça e do resultado, gráficos, tabela de resultados, limites do cálculo e registro do solver. Sai em PDF; na janela de salvar dá para escolher HTML. O PDF usa o Edge ou o Chrome do computador; sem nenhum dos dois, sai em HTML.

**Análise por IA (opcional):** vem desmarcada. Marcada, a IA configurada no MultiCAD (mesmo serviço e mesma chave) recebe só o texto do estudo, sem imagens nem pastas, depois da sua permissão. O texto dela fica numa parte separada, com aviso, e os números que não estão no estudo são apontados. As conclusões do programa não dependem da IA.

## 5. Arquivos

| Extensão | Conteúdo |
|---|---|
| `.mphys` | Teste (JSON, SI): tipo, data, descrição, arquivos usados, campos das etapas, peças, geometria, materiais, condições, contatos, ambiente e configurações. |
| `.massembly` | Montagem do MultiAssembly (importação). |
| `.csv` | Resultado por nó ou séries temporais. |
| `.pdf` ou `.html` | Documento completo do estudo, num arquivo só, com as imagens dentro. |
| `.vtk` | Malha e campos para o ParaView; no escoamento, a grade com velocidade, pressão e células sólidas. |
| `.inp` / `.frd` | Entrada e resultado do CalculiX. |

## 6. Limites desta versão

- Elementos de lados retos: cilindros são aproximados por polígonos (erro de volume de ≈ 1% com 32 segmentos).
- Contato só colado (sem atrito, sem separação); material linear elástico; pequenos deslocamentos.
- Geometria por primitivas (caixa, cilindro/tubo/cone/setor, prisma) ou por peça `.mcad` do MultiCAD. STL solto ainda não vira malha.
- Fluido, sistema, CNC e flutuação são modelos reduzidos (ESTIMATIVA); o escoamento 3D (CFD) é qualitativo, sem camada limite nem acoplamento térmico ou estrutural (ver S13).
- Modelos muito grandes ficam lentos (o solver direto é escolhido pelo menor custo; acima do limite de memória usa gradiente conjugado).

## 7. Conferência automática

Os testes de console em `multiphysics/tests` (Central de Testes da suíte) conferem o FEM contra soluções analíticas (barra, viga, parede térmica, aleta, tensão térmica, frequências, massa efetiva), o contato colado, a importação da montagem, o projeto `.mphys`, o CalculiX (deck e leitor), circuitos, modelos de sistema, flutuação e o escoamento externo (`test_cfd`). Para rodar: `powershell -ExecutionPolicy Bypass -File multiphysics\tests\run_all.ps1`.

## Eixo virtual (PF1)

Escolha **Novo teste > Eixo virtual**. O exemplo pronto reproduz a conta de referência da ficha PF1; não são especificações de um motor comercial.

1. **Dados:** identifique o teste e descreva os dados reais ou estimados.
2. **Eixo e carga:** escolha fuso ou correia, informe dimensões, massa, inclinação, atrito e força de corte, rendimento, inércia e curso. O desenho é esquemático. O botão de atrito preenche 5 N apenas como exemplo didático, não como medição.
3. **Motor:** informe o torque de retenção, inércia, passos por volta e curva de torque. Selecione N m, N cm ou kgf cm para o torque parado e todos os pontos da curva. Cole uma linha por ponto, no formato `rpm;torque`, começando a 0 rpm e com rotações crescentes. Sem curva, informe a velocidade de eixo sem torque; o programa usa uma reta, identificada como estimativa. O botão de exemplo apenas preenche os dados do caso da ficha.
4. **Movimento:** posição inicial, destino, velocidade, aceleração, micropasso e intervalo temporal. A previsão de tempo é ideal (perfil triangular/trapezoidal), antes de eventuais perdas de passos.
5. **Resultado:** a simulação ocorre em segundo plano, sem comunicação física. Cancelar descarta o resultado parcial; Simular repete. Os gráficos têm o mesmo eixo de tempo: posição real tracejada, posição comandada contínua, velocidade real média de 20 ms, torque pedido/disponível. O cursor inspeciona os três gráficos, e a linha vermelha indica a falha. A comparação em cinza é do ensaio anterior guardado na sessão. O documento inclui posição real final, passos perdidos, duração e risco de queda. Quando o ensaio alternativo a metade da velocidade passa, é possível testá-lo com o botão.

O modelo é **ESTIMATIVA**, não valida resistência ou segurança física: não modela corrente, ressonância, elasticidade, temperatura ou queda efetiva da carga. O eixo pode estolar e a posição real deixa de acompanhar o comando. Em movimento inclinado, não interprete a posição congelada como garantia de sustentação. Nenhum comando é transmitido à máquina.
