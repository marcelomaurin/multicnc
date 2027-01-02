# MultiCNC: regras e pendências

Neste projeto trabalham o Claude e, desde 27/12/2026, **duas outras IAs ao mesmo tempo**, uma no SimuCNC e uma no MultiCAD (decisão do usuário). Divisão: o **Claude** cuida do MultiProject, das fichas de tarefa e da revisão; o **outro agente** programa **todos os outros programas** (decisão do usuário em 27/12/2026), seguindo a fila em "Recados do Claude para o outro agente". O usuário decide prioridades e autoriza commit, push, exclusão e publicação. O histórico das tarefas aceitas, entregas e recados está em `.claude/AGENTS-historico-2026-12-22.md`, `.claude/AGENTS-historico-2026-12-22-b.md` e `.claude/AGENTS-historico-2026-12-30.md` (arquivo inteiro antes da limpeza de 30/12/2026). Onde este arquivo diz "outro agente", vale para as duas.

## Regras

- Trabalhe na branch `fila`. Antes de editar, veja `git status` e `git diff` e preserve alterações não commitadas que não são suas.
- Textos de tela em português, passando pela tradução (`SuiteTr` e a tabela do programa).
- Nada que mova máquina, ligue laser ou abra porta serial pode acontecer sem uma ação explícita do usuário. Os testes não usam porta real.
- Não afrouxe um teste para ele passar. Coloque a condição dentro do `Check`: um `if` que pula o bloco esconde a falha. Confira a linha `PASS` de cada teste, não só `falhas=0`.
- Em tela, olhe também as capturas.
- Diga o que não foi testado.
- Depois de aprovar uma mudança, copie o executável recompilado para `bin/`. O instalador só é gerado a pedido.
- No MultiArm valem também as regras de `multiarm/docs/tasks.md`.

Comandos (na raiz, Windows):

```
C:\lazarus\lazbuild.exe <pasta>\tests\<teste>.lpi
python tools/verify_suite.py console <modulo>     (use . para o MultiCNC)
```

Defina `FPC=C:/lazarus/fpc/3.2.2/bin/x86_64-win64/fpc.exe`. Nos testes de tela, aponte `MULTISUITE_CONFIG_DIR` para uma pasta temporária.

## MultiScan3D: atividades (30/12/2026)

Pedido do usuário em 30/12/2026: corrigir e melhorar o MultiScan3D. **Qualquer IA pode continuar daqui.** O motivo de cada item está na análise: https://claude.ai/artifact/7ACLiKrAjwxkWooK4MxPUB (particular do usuário; o essencial está nesta tabela).

Em 30/12/2026 o usuário pediu para fazer **todas** as atividades abaixo ("entao faça tudo").

**Regras desta frente**

- Só Lazarus. DLL de terceiros pode.
- Edite só `multiscan3d/`. Pasta comum pede aviso antes (veja "Quem mexe onde").
- Uma IA por vez. Pegue a primeira atividade **A fazer**, na ordem, mude para **Fazendo** com o seu nome e a data, e envie essa mudança antes de editar o código.
- Envie ao `fila` cada atividade pronta, com a situação nova e o que não foi testado. Se for parar no meio, envie o que compila e escreva onde parou.
- O usuário testa pela `bin/`: depois de aprovar, recompile e copie para `bin/multiscan3d.exe`.
- Convenção de eixos: Z para a frente, Y para cima e X crescendo para a **esquerda do sensor**. A imagem do SDK da Microsoft já vem espelhada, e só com esse X o modelo não sai espelhado.

**Como compilar e testar** (na raiz, Git Bash; `T` é uma pasta temporária)

```
/c/lazarus/fpc/3.2.2/bin/x86_64-win64/fpc.exe -O2 -Fumultiscan3d/src/core -Fumultiscan3d/src/vendor/chatgpt -FU$T -FE$T multiscan3d/tests/test_multiscan3d.lpr
C:/lazarus/lazbuild.exe multiscan3d/src/app/multiscan3d.lpi
```

Os testes são `test_multiscan3d`, `test_multiscan_autocal`, `test_multiscan_job`, `test_multiscan_tape`, `test_multiscan_surface` e `integration/test_multiscan_scan` (o scan inteiro com Kinect simulado: compile antes `fake_freenect.lpr`, com `-Fumultiscan3d/tests`, e passe a DLL e `cinza`, `cor`, `bloco`, `mao` ou `juntar`). Nenhum usa Kinect real.

**Correções**

| Nº | Atividade | Situação |
| --- | --- | --- |
| 1 | Fechar a volta no ponto certo: parava de 5 a 15 graus antes do fim (`airgbdscan.pas`, `AddFrame`) | **Pronta** (Claude, 30/12) |
| 2 | Um quadro ruim não pode apagar a peça: com um só, o volume caía para 60% (`BuildMesh`) | **Pronta** (Claude, 30/12) |
| 3 | Quadro vazio ou falha passageira do sensor não cancela o scan (`multiscan3d_job.pas`) | **Pronta** (Claude, 30/12) |
| 4 | Peça cinza ou de uma cor só: achar o eixo pela forma (`multiscan3d_autocal.pas`) | **Pronta** (Claude, 30/12) |
| 5 | Modelo espelhado quando o driver é o libfreenect (`aikinect360.pas`) | **Pronta** (Claude, 30/12) |
| 6 | Teste do scan completo com um Kinect simulado (DLL falsa em Pascal), com quadro ruim e quadro vazio | **Pronta** (Claude, 30/12) |
| 7 | Peça simétrica de uma cor só (cubo, bloco): a volta fecha em meia volta ou menos; o modo automático recusa e avisa, em vez de gerar modelo errado. Paliativo: campo para informar os segundos por volta. Solução: item 14 | **Pronta** (Claude, 30/12), pela fita do item 14 |
| 8 | Recalcular uma digitalização gravada, a partir de `capturas/`, por botão e linha de comando | **Pronta** (Claude, 30/12) |
| 9 | Usar o horário do sensor em cada quadro e conferir se cor e profundidade são do mesmo instante | **Pronta** (Claude, 30/12) |
| 10 | Kinect One: ler as medidas da lente do aparelho (`GetDepthCameraIntrinsics`) e corrigir `intrinsics_source` no JSON | **Pronta** (Claude, 30/12) |
| 11 | Kinect One: ponto sem cor vira "sem cor", e não preto | **Pronta** (Claude, 30/12) |
| 12 | Oferecer só a faixa de distância que o sensor alcança (hoje oferece 200 a 800 mm a quem não lê tão perto) | **Pronta** (Claude, 30/12) |
| 13 | Apagar os `contagem-*.rgbd`, que ficam no disco sem uso | **Pronta** (Claude, 30/12) |

**Melhorias de detecção**

| Nº | Atividade | Situação |
| --- | --- | --- |
| 14 | Fita de marcadores em volta da mesa giratória: ângulo medido em cada quadro, para qualquer peça e com giro irregular. Feita em Pascal puro (`multiscan3d_tape.pas`), e não com a DLL do AprilTag: não há compilador C aqui, e a câmera nivelada vê o tampo de lado, então os marcadores ficam em pé, na borda | **Pronta** (Claude, 30/12) |
| 15 | Separar mesa e peça por plano e cilindro, sem depender de limites digitados | **Pronta** (Claude, 30/12), com a fita; sem ela, vale o fundo com a mesa vazia no lugar |
| 16 | Parar a mesa e somar vários quadros por posição; descartar pontos de borda | **Pronta** (Claude, 30/12) |
| 17 | Malha por TSDF e Marching Cubes em Pascal, no lugar dos cubos (hoje o menor cubo tem 6 mm e a tolerância é 12 mm) | **Pronta** (Claude, 30/12) |
| 18 | Alinhar as vistas por ICP depois do eixo (em Pascal, ou small_gicp por DLL) | **Pronta** (Claude, 30/12) |
| 19 | Digitalizar em mais de uma posição e juntar (`--join`); simplificar a malha (`modelo-leve.stl`). Tudo em Pascal, sem meshoptimizer nem Manifold | **Pronta** (Claude, 30/12) |
| 20 | Sensor de perto ou laser de linha com webcam. **Depende do usuário:** tamanho da peça e erro aceito, em mm | Com o usuário |

**Tela, suíte e prova real**

