# LaserPCB — Tutorial: placa 50 x 50 mm com LED, resistor e borne

Este tutorial mostra, passo a passo, como criar no **LaserPCB** uma placa de circuito impresso simples: um **LED** aceso por uma fonte ligada a um **borne de parafuso**, com um **resistor** limitando a corrente. No fim, a placa é validada, vista em 3D e o G-code fica pronto para gravar no laser.

![Placa pronta na vista 3D](img/tutorial_led/00_capa_3d.png)

## O circuito

O circuito é uma única malha:

- **Borne (+)** → **resistor** → **anodo do LED (+)**
- **Catodo do LED** → **borne (−)**

| Ref. | Componente na biblioteca | Grupo | Função |
|---|---|---|---|
| TB1 | Borne 2 vias (passo 5,08 mm) | Conectores | Entrada da alimentação |
| R1 | Resistor 0.4 pol (1/4 W, 10,16 mm) | Resistores | Limita a corrente do LED |
| D1 | LED 5 mm (passo 2,54 mm) | Diodos e LEDs | Indicador luminoso |

**Valor do resistor:** R = (V da fonte − V do LED) / corrente. Exemplo: fonte de 5 V, LED vermelho (2 V) e 15 mA → (5 − 2) / 0,015 = 200 Ω, use **220 Ω**. Com 12 V, use cerca de **680 Ω**.

## As cinco etapas do LaserPCB

À esquerda da janela ficam as etapas do trabalho, sempre nesta ordem:

1. **Placa** — tamanho e camadas de cobre.
2. **Posicionar componentes** — escolher na galeria e colocar na placa.
3. **Trilhas** — dizer o que se liga e rotear as trilhas.
4. **Camadas e laser** — processo, potência e velocidade de cada camada.
5. **Validar e gerar** — conferir tudo e gerar o G-code.

## Passo 1 — Criar a placa de 50 x 50 mm

1. Na etapa **1 Placa**, clique em **Criar / configurar placa**.
2. Em **Modelo da nova placa**, deixe **Face simples — cobre Top (em cima)**.
3. Digite **Largura 50** e **Altura 50** (mm).
4. Clique em **Criar placa**.

![Janela Placas com 50 x 50 mm](img/tutorial_led/01_placas_50x50.png)

A placa aparece no centro da tela. Em **Camadas e furos** surgem o **Contorno da placa** e o **Cobre Top**, e abaixo da lista aparece "Placa 50,00 x 50,00 mm".

![Placa criada](img/tutorial_led/02_placa_criada.png)

## Passo 2 — Posicionar os componentes

1. Clique na etapa **2 Posicionar componentes**. A galeria aparece à direita, com os componentes **em grupos** (Resistores, Capacitores, Diodos e LEDs, Conectores…). Clique no título de um grupo para abrir ou fechar.
2. Para achar mais rápido, use **Buscar componente**. Digite **Borne 2** e clique no card **Borne 2 vias**.
3. Clique na placa, do lado esquerdo, para colocar o **TB1**. Aperte **Esc** para parar de colocar cópias.

![Busca pelo borne na galeria](img/tutorial_led/03_busca_borne.png)

4. Repita com **Resistor 0.4** (coloque no centro, mais acima; vira **R1**) e com **LED 5 mm** (à direita, mais abaixo; vira **D1**).

![Os três componentes na placa](img/tutorial_led/04_componentes.png)

**Dicas da etapa:**

- Arraste um componente para movê-lo.
- **R** gira 90 graus e **Del** exclui o componente selecionado.
- O **+** desenhado ao lado do LED marca o **anodo** (o pad quadrado).

## Passo 3 — Ligações e trilhas

Primeiro dizemos ao programa **quais terminais se ligam**; depois ele desenha as trilhas.

1. Clique na etapa **3 Trilhas** e no botão **Ligar terminais**.
2. Clique no terminal **+ do borne** (pad quadrado) e depois no **primeiro terminal do resistor**. Aparece uma linha tracejada: é a ligação ainda sem trilha.
3. Ligue o **segundo terminal do resistor** ao **anodo do LED (+)**.
4. Ligue o terminal **− do borne** (pad redondo) ao **catodo do LED** (pad redondo).

![Ligações definidas (linhas tracejadas)](img/tutorial_led/05_ligacoes.png)

**Atenção:** a linha tracejada é reta e pode passar por cima de outro pad no desenho. O que vale é o pad onde ela **termina**. Se ligar errado, use **Desfazer**.

5. Clique em **Rotear automaticamente**. O quadro mostra **Roteadas: 3 | Pendentes: 0**.

![Trilhas roteadas](img/tutorial_led/06_roteado.png)

6. Clique em **Verificar trilhas**. A mensagem deve ser **"Circuito valido: sem violacoes de largura, folga ou ligacoes pendentes."**