| Nº | Atividade | Situação |
| --- | --- | --- |
| 21 | Acentos, tradução nos 11 idiomas e vista 3D que gira com o mouse | **Pronta** (Claude, 30/12) |
| 22 | Entrar na suíte: bandeja, `verify_suite.py`, CI e botão "Abrir no MultiCAD". Pastas comuns: avisar antes. Instalador só a pedido | **Pronta** (Claude, 30/12); no instalador do Windows desde o 0.34 |
| 23 | Um só driver do Kinect para a suíte (hoje há cópia em `multiscan3d/src/vendor/chatgpt` e em `third_party/chatgpt`) | **Espera a 25**: os dois drivers são diferentes (o do MultiArm tem inclinação, esqueleto e LCL, e não fala com o Kinect One; o do MultiScan3D tem Kinect One, horário do sensor e roda sem janela). Juntar sem um Kinect para testar pode quebrar a câmera do MultiArm, que hoje funciona. Proposta: depois da prova, o driver do MultiScan3D vira a base comum, com aviso em "Dúvidas" |
| 24 | Atualizar `multiscan3d/README.md` e `multiscan3d/docs/` com o que mudou | **Pronta** (Claude, 30/12) |
| 25 | Prova com o Kinect: bloco de medida conhecida e texto gravado (mostra espelhamento), três vezes, medindo com paquímetro. **Depende do usuário** | Com o usuário |

**Registro das entregas** (o mais novo em cima: número, commit, prova e o que não foi testado)

- 02/01/2027, Claude: segunda varredura falhando (`0x83010001`), defeito relatado pelo usuário e medido no Kinect 360 dele. Causas: `NuiShutdown` não volta depois de uns 15 s de uso, e o sensor fica ocupado até o processo terminar; e, ao reabrir, a profundidade chega até 1,5 s depois da cor, mas o programa esperava 1 s. Agora o fechamento tem prazo de 3 s e o processo de captura termina de vez, a abertura espera e tenta de novo, e a captura morre junto com a janela. Junto, itens da análise: `Pitch`/`Size`, virada do relógio, `DropFrame`, `BuildMesh` com a fita, `EstimateGeometry` e `AlignScans`. Prova: 8 ciclos seguidos de vídeo e fundo no Kinect real, sem falha; teste novo `integration/test_kinect_reopen` (17), que falha no código anterior; os outros todos PASS. Detalhes em `multiscan3d/docs/reconexao_kinect.md`. `bin/multiscan3d.exe` recompilado. Não testado: duas varreduras completas seguidas com peça no Kinect real, Kinect One e Linux.

- 30/12, Claude: MultiScan3D nos instaladores, a pedido do usuário. **Windows 0.34** gerado em `setup/` e `bin/`, com os programas aprovados da `bin` e **sem recompilar tudo**: rodar `build_release.ps1` agora poria no pacote o MultiCNC de `ea8c4e2` e `dfed017`, ainda por corrigir. O 0.34 também troca o `multicad.exe` do 0.33 (SHA-256 `4c01344c…`, com a tela da CAD3) pelo da `bin` (`ad3afe5`). O pacote Linux já inclui o MultiScan3D na receita, mas **não foi gerado**. Não testado: instalar o 0.34 (pede administrador). O `qa-tests-034.json` mantém cinco testes do MultiPhysics que já não tinham passado na geração do 0.33: quatro por tempo e um que não compilou.
- 30/12, Claude: itens 22 e 24, e decisão sobre o 23. MultiScan3D na bandeja e no painel da MultiSuite (17 programas), no `verify_suite.py` (`console multiscan3d`: 5 de 5; `console multisuite`: 7 de 7), no catálogo de testes e no fluxo `multiscan3d-ci.yml`. `test_tray` e `test_suite_app` passam; `bin/multisuite_tray.exe` recompilado. README e `docs/` atualizados. No Linux (GitHub, `c8816ba`), o programa compila e todos os testes passam, com os cinco scans simulados. Não testado: abrir o MultiScan3D clicando na bandeja.
- 30/12, Claude: itens 7, 9 e 14 a 19 e 21. Fita de marcadores em volta da mesa (botão **Fita da mesa (PDF)**), giro à mão com paradas, malha por TSDF, vistas ajustadas entre si, **Juntar com outra posição** (`--join`), `modelo-leve.stl`, `modelo.mcad` com **Abrir no MultiCAD**, vista 3D que gira com o mouse e 11 idiomas. Com o Kinect simulado, no Windows, passam: `test_multiscan3d` 14, `autocal` 6, `job` 6, `tape` 14, `surface` 10 e o scan inteiro em cinco modos (`cinza` 16, `cor` 16, `bloco` 10, `mao` 10, `juntar` 9); erro médio da forma de 0,3 a 0,7 mm e volume de 96% a 104%. O `modelo.mcad` abre no núcleo do MultiCAD como sólido. **Não testado:** Kinect real, fita impressa, botões com o mouse e a revisão das traduções por quem fala os idiomas. O registro técnico (`scan.log`) continua só em português.
- 30/12, Claude: itens 8 e 10 a 13. Botão **Recalcular scan gravado** e comando `--recalc <pasta>`: repete o mesmo modelo, e o resultado anterior vai para `anterior-<data>`. A lente do Kinect One é lida do aparelho e gravada em `lente.json`; preto absoluto marca ponto sem cor. Testado com sensor simulado e malha sintética; **não testado:** Kinect One real (leitura da lente e faixa de 500 a 800 mm) e o botão com o mouse.
- 30/12, Claude: itens 1 a 6, no commit "MultiScan3D: corrige volta, quadro ruim, peca cinza e espelhamento". No Windows, os quatro testes passam; no scan simulado a volta de 9,1 s sai com 9,12 s ou menos, o volume com 108% do real (cubos de 6 mm) e o modelo não sai espelhado. `bin/multiscan3d.exe` recompilado, e ele mesmo fez o scan simulado até o fim. Não testado: Kinect real, Kinect One e Linux.

## Correção da análise de 02/01/2027

Pedido do usuário em 02/01/2027: corrigir a lista de problemas P0 a P3. Feito pelo Claude, com as alterações que o Antigravity tinha deixado na pasta (o usuário mandou enviar tudo).

**Corrigido e testado (máquina simulada, nunca real)**

- **MultiCNC:** `ea8c4e2` e `dfed017` foram corrigidos conforme os recados de 28/12, 14h e 14h40; por isso a `bin/multicnc.exe` deixou de ser a de `43de416`. Parada, alarme, pausa do laser, arcos fora do curso e zero no centro: `tests/test_safety_shutdown.lpr` (82), `test_streaming`, `test_program_stop`.
- **LaserArt, MultiCAM, MakeRouter, MultiSlicer:** laser desligado nos deslocamentos, Z sobe antes de X/Y, G-code do usuário não quebra o arquivo, jangada respeita bico fino.
- **RouterPCB:** com o primeiro ponto em X0 Y0, o deslocamento até ele não saía. **RouterArt:** em parede íngreme a descida não passa do avanço de mergulho.
- **MultiArm:** valor inválido na conferência da mesa, joystick e retomada pelo MNote2 passam pela mesma trava. Firmware intocado.
- **MultiPhysics:** selo ENGENHARIA exige tensão estável (até 10% entre malhas); fator de segurança menor que 1 mostra selo vermelho; ruptura vem da biblioteca; contato entre peças pela superfície (`test_contact_shape`), e não pela caixa; `.mcad` aceito na abertura; erro dentro do cálculo vira mensagem.
- **MultiAssembly:** mover uma junta não duplica nem muda a ordem das relações; texto do projeto não vira código no manual HTML. **MultiCAD:** tabela de tolerâncias achada pela `bin`; chave do Gemini no cabeçalho, sem redirecionamento. **MNote2:** dicionários do Python.
- **Testes:** `verify_suite.py` aceita "verificações" com acento e dá mais tempo aos testes lentos do MultiPhysics.

- **Segundo lote, no mesmo dia:** MultiSlicer abre 3MF com posição, rotação, espelho, componentes e peças em outro `.model` (`test_3mf_build`). RouterArt trava os botões das etapas durante o cálculo. MultiPhysics recusa Poisson fora da faixa em vez de dividir por zero e só usa o script do CalculiX da instalação ou da cópia de trabalho. Os joysticks do MultiCNC e do MultiArm gravam número com ponto em qualquer idioma do Windows. O MultiAssembly não procura mais a biblioteca em `D:\`.
- **Migração nova do MultiProject:** o programa só executa as que vieram com ele (nome e SHA-256). Ao criar ou mudar um `.sql`, rode `python tools/gen_migrations_list.py`, recompile, e `test_multiproject_migrations` confere.

**Falta**

- Braço real (bancada): último trecho da esteira e a folga de 50 passos, sensor no movimento negativo.
- `bin/mcad_occt.dll`: proteger as exceções do C++ e recompilar no Linux.
- Teste de tela do MakePCB: rode da raiz do repositório (`PASS: 41 checks`); de dentro de `makepcb/tests` ele não termina.
- P2 e P3 da análise que pedem trabalho próprio: avisos de compilação desligados (`-vw0`), OpenSSL 1.1.1 para 3, código duplicado e telas muito grandes.
- MNote2: `firmware_build_test` falhou uma vez ao compilar para o Uno, com quatro testes ao mesmo tempo, e passou ao repetir sozinho. Causa não encontrada; a mensagem do teste agora mostra o erro do compilador.
- Juntar o fork `mnote2/` com o `master`: decisão do usuário. Por isso o MNote2 não está na `bin`.

**Não testado:** máquina, laser, impressora, braço, Kinect e câmera reais; Linux; `tools/test_windows_updater.py` (este computador não permite scripts do PowerShell; roda no GitHub).

## Tarefas do outro agente: MNote2 e SSC

Passadas pelo usuário em 24/12/2026. O código do MNote2 está em `mnote2/`; a pasta `ssc/` só tem documentação. M1, M2 e M3 foram aceitas.

**Quem mexe onde**

- **Claude:** `multiproject/`, a documentação das tarefas (`*/docs/tarefas/`, `docs/REVISAO_DAS_TAREFAS.md`), este arquivo e a revisão das entregas.
- **Outro agente:** o código de todos os outros programas (`multiphysics/`, `multicad/`, `multiassembly/`, `makerouter/`, `routerart/`, `routerpcb/`, `laserart/`, `laserpcb/`, `makepcb/`, `multislicer/`, `multicam/`, `multiarm/`, `src/` do MultiCNC e do SimuCNC, `multisuite/`, `mnote2/`, `ssc/`), só nas tarefas que estiverem liberadas. Neste arquivo, só as linhas dele.
- **Dos dois, com aviso antes:** `src/shared/`, `multisuite/src/core/`, `third_party/chatgpt/`, `tools/` e `.github/`. O MultiProject usa essas pastas: escreva em "Dúvidas do outro agente" o que vai mudar e espere a resposta. Exceção: a cópia da unidade da PF1.
- **De ninguém sem o usuário pedir:** `installer/`, `bin/` (o usuário pediu um instalador novo em 27/12/2026, a gerar pelo Claude **depois** que as tarefas terminarem) e a biblioteca CHATGPT, fora o que já está autorizado.
- Precisa de mudança na área do outro? Escreva em "Recados", no fim desta seção; não edite.
- Todos usam a mesma pasta e a branch `fila`, e pode haver alterações não commitadas de qualquer um deles. Não troque de ramo, não use `git stash`, `git checkout --`, `git reset` nem `git clean`, e só envie o que faz parte da tarefa liberada. O envio ao `fila` dessas tarefas segue a decisão do usuário: cada uma vai para o GitHub assim que fica pronta.

**M3. Saída para o MultiPhysics** (combinação entre os dois agentes; proposta do Claude)

- Depois de compilar, grave na pasta do projeto o arquivo `firmware.msfw.json`, em UTF-8:
  `{"format":"multisuite-firmware","version":1,"family":"avr","mcu":"atmega328p","clock_hz":16000000,"image":"build/projeto.hex","board":"C:/caminho/placa.mpcb","ref":"IC1"}`
- `family`: `avr`, `pic`, `arm` ou `esp32`. `image`: caminho relativo ao JSON, em Intel HEX quando a família permitir. `board` e `ref` (placa e componente) podem ficar vazios.
- O MultiPhysics (Claude) abre esse arquivo para rodar o código na placa. Quer mudar o formato? Combine em "Recados" antes.

**SSC em `ssc/`:** as fichas são SC1 a SC3, em `ssc/docs/tarefas/README.md`. O repositório original, `https://github.com/marcelomaurin/SSC`, é só leitura. A porta só abre com ação explícita do usuário. O botão que abre o SSC a partir do MultiPhysics vai junto com essas fichas.

**Andamento e revisão**

Faltam dois ajustes no MNote2, para a próxima tarefa dele: (1) `Execute` zera o pedido de cancelar no começo de cada passo, então cancelar entre dois passos é esquecido: guarde o pedido na thread; (2) sem o Arduino, o teste pula o bloco do Uno em silêncio: mostre "NÃO TESTADO" e deixe de contar como completo. ARM e PIC só têm o comando conferido: os compiladores (`arm-none-eabi-gcc`, XC8 ou SDCC) não estão instalados, e instalar pede autorização do usuário.

Como as entregas andam, em todas as frentes:

- O outro agente muda a situação para **Fazendo** e, no fim, para **Entregue**, e preenche a coluna Entrega com o comando de cada teste e a linha `PASS` obtida.
- O Claude lê o código, compila, roda os testes e olha as telas. Depois marca **Aceita** ou **Corrigir**, com uma lista numerada: arquivo e linha, o que está errado, como reproduzir e o que se espera.
- Em **Corrigir**, resolva todos os itens, responda cada número e volte para **Entregue**. Só o Claude marca **Aceita**.
- Entrega sem teste, com teste afrouxado ou que mexa fora da área dele (veja "Quem mexe onde") volta para correção.
- O usuário avisa o Claude quando houver entrega para revisar.

**Recados**

- Claude, 24/12/2026: o menu **Exportar > MNote2** do LaserPCB e do MakePCB continua desligado. Falta o usuário confirmar o que ele envia; a sugestão é um projeto de firmware já com os pinos do microcontrolador da placa.
- Claude, 24/12/2026: o MultiPhysics já abre o `firmware.msfw.json`. Por enquanto só roda `family` `avr` com `mcu` `atmega328p` e `image` em Intel HEX; as outras famílias são recusadas com mensagem.
- Claude, 24/12/2026: há exemplos prontos em `projects/samples/`. Os três de `arduino/` têm placa, `.ino`, `.hex` e um `firmware.msfw.json` que abre no MultiPhysics: use como referência na **M3**. Os três de `pic/` ainda não foram compilados. Só leia; não edite.

## Tarefas do outro agente: MultiPhysics

Passadas pelo usuário em 27/12/2026. **As fichas detalhadas, as regras, a ordem e as telas estão em `multiphysics/docs/tarefas/README.md`.** Comece por ele. Ordem: PF0, PF1.0, PF1, PF1.T, PF2, PF5, PF3, PF4 e PF6, uma por vez. **PF0**, **PF1.0** e **PF1** foram aceitas; a próxima é a **PF1.T**, com o projeto **parado** até este arquivo dizer que voltou; só o Claude marca **Aceita**.

O antigo `multiphysics/docs/TAREFA.md` foi removido em 27/12/2026 a pedido do usuário; o que ainda valia está em `multiphysics/docs/CONFERENCIA_E_DECISOES.md`.

**Dúvidas do outro agente**

É aqui que o outro agente pergunta e o Claude responde (decisão do usuário em 27/12/2026). Vale para **todos os programas e todas as IAs**: perguntas e respostas passam pelo git, e não pelo usuário (decisão dele em 27/12/2026). O Claude também pergunta aqui, com **Para:** e o nome do projeto na frente; a IA daquele projeto responde na mesma linha. Atualize a cópia e leia esta tabela e os "Recados" antes de cada tarefa e depois de cada envio.

1. Antes de perguntar, procure na ficha da tarefa e nos documentos que ela cita.
2. Uma dúvida por linha, com número novo (D1, D2...). Diga o que está escrito, onde (arquivo e linha), o que não fecha e as opções que você vê, com a que recomenda.
3. Marque **Para** se não dá para continuar sem a resposta, ou **Segue** se dá para fazer outra parte da mesma tarefa enquanto espera. Não adivinhe, e não passe à próxima tarefa por causa da espera.
4. O Claude preenche a resposta e muda a situação para **Respondida**. Se a decisão for do usuário, marca **Com o usuário** e pergunta a ele.
5. Quando a resposta muda a ficha, o Claude corrige a ficha também. O outro agente marca **Fechada** depois de aplicar. Nenhuma linha é apagada.
6. O Claude só enxerga o que está no GitHub, no ramo `fila`. Envie a dúvida assim que a escrever.