![Verificação das trilhas](img/tutorial_led/07_verificar.png)

**Largura minima / nova trilha** (padrão 0,8 mm) e **Folga minima** (padrão 0,5 mm) controlam a espessura das trilhas e a distância entre cobres. Para o laser, folgas de 0,5 mm ou mais são seguras.

## Passo 4 — Camadas e laser

Clique na etapa **4 Camadas e laser**. A tabela no topo lista as camadas de gravação:

| Camada | O que faz |
|---|---|
| **C01 Isolação do cobre** | O laser grava um contorno em volta das trilhas e pads, separando o cobre do resto da placa. |
| **Marcar furos** | Marca o centro de cada furo para guiar a broca. |
| **Serigrafia Top** | Desenho dos componentes (opcional). |
| **Contorno da placa** | Corte do contorno (opcional). |

A chave **Saída** liga ou desliga a gravação de cada camada. Onde aparecer **calibrar** em vermelho, faltam potência e velocidade:

1. Selecione a camada **C01** e confira que o **Processo** é **Isolação do cobre**.
2. Informe **Potência laser (%)** e **Velocidade calibrada (mm/min)** do seu laser. No exemplo: **24%** e **300 mm/min**. A **Potência calibrada (S)** é calculada sozinha (S 240).
3. Faça o mesmo na camada **Marcar furos**.

![Camadas calibradas](img/tutorial_led/08_camadas.png)

**Valores do seu laser:** 24% e 300 mm/min são só exemplo. Use os valores testados no seu equipamento (veja **Tabela de referências** e **Estimar pela potência do laser…** na mesma etapa). Mais abaixo, em **Máquina**, ficam o **diâmetro calibrado do feixe** (ex.: 0,1 mm) e a **resolução raster** (ex.: 0,05 mm).

## Passo 5 — Validar e gerar o G-code

1. Clique na etapa **5 Validar e gerar** e depois em **Validar**.
2. O indicador deve mostrar **Trabalho válido** e "Pronto para gerar G-code". O resumo traz o tamanho do corte e o tempo estimado (no exemplo: 159 mm, cerca de 32 segundos). O contorno azul em volta das trilhas é o caminho do laser.

![Trabalho válido](img/tutorial_led/09_validado.png)

3. Clique em **Gerar G-code** e escolha onde salvar o arquivo.
4. Clique em **Abrir no MultiCNC** para levar o G-code à máquina. A conexão, o enquadramento e a execução são feitos no MultiCNC.

## Vista 3D da placa

Antes de gerar, clique em **Vista 3D** no rodapé para ver a placa montada.

| Ação | Como fazer |
|---|---|
| Girar | Arrastar com o botão esquerdo |
| Mover | Arrastar com o botão direito (ou Shift + esquerdo) |
| Zoom | Roda do mouse, ou botões **+** e **−** |
| Enquadrar | Duplo clique, ou botão **Enquadrar** |
| Vistas prontas | Inicial, Isométrica, Superior, Inferior, Frontal, Lateral |
| Acabamento | Cobre nu (laser / caseira) ou máscara verde, azul, preta, vermelha, branca |
| Imagem | **Salvar imagem...** grava um PNG |
| Fechar | **Esc** |

![Vista 3D com máscara verde](img/tutorial_led/10_vista3d_verde.png)

![Detalhe em cobre nu](img/tutorial_led/11_vista3d_zoom.png)

## Problemas comuns

| Mensagem | Causa e solução |
|---|---|
| **CAM vazio: nao ha cobre na face…** | A face selecionada não tem trilhas nem pads. Troque Top/Bottom em **Camada da placa** ou coloque os componentes nesta face. |
| **CAM vazio** com processo "Preencher camada" | A camada escolhida para preencher está vazia. Para isolar trilhas, use o processo **Isolação do cobre**. |
| **Defina as ligacoes entre terminais…** | Faltam as ligações do passo 3 (**Ligar terminais**). |
| **calibrar** em vermelho | Falta informar potência e velocidade da camada (passo 4). |
| Ligação no pad errado | Use **Desfazer** na etapa 3 e ligue de novo, terminando no pad certo. |

## Resumo rápido

1. **Placa** → Criar / configurar placa → Face simples Top → 50 x 50 → Criar placa.
2. **Posicionar** → buscar e colocar Borne 2 vias, Resistor 0.4 pol e LED 5 mm.
3. **Trilhas** → Ligar terminais (+ → R → LED+, LED− → −) → Rotear automaticamente → Verificar trilhas.
4. **Camadas e laser** → Isolação do cobre → potência % e velocidade de cada camada com saída.
5. **Validar e gerar** → Validar → Vista 3D → Gerar G-code → Abrir no MultiCNC.