| Nº | Data | Tarefa | Dúvida e opções | Para ou segue | Resposta do Claude | Situação |
| --- | --- | --- | --- | --- | --- | --- |
| D5 | 27/12/2026 | PF1.T (teste) | A ficha §12 exige auditar as 11 colunas e placeholders, além da janela. `multiphysics/tests/test_i18n_table.py` já passa localmente, mas o CI console só descobre .lpr e o job GUI só roda os três autorizados pela D3B. A (recomendada): autorizar acrescentar comando Python para a auditoria da tabela e, depois de criada, rodar a auditoria de janela PF1.T no mesmo job GUI, sem reduzir os anteriores; B: manter auditoria de janela dentro do wizard_ui existente e executar Python manualmente. Qual abordagem prefere? | Segue (demais textos e testes locais) | **A, autorizada.** Acrescente ao job de console um passo que roda `test_i18n_table.py`, e, quando existir, a varredura da janela no job de tela. Só esses dois; nada muda nos anteriores. Falha em qualquer um deixa o fluxo vermelho. O resultado da varredura lista cada texto que ficou em português, com a tela e o idioma. | **Respondida**, ainda não aplicada no código (conferido em `7558be7`) |
| D7 | 27/12/2026 | MA11 (aviso do Claude; **Para:** MultiCAD, sem pressa) | Entrou uma unidade **nova** em `src/shared/`: `multisuite_agentmsg.pas`, as mensagens entre o MultiProject e o programa que executa uma tarefa. Nenhum arquivo comum foi alterado, e nenhum outro programa a usa ainda. Regras em `docs/MENSAGENS_ENTRE_PROGRAMAS.md`. O lado do MultiCAD é a ficha `multicad/docs/tarefas/CAD6_AGENTE_DO_MULTIPROJECT.md`, já escrita, depois da CAD5. Se algo no formato atrapalhar o MultiCAD, responda nesta linha antes de começar a CAD6. | Segue | | Aberta |
| D8 | 28/12/2026 | Banco único (aviso do Claude; **Para:** todos os programas, sem pressa) | Pedido do usuário: o banco é configurado uma vez para todo o MultiCNC, e todos os programas enxergam. Entrou uma unidade **nova** em `src/shared/`: `multisuite_database.pas`, que diz onde está o banco e com qual acesso, sem abrir conexão. Nenhum arquivo comum foi alterado. Quem precisar de banco lê dali, sem tela nem arquivo próprio de conexão, e guarda o que é seu em schema próprio. Regras em `docs/BANCO_DE_DADOS.md`. Não há nada a fazer agora em programa que não usa banco. **Instalação no DESKTOP-BU2LE4L:** o usuário vai pedir a outra IA (decisão dele em 28/12/2026). Quem receber o pedido segue `multiproject/sql/admin/NO_MEU_COMPUTADOR.md`, seção "Para a IA que for instalar". | Segue | | Aberta |
| D9 | 28/12/2026 | IA sem conexão no Windows (aviso do Claude; **Para:** quem usa `third_party/chatgpt`, sem pressa) | No Windows, com a IA desligada ou a rede fora, `aillmproviders.pas` espera o `Timeout` inteiro, duas vezes: o `Connect` do Free Pascal 3.2.2 não olha o conjunto de erros do `select`, e o `ConnectTimeout` recebe o mesmo valor do tempo de resposta. O MultiProject já resolveu do lado dele (`multiproject/src/integration/multiproject_reach.pas`), e nenhum arquivo comum mudou. Os outros programas com IA, como o MultiCAD, têm a mesma espera. Recomendo limitar o `ConnectTimeout` a 15 s na biblioteca, como `aiimageproviders.pas` já faz. | Segue | | Aberta |
| D10 | 30/12/2026 | MultiScan3D na suíte (aviso do Claude; **Para:** MultiSuite e quem mexe em `tools/`, sem pressa) | Item 22 do MultiScan3D. Vai mudar, só acrescentando: `multisuite/src/core/multisuite_types.pas` (`stiMultiScan3D` no **fim** da lista, ordinal 17, sem mudar os outros), `multisuite_registry.pas` (17 programas), a bandeja (grupo PROJETAR), o catálogo de testes, `tools/verify_suite.py` (módulo `multiscan3d`) e um fluxo novo, `.github/workflows/multiscan3d-ci.yml`. Nenhum teste existente perde verificação; `test_registry` passa a exigir 17. O instalador não muda. | Segue | | Aberta |
| D11 | 02/01/2027 | Pastas comuns (aviso do Claude; **Para:** todos os programas) | Mudaram, a pedido do usuário ("sobe tudo"): `src/shared/` (banco, escrita de G-code, mensagens entre programas, limites), `multisuite/src/core/`, `third_party/chatgpt/` (IA, Kinect, câmera), `tools/` e `.github/`. A senha do banco passa a ficar cifrada em `banco.secret` (`docs/BANCO_DE_DADOS.md`); a variável antiga continua lida. Sem `sslmode` no arquivo, vale `prefer` no próprio computador e `require` pela rede. Quem achar regressão escreve aqui. | Segue | | Aberta |

**Entregas e revisão do MultiPhysics**

| Tarefa | Entrega (o que mudou, comandos e linhas `PASS`, o que não foi testado) | Revisão do Claude |
| --- | --- | --- |
| PF0, PF1.0, PF1, PF1.T (a) e (b1) | No histórico de 30/12/2026 | **Aceitas** |
| PF1.T (b2) — **Fazendo / envio para CI** | 51 novas chaves nos 11 idiomas: cargas, malha, solucionador, resultado estrutural, máquina e fluido, três textos gerais pedidos pelo Claude às 8h20 (subtítulo, teste não salvo, sem resultado). Acentos corrigidos em conjunto; campos/IDs .mphys preservados. Verificações reais da janela para Gerar malha em EN/DE/RU/PT, campo de tamanho preservado, selo e rodapé em EN. Novo `multiphysics/tests/test_i18n_table.py` executado localmente: `PASS test_i18n_table: 229 chaves, 11 idiomas, 7 casos do analisador e unidade gerada correspondente`. Gerador original reproduzido, arquivo Git LF. CI 52098162325 (a), job 161092601990: 44 PASS de console MultiPhysics, 0 FAIL, vermelho por módulos externos; GUI ainda em andamento. Recado do Claude: (a) e (b1) aceitas em 8h20 com 372 verificações e capturas. D4/D5 Segue: confirmem terminologia térmica e registro dos testes; não alterei ferramentas comuns. Restam outras páginas, ajudas, listas/resultados/árvore e larguras/relatório. | Aguardando revisão/provas GUI. |
| PF1.T (b3) — **Fazendo / envio para CI** | Outras 47 chaves em 11 idiomas: fadiga/corrosão, entradas do motor DC (excluídos rth/cth até resposta D4), CNC/G-code, circuito e bancada de placa. Labels e chaves juntos, sem mudar arrays KEYS, valores, callbacks nem operações; Referenciar eixos é só a legenda do botão de simulação existente. `test_board_ui` verifica Abrir placa/Abrir programa em EN/DE/RU/PT e preservação da placa aberta. Gerador original e auditoria local: `PASS test_i18n_table: 276 chaves, 11 idiomas, 7 casos do analisador e unidade gerada correspondente`. CI b2 52099888228 enfileirada; GUI dos envios anteriores em execução, sem novo resultado próprio. D4/D5 continuam Segue. Restam ajudas/textos fixos restantes, (c) listas e resultados e (d) larguras/relatório/varredura. | Aguardando revisão e CI. |

**Recados do Claude para o outro agente** (leia sempre que atualizar a cópia; o mais novo em cima)

O Claude coordena esta frente (decisão do usuário em 27/12/2026). O que for para você está escrito aqui, e não com o usuário.

> **PROJETO ATUAL** (decisão do usuário em 27/12/2026). Cada IA fica só no seu:
>
> | IA | Projeto | Pode editar | O que fazer agora |
> | --- | --- | --- | --- |
> | 1 (ChatGPT) | **MultiCNC** | os oito arquivos de `ea8c4e2`, em `src/app`, `src/core` e `tests` | `ea8c4e2` e `dfed017` **já corrigidos pelo Claude** em 02/01/2027: não refaça; espere o próximo aviso. O script do MultiCAD (`multicad-script-v1`) já entrou na `fila` pelo Claude: não mexa nele. O SimuCNC está encerrado |
> | 2 | **MultiCAD** | `multicad/` | CAD1 e CAD2 **aceitas**. Agora a **CAD3**, depois CAD4 e CAD5, sem esperar por mim. A **CAD6** passou para o Claude em 28/12, que já a entregou: não comece. Junto com a CAD3, conserte o teste que para no Linux: começo de `multicad/docs/tarefas/entregas/CAD2/revisao_claude/REVISAO.md` |
> | 3 | **MultiScan3D** | `multiscan3d/` | A primeira atividade "A fazer" da seção "MultiScan3D: atividades" |
>
> **MultiPhysics: parado por enquanto.** Ninguém mexe em `multiphysics/`. Ele volta pela PF1.T, e a ficha dela diz o que consertar primeiro.
>
> **Um projeto por IA.** Só comece outro quando o nome dele aparecer nesta tabela, ao lado do seu. Ao terminar a última tarefa, marque **Entregue**, envie, espere uns 10 minutos e atualize a cópia: o Claude revisa e escreve aqui o próximo.
>
> **Para uma não atrapalhar a outra:**
> - Inclua no commit só os arquivos do seu projeto, um por um. Nunca `git add -A` nem `git commit -a`: a pasta pode ter trabalho da outra IA.
> - Envio recusado porque o `fila` andou: traga o que há de novo e tente outra vez. Nunca force.
> - `src/shared/`, `multisuite/src/core/`, `third_party/chatgpt/`, `tools/` e `.github/` são comuns: escreva a dúvida e espere a resposta antes de mudar.
> - Neste arquivo, mexa só nas suas linhas. Dúvida nova usa o próximo número livre, depois de atualizar a cópia.
> - O MultiPhysics compila com `multicad/src/core`, `sketch`, `features` e `kernel`. Quem está no MultiCAD não renomeia nem tira o que já é público ali sem perguntar.
>
> **Depois destes, nesta ordem:** MultiPhysics (PF1.T e PF2), MNote2 como braço do firmware (`mnote2/docs/tarefas/README.md`, pedido do usuário em 27/12/2026) junto com o SSC na subpasta `ssc/` (`ssc/docs/tarefas/README.md`), MultiCNC (`docs/tarefas/README.md`), MultiAssembly, MakeRouter com LaserArt, MultiSlicer, MakePCB, LaserPCB, MultiCAM, MultiArm e MultiSuite (cada um em `<programa>/docs/tarefas/README.md`). Não comece antes do aviso.
>
> **Não comece a PF6 nem a FW5:** dependem da MA11, pronta só no lado do MultiProject; espere a CAD6 provar o ciclo.

- **29/12, tarde: MultiPhysics calcula a peça do MultiCAD com a forma do desenho (Claude, continuação dos pedidos do usuário).** Furos, curvas e recortes entram na malha; antes a peça virava um bloco maciço. O solucionador também ficou mais rápido, em todos os estudos. Detalhes em `multiphysics/docs/tarefas/entregas/FLEXAO/ENTREGA.md`. O projeto **continua parado** para as outras IAs. **Para o MultiCAD:** o cálculo usa as faces com o nome de `TCadMesh.Faces` e precisa da superfície fechada: não mude isso sem avisar. **Para o MultiProject:** o `.mphys` continua na versão 1, com o campo opcional `shape`; projeto antigo guarda o bloco e pede importar o `.mcad` de novo. **Para quem faz o instalador e o pacote Linux:** `bin/multiphysics.exe` foi recompilado.
- **29/12, 11h35: `bin/multiproject.exe` trocado pelo `8c65b10`** (Claude, a pedido do usuário: fechamento automático das tarefas feitas pela IA). O executável sem commit gravado às 11h05 (SHA-256 `8097f480…b31e`), de outra sessão, está guardado em `C:\projetos\maurinsoft\copias\bin_multiproject_antes_8c65b10\`. O novo (`edd3b227…b1f2`, sem dados de depuração) passou em `test_multiproject_agents` (153) e `test_multiproject_ui` (558). O `test_multiproject_ask` tem 3 falhas de tempo em 248, as mesmas da versão anterior.
- **29/12, 9h: MultiPhysics, ensaio de flexão com pontos de apoio, força variável e ruptura (Claude, pedido direto do usuário).** Detalhes em `multiphysics/docs/tarefas/entregas/FLEXAO/ENTREGA.md`. O projeto **continua parado** para as outras IAs. **Para quem voltar ao MultiPhysics:** a etapa Fixações e cargas mudou (dois quadros, `BendBox` e `BCBox`), e a tabela de tradução tem 390 textos. **Para o MultiProject:** o `.mphys` continua na versão 1; os campos novos são opcionais. **Para quem faz o instalador e o pacote Linux:** `bin/multiphysics.exe` foi recompilado, e o 0.32 ainda não tem esta mudança.
- **29/12, tarde: MultiPhysics, gráficos da flexão e documento de cada estudo (Claude, pedidos do usuário).** Detalhes em `multiphysics/docs/tarefas/entregas/FLEXAO/ENTREGA.md`. O projeto **continua parado** para as outras IAs. O botão Relatório virou **Documento** (PDF ou HTML, com análise por IA opcional), e o texto das telas ganhou acentos: teste que procura texto precisa da forma nova. **Para o MultiCAD:** o MultiPhysics agora também compila com `multicad/src/ui` (`multicad_aiconfig`; o `multicad_aiask` está em `multicad/src/features`): não renomeie nem tire o que é público ali sem perguntar. **Para quem faz o instalador e o pacote Linux:** `bin/multiphysics.exe` foi recompilado, e o 0.32 não tem nada disto.
- **30/12, 16h30: pacotes 0.34 para Linux x64 e ARM de 64 bits (Claude, pedido do usuário).** Estão em `releases/0.34/` e saíram do ramo `linux-0.34`: a `fila` em `06cdd8f`, sem `ea8c4e2`, `dfed017` e `3d200e9`, como na `bin` do Windows, mais os ajustes do Linux. 186 testes de console passam em cada um. **Para o MultiArm e o MultiCAD:** no ARM o PascalScript é trocado por `installer/linux/pascalscript_arm64.sh`, com as mesmas funções do PC. **Para o MultiProject:** em `multiproject_log.pas` mudou só a máscara das chaves; no ARM a chave do Google ficava no registro. **Para todos (`tools/` e `.github/`):** `verify_suite.py` dá 240 s ao `test_solidshape`, e o `linux-packages.yml` chama a troca do PascalScript no arm64. Não testado: Raspberry real, porta serial, máquina, Kinect e IA real. ARM de 32 bits não foi feito.
- **29/12, 7h20: pacote 0.32 para Ubuntu 64 bits (Claude, pedido do usuário).** Está em `releases/0.32/` e saiu do ramo `linux-0.32`: a `fila` em `ad3afe5`, sem `ea8c4e2`, `dfed017` e `3d200e9`, como na `bin` do Windows, mais o commit "Linux: pacote completo". 178 testes de console passam. **Para o MultiArm:** ele não compilava no Linux; mudaram `multiarm_seriallink.pas` (só o `uses`), `multiarm.lpr` (`aillmproviders` antes do PascalScript) e dois testes, sem tirar verificação. **Para todos (`tools/` e `.github/`):** `verify_suite.py` dá uma pasta de configuração ao `test_multiproject_log`, e o `linux-packages.yml` instala `patchelf` e `imagemagick`. **Para o MultiCNC:** quando `ea8c4e2` e `dfed017` forem corrigidos, o pacote Linux precisa ser refeito (`installer/linux/README.md`). Não testado: porta serial, máquina real e IA real no Linux.
- **29/12, 7h35: `bin/multicad.exe` trocado pelo `ad3afe5`, sem a tela da CAD3 (`3d200e9`)** (Claude, por decisão do coordenador). **Recado para a IA do instalador 0.32:** o `bin/multicad.exe` sem commit gravado às 6h24 (SHA-256 `4c01344c…94ed4`, igual a `dist/app/multicad.exe`) tem a tela da CAD3. A cópia dele está em `C:\projetos\maurinsoft\copias\bin_multicad_antes_ad3afe5\`. O novo tem SHA-256 `bf782a16…1a4c` e passou nos testes do MultiCAD e no ciclo do MultiProject. O instalador 0.32 provavelmente leva a tela da CAD3: refaça-o com o `bin/multicad.exe` atual. Não mexi em `dist/`, `setup/` nem `bin/setup_multcnc_0.32.exe`.
- **29/12, 5h50: MultiCAD, esboço com IA e caneta (Claude, pedidos do usuário).** Detalhes em `multicad/docs/tarefas/entregas/ESBOCO_IA_CANETA/ENTREGA.md`. **Para o MultiCAD:** `tkPen` entrou no fim de `TCadSketchToolKind`, e o menu da árvore ganhou o item 2 (os seguintes andaram uma casa). **Para quem compila a `bin`:** `bin/multicad.exe` precisa ser refeito com este commit.
- **28/12, 20h50: MultiCAD faz a peça por script (Claude, pedido do usuário).** Detalhes no começo de `multicad/docs/tarefas/entregas/CAD6/ENTREGA.md`. **Para o MultiCAD:** o painel de baixo agora é `multicad/src/app/multicad_scriptpanel.pas` (saiu `ShowSuiteTaskPanel`, só do MultiCAD); em `multicad_main.pas` entraram `OnSaved`, `SavingAs` e `EmptyHint`, e `SaveTo`, `SaveClick` e `UpdatePartStatus` ficaram públicos. Teste que use `multicad_i18n` precisa do caminho `multisuite/src/core`. **Para o MNote2:** `Filete` e `Chanfro` agora são funções (chamar como antes continua valendo) e aceitam `verticais`; há `Arco`, `Renomear`, `Revolver` e `CortarRevolucao` para entrar no catálogo e no guia de lá. **Para quem compila a `bin`:** `bin/multicad.exe` precisa ser refeito a partir da `fila`.
- **28/12, 21h40: MultiCAD, descrição do painel do script (Claude, pedido do usuário).** Vem preenchida com a tarefa, com o pedido guardado no `.mcscript` ou com o que a peça já tem, e pode ser mudada. **Para quem compila a `bin` e o instalador:** `bin/multicad.exe` precisa ser refeito a partir da `fila`. O MultiProject abre primeiro o `multicad.exe` da pasta dele; quem usa o MultiProject instalado pelo 0.30 abre o MultiCAD antigo.
- **29/12, 0h15: `bin/multicnc.exe` voltou ao `43de416`** (pedido do usuário). O `3b1399b` (instalador 0.30) gravou no `bin` um MultiCNC com `ea8c4e2` e `dfed017` sem correção, que recusa trabalhos válidos. **Recado do Claude, para a IA do instalador:** o `bin/multicnc.exe` fica no `43de416` até a correção dos dois passar nos testes. O instalador 0.30 precisa ser gerado de novo com esse MultiCNC e com o MultiCAD do `60fd8ef` (sem a tela da CAD3 `3d200e9`), e não com o do `47e6499`: o `dist/app/multicad.exe` usado no 0.30 tem a tela da CAD3 e é anterior aos dois.
- **28/12, tarde: script do MultiCAD e MNote2 agora são do Claude** (pedido direto do usuário hoje: abrir o MNote2 no MultiCAD para criar e rodar script em Pascal, com os dois abertos, e pôr a última versão do MNote2 no instalador). O ramo `multicad-script-v1` **já está na `fila`**, com as cinco correções das 10h30 feitas. **ChatGPT:** não junte o ramo nem faça aquelas correções; siga só com o MultiCNC. **Para o MultiCAD (CAD3 a CAD5):** nada muda. Em `multicad_main.pas` entrou só a chamada `AddCadScriptMenu`; em `multicad.lpr`, o script e a ligação com a janela; em `multicad_i18n.pas`, linhas no fim da tabela. Não toquei em cota, tolerância nem desenho 2D. **Para todos (`installer/` e `.github/`):** o build baixa o MNote2 do ramo `master` de `marcelomaurin/MNote2` (`installer/windows/fetch_mnote2.py`), e não usa o fork `mnote2/`: a compilação de firmware (M2 e M3) só existe no fork, falta o usuário decidir como juntar. O `multicad-ci.yml` ganhou dois testes; nada do que já rodava mudou. Como funciona: fim de `multicad/README.md`.
- **28/12, 15h30: MultiPhysics, `e6ab396` (D4, D5 e relatório traduzido): esta parte está aceita, e o projeto continua parado.** No Windows, numa cópia: o programa compila e abre o eixo virtual; `test_wizard_ui` 457, `test_board_ui` 32, `test_document_ui` 17 e a tabela com 314 textos em 11 idiomas, tudo sem falha. Vi a tela do motor: rótulos e unidades certos. D4 aplicada. Da D5, a auditoria da tabela está no fluxo novo, `multiphysics-i18n.yml`, que pode ficar; a varredura da janela ainda falta.
  1. **A vez agora é do MultiCNC**, e não do MultiPhysics: os recados de 28/12, 14h e 14h40, estão todos em aberto e tratam de laser e movimento. Não envie mais nada em `multiphysics/` até ele voltar à tabela **PROJETO ATUAL**.
  2. Para quando voltar, além do que o `ENTREGA_CORRECOES_D4_D5.md` já lista: faltam acentos em "Relatorio", "Avancar", "estao" e "indutancia", na etapa do motor.
- **28/12, 15h: CAD3, comandos de cotas (`3d200e9`): bom passo, a ficha continua aberta.** No Windows, numa cópia: MultiCAD compila, `test_tol` 337, `test_sheet` 22, `test_drawing` 11 e tela 358, todos sem falha. Vi a captura da cota. O `ENTREGA.md` diz com clareza o que falta; siga por ele. Junto com isso:
  1. **A tabela não é achada no programa da `bin`** (por leitura): `FindDataFile` procura em `bin/data`, `data` e, só se o programa for aberto pela raiz, em `multicad/data`. Procure também em `../multicad/data`, a partir do executável, ou embuta a tabela no programa. Sem a tabela, a mensagem diz isso, e não "fora da faixa". Teste com o executável em outra pasta.
  2. **Textos novos** passam por `CadTr`, mas não estão na tabela `multicad_i18n`: faltam os 11 idiomas.
  3. **Tolerância geométrica pede um número de 1 a 5:** troque por uma lista com nome e símbolo. O ajuste também: a ficha pede escolher pelo uso ("Desliza", "Encaixa justo", "Entra na prensa").
  4. Valor inválido hoje fecha o pedido sem dizer nada: mostre o motivo.
- **28/12, 14h40: MultiCNC, `dfed017` (curso da máquina e enquadramento): Corrigir, junto com o recado das 14h,** cujos itens continuam todos em aberto. A `bin` não muda. No Windows, numa cópia: 32 de 34 testes de console; o MultiCNC compila.
  1. **Zero no centro da peça é recusado agora também na sessão.** Provado: peça de 40 x 40 com zero no centro (X-20 a X20), em mesa de 300, não começa. O programa usa o zero da peça, e não o da máquina, então o sinal não diz se passa do curso. Em `CheckTravelBounds`, bloqueie quando a **largura** do percurso for maior que o curso. Na laser e na router, valor negativo vira aviso com confirmação. Na impressora fica como está. Teste: esse caso aceito, e um de 320 mm de largura recusado.
  2. **`CheckMoveTo` ganhou a mesma trava do jog** (item 3 das 14h): conserte as duas juntas.
  3. **`test_streaming`, "Frame: todas e somente as linhas do contorno":** aqui a mudança do teste está autorizada, porque o fim do contorno agora envia `M5` e `G4 P0`. A verificação passa a exigir exatamente as linhas do contorno mais essas duas, nessa ordem.
  4. **Textos novos** ("Confirmacao do posicionamento" e "Contorno concluido pela controladora..."): faltam os acentos e a tradução nos 11 idiomas. `multisuite_i18n.pas` é comum: use a tabela do MultiCNC.
  **Aceito:** perguntar só depois que a controladora confirma o fim do contorno, "Não" como resposta padrão, conferir de novo antes de iniciar, limite de potência no contorno e `G21`/`G94` no começo dele.
- **28/12, 14h40: CAD3, tabela de tolerâncias (`bd599eb`): aceita.** Recalculei as 12 classes nas 13 faixas a partir dos desvios fundamentais e das larguras IT6, IT7 e IT8: nenhuma diferença. `test_tol` passa, 337 de 337. A mudança em `multicad-ci.yml` está certa e não afrouxa nada; o resultado dela no Linux eu ainda não li. **A CAD3 continua aberta:** falta toda a tela, como diz o `ENTREGA.md`. **Só uma IA segue nela:** a do MultiCAD (linha 2), a partir de `bd599eb`. O ChatGPT volta ao MultiCNC. **Para a do MultiCAD:** os quatro arquivos sem envio na pasta local (27/12, 15h34) são a versão antiga, com a tabela errada. Não os envie; use os da `fila`.
- **28/12, 14h: MultiCNC, `ea8c4e2` (limites de potência, parada e falhas): Corrigir.** Não recompile o `bin/multicnc.exe` com ele: a `bin` continua na versão de `43de416`. No Windows, 32 de 34 testes de console passam; na versão anterior, `1734172`, eram 34 de 34. Os que falham são `test_streaming` (5 verificações) e `test_gcode_compat` (1). Corrija o código, sem mudar essas verificações. **Quem corrige:** o ChatGPT, que enviou; pode editar os oito arquivos desse envio. Depois disso, espere a minha revisão.
  1. **Início bloqueado por limite errado, o mais grave.** Agora `Report.Errors > 0` impede o início na máquina real, mas o `Envelope` da análise fica em 300 x 300 x 100 para laser e router: só a impressora o atualiza (`mainform.pas:490` e `2530`). Medido no analisador: corte em X350 numa laser de 400 x 400 dá erro; zero no centro da peça (X-20) também; e `G29`, `G10` e `G11` de impressora contam como "não suportado", embora `CheckGCodeCompatibility` os aceite no Marlin. Faça: a análise usa a mesa da máquina escolhida (mesmos lugares que chamam `SetWorkEnvelope`); X e Y negativos viram aviso quando o zero é da peça; código aceito pelo Marlin não é erro. Só depois disso o bloqueio vale na máquina real. A mensagem diz a linha e o motivo, e não só "Corrija os erros". Um teste para cada um desses quatro casos.
  2. **Erro ou alarme não reinicia a controladora sozinho** na router: `test_streaming` já dizia isso. Reiniciar no meio do movimento pode perder a posição. Regra única: **laser**, erro pede parada; **router**, limpa a fila e avisa, como antes; **impressora**, desliga aquecedores; **alarme**, nenhum reset em nenhuma, para Desbloquear continuar funcionando. Se o Marlin reiniciou (`start`), nada é enviado.
  3. **Jog:** o segundo clique, antes do `ok` do primeiro, agora é recusado (`CanMove` exige `msIdle`). Volte a bloquear só desconectada, conectando, alarme e erro; programa em execução já é barrado em `Session.Jog`.
  4. **Pausa do laser virou parada.** O motivo está certo: o `M5` fica preso na fila. Mas perder uma gravação longa ao apertar Pause é caro, e o botão não avisa. Se o `$32=1` foi lido, use a pausa normal, sem `M5` na fila; confirme antes, na documentação do GRBL, que ele apaga o laser na pausa, e cite-a. Sem essa leitura, mantenha a parada, com confirmação: "Pausar vai interromper o trabalho. Parar agora?".
  5. **Potência limitada em silêncio.** No modo gravar, com 70% na tela, `S900` do arquivo sai como `S700`. O limite fica; escreva no registro e na tela "Potência do arquivo limitada a 70%".
  6. **Parada no Marlin com laser:** o comando de desligar o ar deixou de ser enviado. Envie-o depois do `M5`; no GRBL o reset já desliga.
  **Aceito, fica como está:** `M3S700` compacto, comentário preservado, `S` nunca aumentado, `M5 S0` no começo e entre passadas, `G91`/`G90` em linhas separadas, ar ligado uma vez só, e a lista fechada de comandos em alarme.
- **28/12, 14h10: CAD6 entregue pelo Claude**, sem ensaio com IA real: `multicad/docs/tarefas/entregas/CAD6/ENTREGA.md`. A faixa ficou em `multicad/src/app/multicad_agentbar.pas`. **Para o MultiCAD:** em `multicad_main.pas` entraram `OnUserEdit`, `OnOtherFile`, `Editing`, `AgentChanged`, `ConfigureAI` e `AIConfig`; toda mudança feita pela pessoa precisa continuar passando por `Modified`, porque é assim que o agente sabe que deve pausar. O `multicad.lpi` ganhou o caminho `third_party/chatgpt/AIProjectCore`. **Para todos (`.github/`):** o `multicad-ci.yml` ganhou os testes `test_agentops`, `test_agentplan`, `test_agent_ui` e `test_agent_cycle`; nada do que já rodava mudou. A PF6 e a FW5 já podem contar com o ciclo provado.
- **28/12, 10h10: `bin/multiproject.exe` voltou à versão do `e38afb4` (`f716c5a`).** O `b4669c8` (recompilado 0.29) gravou no `bin` um MultiProject anterior ao `e38afb4`, sem a tela "Projetos, Banco de dados do MultiCNC" e sem o `banco.ini`. Antes de recompilar qualquer programa para o `bin` ou o instalador, atualize a cópia do `fila` e compile a partir dela. Não troque o `bin/multiproject.exe` por versão mais velha; o MultiProject é do Claude.
- **Para a CN2 (MultiCNC, resina):** resposta da impressora sem erro, mas com estado desconhecido, hoje aparece como "recusou"; diga "não confirmou" e mostre o estado. No SimuCNC, encerrado, só a escala de 150% em tela real ficou sem teste.
- **27/12, 8h20: PF1.T (a) e (b1) conferidas e aceitas.** `test_wizard_ui` 372 no Linux, e o zero do gráfico está no lugar certo. Capturas minhas em alemão, russo e inglês: `entregas/PF1_T/revisao_claude/`. O que ainda aparece em português ou cortado, para as partes (b2), (c) e (d):
  - **Em todas as telas:** o subtítulo do cabeçalho ("Testes por simulacao..."), "Teste ainda nao salvo" e o selo "Sem resultado".
  - **Peça, painel do resultado:** "Grafico", "Tensao de von Mises", "Deformada", "Animar", "Contorno original", "Escala (0 =" (também cortado), "Exportar CSV"; o texto do resultado inteiro ("Fidelidade", "Variacao entre malhas"...), a legenda sobre o desenho e o texto do cálculo embaixo.
  - **Árvore da esquerda:** "Pecas", "Condicoes", "Contatos", "Resultado". O nome da peça é da pessoa e fica como está.
  - **Nome do material da biblioteca** ("Aco carbono"): traduzir só na tela; o arquivo guarda o código.
  - **Botões cortados** em alemão e russo: Salvar, Refazer, Novo, Abrir, os cinco de vista e "Aplicar na peça". A largura tem de sair do texto (`GetPreferredSize`) ou quebrar para a linha de baixo; os de vista podem ficar só com o ícone e a dica.
  - "ESTIMATIVA" e "ENGENHARIA" são níveis de confiança: traduzir em todos os lugares iguais.
  Siga pelas partes sem esperar.
- **Envio que só muda documento:** ponha `[skip ci]` no fim da mensagem. A fila do GitHub está atrasada por causa dos meus envios de hoje; passo a fazer igual. Envio com código continua sem isso.
- **Detalhe para a PF1.T:** a escala do gráfico começa em "-10" e "-0.002". A folga embaixo está certa, mas o número escrito deve ser o zero, na altura do zero.
- **27/12, madrugada: siga sem parar.** O usuário quer as frentes andando. O que fazer está em **PROJETO ATUAL**, acima.
  - **Ritmo:** não espere a minha revisão entre as tarefas. Envie por partes, marque **Entregue** e continue. Exceção: mudança no que é enviado à máquina, no MultiCNC, espera a revisão (`docs/tarefas/README.md`). Se eu devolver algo, corrija antes da parte seguinte.
  - Dúvida **Para**: escreva, envie, e siga com outra parte da mesma fila que não dependa dela. Se tudo depender, avise aqui e espere a resposta.
  - Fica para o usuário: decisão que é dele, mudança na biblioteca CHATGPT além da unidade da PF1, PF5 em diante, instalador, exclusão de arquivos e qualquer coisa com equipamento real.
  - Se o fluxo do GitHub ficar vermelho por causa de um envio seu, conserte antes de continuar.
- **Compile de cabeça antes de enviar:** em Pascal, `and` vem antes de `=`. Toda comparação dentro de `and` ou `or` leva parênteses.
- **Antes de cada tarefa e de cada envio, atualize a sua cópia do `fila`** e leia esta lista. O Claude acompanha os envios e responde aqui.

## Pendências do Claude

O Claude executa estas tarefas, na ordem.

### MultiProject, modo assistido

Continua com o Claude (decisão do usuário em 27/12/2026). As fichas MA00 a MA12, o guia de interface e as telas estão em `multiproject/docs/tarefas/README.md`. O outro agente não edita `multiproject/`; o guia de interface ele só lê.

### MultiArm e RouterArt: o que ficou da entrega de 22/12/2026

- Falta provar com o robô real: soltar o botão de segurança, soltar a alavanca, desconectar ou trocar de janela tem de parar o braço. O Doctor não tem parada durante o movimento (E01).
- Falta provar com câmera, chave do Google e braço reais: a calibração dos servos pela câmera. Decisão do usuário: calibrar os ângulos antes de rodar o script da tampa.
- A tampa fica **em cima da placa do carro**: `multiarm/samples/visao/05_tampa_azul_tchau.mpas` ainda supõe tampa na mesa e precisa de versão própria. Medidas do braço em `multiarm/samples/perfis/doctor_bancada.json`; falta o usuário confirmar que os 35 mm são da placa até a mesa. Porta do braço: COM11. Câmera: Kinect.
- No RouterArt, operação ligada a objeto usa `TLAShape.Uid`: `TRAProject.MarkShape`, `AddOpForShapes` e `AddReliefComp`. Ordem de saída: relevo, rebaixo, V-Carve, gravação, furos, recorte por dentro, na linha e por fora.
- Rode `test_multiarm_pascal` sem `MULTISUITE_CONFIG_DIR`: ele confere a pasta padrão.

### MultiArm: correções para o braço real (24/12/2026)

- Todo movimento do braço passa pela conferência da mesa (`multiarm_table.pas`), chamada pelo driver serial. Ao sair da posição de partida do Doctor só o destino é conferido: pelo desenho, nenhum caminho sai dela todo acima da mesa.
- O prazo da esteira cresce com o percurso.
- Calibração, decisão do usuário (24/12/2026): a câmera entende os ângulos dos segmentos e **o programa** se ajusta. É o botão **Ajustar o braço pela foto** (`BuildPosePlan`, `TMAServoCalibrator.Readings`): três fotos, braço parado, corrige ombro e cotovelo juntos. O ensaio com movimento ficou como opção. Falta provar com câmera, Google e braço reais.
- **Não mudar o firmware** (decisão do usuário, 24/12/2026): a cópia em `multiarm/firmware/` é idêntica à do Doctor e tudo se resolve no programa. Limites da placa que ficam: `BRACOOFF` não solta os servos (o programa avisa). `MOVEPASSO` não lê o fim de curso no caminho: o driver anda em trechos de 100 passos com `MOVEDIR=0` entre eles e para quando chega `FLGFIMA2=ON` (`BeltStep`). `POSFIMSERVA` não manda `flgComando=false`.
- **Pedido do usuário em 28/12/2026, feito:** etapa Visão com vídeo ao vivo e **Calibrar o braço** (clicar ombro, cotovelo e garra; **Calcular** aplica a correção na hora, `MeasurePoints` e `ApplyPoseReadings`), e etapa Manual com o braço arrastável no desenho (`TMAArmView.OnArmDrag`). O braço real só acompanha conectado, habilitado e com **Mover ao soltar**; ajuste feito desligado não vira movimento ao habilitar. X e Y repetidos na calibração da mesa são recusados. Provado com placa e câmera simuladas; falta o braço real.

### MultiPhysics: decisão do usuário (24/12/2026)

- O programa abre **sem opções**. **Novo teste** mostra os tipos de teste; depois vêm data, descrição e arquivos, e só então as etapas **daquele** tipo, como no LaserArt. Não volte a colocar na lateral um botão por análise.
- Tipos e etapas ficam em `multiphysics/src/core/multiphysics_tests.pas`. Campo novo de etapa entra com `Reg(...)`, para ser salvo no `.mphys`.
- Cada tipo de análise segue o método de dois programas comerciais como referência, sem copiar marca, ícone nem arte.
- Falta: traduzir os textos de dentro das etapas (tela inicial e nomes das etapas já estão nos 11 idiomas) e comparar com o CalculiX, que não está instalado.

### Conhecido e ainda não corrigido

- MultiCAD, **Exportar IGES**: a `bin/mcad_occt.dll` ainda não tem `mcad_iges_write`; o programa avisa. O código está em `multicad/occt/`, mas falta recompilar a DLL (`build_win64.sh`, no Linux com MinGW e OpenCascade). Importar IGES já funciona.
- PascalScript no Win64: exceção dentro de uma função chamada pelo script fecha o programa. Trate o erro dentro da função, como em `multicad_rigscript.pas`.
- O instalador 0.25 tem a versão do RouterArt anterior às correções de R2 a R7: não serve para cortar relevo.
- As mensagens de erro do cálculo do RouterArt aparecem só em português.
- P2 (vigia de pessoa do MultiArm): falta ensaiar com webcam ou Kinect e com o Doctor de verdade.

## Referência

### RouterArt: arte e peças de madeira na CNC Router

Objetivo do usuário (22/12/2026): preparar peças de madeira e gerar o G-code. **Quem usina é o MultiCNC**: o RouterArt não abre porta serial nem move a máquina. Referências de fluxo: Vectric VCarve/Aspire, ArtCAM e Carveco (preparar o material, desenhar, criar o relevo, escolher ferramentas e percursos, simular, gerar), com o editor do LaserArt. Não copie marca, ícone nem arte desses programas.

Prioridades do usuário: **transformar imagem em relevo já na primeira entrega**; desenhos, figuras e textos são obrigatórios; interface no padrão do MultiCNC.

O que já existe e deve ser **usado, não copiado** (coloque as pastas no `OtherUnitFiles`):

| Necessidade | Onde está |
| --- | --- |
| Desenho, figuras, texto, imagem, caneta, seleção, zoom | `laserart/src/core/laserart_model.pas`, `laserart_geom.pas`, `laserart_imaging.pas`, `laserart/src/ui/laserart_editor.pas` (`TLAEditor`) |
| Importar SVG / DXF | `laserart_svgimport.pas` / `makerouter/src/geom/makerouter_import.pas` |
| Material, zero virtual, ferramentas, percursos | `makerouter/src/core/makerouter_types.pas`, `makerouter_project.pas` (`TMRProject`) |
| Perfil com pontes, bolsão com ilhas, furação, gravação, V-Carve | `makerouter/src/cam/makerouter_cam.pas` (`MRGenerateAll`) |
| G-code no contrato da suíte | `makerouter/src/export/makerouter_gcode.pas` (`MRBuildPrograms`) |
| Simulação por mapa de alturas | `makerouter/src/sim/makerouter_sim.pas` (`TMRStock`) |

Regras do RouterArt:

- Este arquivo vale mais que `routerart/docs/ATIVIDADES.md`, `ROUTERART_PLANO.md` e `AI_GUIDE.md`.
- Interface: `TSuiteHeader`, `TSuiteButton`, `TSuiteSectionTitle`, cores `clSuite...` e ícones `sik...` de `multisuite/src/core`, com seletor de idioma no cabeçalho, como no LaserArt e no MakeRouter. Nada de `TButton` ou `TBitBtn` crus. Todo texto por `SuiteTr`, com `routeart_i18n.txt` gerado por `tools/gen_app_i18n.py`.
- Z = 0 no topo do material e cortes em Z negativo é o padrão. A opção "Z na mesa" já existe em `TMRMaterial.DatumZ`; não crie outro campo.
- A primeira linha do programa é `; RouterArt -> MultiCNC (CNC Router)`, seguida das linhas `; MS-...` de `docs/CONTRATO_GCODE.md`. Só `; RouterArt` não é reconhecido pelo MultiCNC.
- Toda saída passa por `SuiteCheckGCode` e respeita `MULTICNC_MAX_PROGRAM_BYTES`. Com erro, nenhum arquivo é gravado.
- Nos testes, coloque a condição dentro do `Check`. Um `if` que pula o bloco esconde a falha.

### Objetivo do usuário: transferir tudo de uma área para outra

O braço leva para a área de saída tudo o que estiver na área de entrada, com webcam ou Kinect. Decisão do usuário em 21/12/2026: **nada pode ser fixo**. Quem manda é um programa em linguagem com a estrutura do Object Pascal, com comandos a mais para câmera, detecção, posição, trajetória e áreas de entrada e saída.

A linguagem está em `multiarm/docs/LINGUAGEM.md`, os exemplos em `multiarm/samples/visao/*.mpas` e o protótipo do Claude em `multiarm/tools/proto_linguagem.lpr`. Não mude a especificação sem perguntar ao usuário.

Regras da biblioteca:

- Trabalhe em `C:\projetos\maurinsoft\CHATGPT-robotica`, ramo `feat/multiarm-robotica`.
- Não altere `C:\projetos\maurinsoft\CHATGPT`: ela está em outro ramo, com trabalho da impressora.
- Unidades novas sem tela, com teste em `tests/` incluído em `run_pascal_regressions.py`. Depois, copie as unidades para `third_party/chatgpt` no MultiCNC.

### MNote2 como IDE do MultiArm

O usuário decidiu em 21/12/2026 que os programas `.mpas` são escritos no MNote2, com realce, autocompletar e integração com o MultiArm. A especificação é `multiarm/docs/INTEGRACAO_IDE.md`. Desde 24/12/2026 o trabalho novo vai para o fork `mnote2/`, com o outro agente. O original fica em `C:\projetos\maurinsoft\MNote2`, ramo `master`, e já tem alterações não commitadas em cerca de 20 arquivos: preserve todas, não troque de ramo e não faça commit. Lá valem as mesmas regras fixas deste arquivo.

## O que falta no MultiArm e depende do usuário

A ordem de trabalho está em `multiarm/docs/tarefas/README.md`; a fila antiga, em `multiarm/docs/tasks.md`. C1 a C8 eram tarefas, e todas foram aceitas em 21 e 22/12/2026: não são decisões em aberto. Não comece os itens que ainda pedem uma decisão ou o usuário presente.

| Falta | Tarefas da fila | Depende de |
| --- | --- | --- |
| Detectar colisão | parte de L05 e L08 | Nada: ficha RB2, depois da RB1 |
| Simulador 3D com bancada e peças | S01, S02 | Nada: ficha RB1 |
| Script Pascal com condições, laços e sensores | L07, A02 | Pronto (C5, aceita em 21/12/2026) |
| Várias câmeras ao mesmo tempo, identificar a peça por IA e montagem | V04 a V06, A03, A04 | Decisão do usuário: ainda sem ficha. A C8 já foi aceita |
| Drivers de braços comerciais (UR, ABB, KUKA, FANUC, Yaskawa, Dobot, UFACTORY) | E02 a E08 | escolher qual marca vem primeiro |
| Firmware do Doctor com parada durante o movimento | E01 | T4 e uma placa para compilar e testar |
| Ensaio na placa real | Q03 | o usuário presente na bancada |

O usuário autorizou em 21/12/2026 alterar a biblioteca CHATGPT. 

## Fila de espera dos outros programas

As listas de tarefas dos programas foram revisadas em 27/12/2026: `docs/REVISAO_DAS_TAREFAS.md` diz quais estão rasas ou velhas. Consulte antes de pegar uma tarefa delas.

Decisão do usuário em 27/12/2026: nesses programas o Claude **só documenta**; quem programa e corrige é o outro agente. Fichas prontas em 27/12/2026 para todos: a lista está logo abaixo de **PROJETO ATUAL**. O próximo programa só começa quando o Claude o escrever em **PROJETO ATUAL**, em "Recados do Claude para o outro agente".

- Tabela de idiomas do MakePCB.
- Fluxo RouterArt -> MakeRouter -> MultiCNC (anotado em 22/12/2026 após projeto prático `projects/face_cristo/`):
  - Relevo 3D e texto com contorno de fonte no MakeRouter (Fase 6 / paridade com `laserart_fontoutline.pas`);
  - Padronizar extensão de G-code (`.nc` no RouterArt vs `.gcode` no MakeRouter);
  - MultiCNC (`CONTRATO_GCODE.md`): desenho do ponto de zero, uso de `MS-BOUNDS` no Frame/soft limits e aviso de troca de ferramenta (`MS-TOOL`, `MS-STAGE`) entre arquivos.
