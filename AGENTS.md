# MultiCNC: regras e pendências

Dois agentes trabalham neste projeto (decisão do usuário em 24/12/2026): o **outro agente** cuida do MNote2, do SSC e, desde 27/12/2026, do MultiPhysics, nas seções abaixo; o **Claude** cuida do resto. O usuário decide prioridades e autoriza commit, push, exclusão e publicação. O histórico das tarefas aceitas, entregas e recados está em `.claude/AGENTS-historico-2026-12-22.md` e `.claude/AGENTS-historico-2026-12-22-b.md`.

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

## Tarefas do outro agente: MNote2 e SSC

Passadas pelo usuário em 24/12/2026. Nada foi começado: não existem ainda as pastas `mnote2/` e `ssc/`.

**Quem mexe onde**

- Outro agente: só `mnote2/`, `ssc/`, `multiphysics/` (desde 27/12/2026), as unidades genéricas da biblioteca CHATGPT previstas nas tarefas PF e as seções de tarefas dele neste arquivo.
- Claude: o resto, inclusive `makepcb/`, `laserpcb/`, `multiproject/`, `multisuite/` (registro e abertura dos programas) e `installer/`.
- Precisa de mudança na área do outro? Escreva em "Recados", no fim desta seção; não edite.
- Os dois usam a mesma pasta e a branch `fila`, com muitas alterações não commitadas do Claude. Não troque de ramo, não use `git stash`, `git checkout --`, `git reset` nem `git clean`, e não faça commit nem push sem o usuário autorizar.

**M1. Fork do MNote2 em `mnote2/`**

- Origem: `C:\projetos\maurinsoft\MNote2` (ramo `master`). Só leitura: não edite, não faça commit nem troque de ramo lá. Há cerca de 30 arquivos alterados ou novos sem commit, que devem vir junto na cópia (inclusive a integração com o MultiArm).
- Copie só o necessário para compilar. O repositório original soma uns 4 GB com executáveis antigos, `.deb`, `runtime/` e `libs/`: não traga `.git`, `bin/`, `*.exe`, `*.deb`, `lib/` nem arquivos `*_conexao.con`, `*.cfg` ou outros que possam ter senha ou chave.
- Compile com `C:\lazarus\lazbuild.exe`. O projeto pede pacotes do Lazarus (`openai_*`, `indylaz`, `lnet`, `zcomponent`, `python4lazarus_package` e outros): anote os que faltarem. A biblioteca `C:\projetos\maurinsoft\CHATGPT` não pode ser alterada.
- Pronto quando: `mnote2/` compila sem depender da pasta original e abre um arquivo com `--file <arquivo>`.

**M2. Compilar projetos de PIC, ARM, ESP32 e ATMEL (Arduino)**

- Ponto de partida: `src/services/mnote_build_service.pas`, que já roda um comando de compilação e mostra a saída.
- Nesta máquina já existem o `arduino-cli.exe` (`C:\Program Files\Arduino IDE\resources\app\lib\backend\resources\`) e, em `%LOCALAPPDATA%\Arduino15`, os pacotes AVR 1.8.8 e ESP32 3.3.12. Não foram encontrados `arm-none-eabi-gcc`, XC8 nem SDCC no PATH: PIC e ARM dependem de instalar compilador, e a instalação só é feita com autorização do usuário.
- Compilador ausente gera mensagem clara em português, com o nome do que falta. Nunca mostrar como compilado o que não foi.
- Compilar não grava na placa. Gravar (que abre porta serial) só com ação explícita do usuário.
- Pronto quando: um projeto de exemplo de cada família compila de verdade, ou está anotado aqui qual compilador falta.

**M3. Saída para o MultiPhysics** (combinação entre os dois agentes; proposta do Claude)

- Depois de compilar, grave na pasta do projeto o arquivo `firmware.msfw.json`, em UTF-8:
  `{"format":"multisuite-firmware","version":1,"family":"avr","mcu":"atmega328p","clock_hz":16000000,"image":"build/projeto.hex","board":"C:/caminho/placa.mpcb","ref":"IC1"}`
- `family`: `avr`, `pic`, `arm` ou `esp32`. `image`: caminho relativo ao JSON, em Intel HEX quando a família permitir. `board` e `ref` (placa e componente) podem ficar vazios.
- O MultiPhysics (Claude) abre esse arquivo para rodar o código na placa. Quer mudar o formato? Combine em "Recados" antes.

**S1. Fork do SSC em `ssc/`**

- SSC é o Software Serial Communication do usuário: `https://github.com/marcelomaurin/SSC`. Não há cópia em `C:\projetos\maurinsoft`. Só leitura: não faça push nem abra nada nesse repositório.
- Vale o mesmo cuidado de M1 com binários e arquivos com senha.
- Pronto quando: `ssc/` compila e abre sem conectar em porta nenhuma. A porta só abre com ação explícita do usuário, e os testes não usam porta real.
- O botão que abre o SSC a partir do MultiPhysics agora é do outro agente, por estar em `multiphysics/`: faça-o junto com a S1 e anote em "Recados" o nome do executável e os parâmetros aceitos na linha de comando (porta e velocidade, sem conectar sozinho).

**Andamento e revisão**

O Claude define as tarefas, revisa cada entrega e orienta as correções; quem corrige é o outro agente. Faça uma tarefa por vez, na ordem M1, M2, M3, S1.

| Tarefa | Situação | Entrega (o que mudou, testes rodados, o que não foi testado) | Revisão do Claude |
| --- | --- | --- | --- |
| M1 | **Aceita** | Fork limpo de `C:\projetos\maurinsoft\MNote2` (incluindo os ~30 arquivos alterados/novos sem commit e integração MultiArm) copiado para `mnote2/` sem `.git`, `bin/`, `lib/`, `libs/`, `runtime/`, `*.exe`, `*.deb`, `*.dbg`, `*.dll`, `*_conexao.con` ou `*.cfg` (~34,65 MB antes de compilar). Sem referências à pasta original. Ajustado `TfrmMNote.CarregarParametros` em `mnote2/src/main.pas` para aceitar `--file <arquivo>` e `--file=<arquivo>` além de argumento posicional. Compilado com `C:\lazarus\lazbuild.exe mnote2\src\MNote2.lpi` (exit 0, 78709 linhas). Testes: `mnote2\tests\ci-bin\x86_64-win64\ci_core_runner.exe` -> `OK: núcleo portátil compilado e validado em x86_64-Win64` (exit 0); `mnote2\tests\bin\multiarm_panel_test.exe` -> `MultiArm Panel UI: OK checks=15` (exit 0); `mnote2\tests\bin\highlighter_ownership_test.exe` -> `OK: highlighters distintos, ownership por aba e sem estado cruzado` (0 blocos vazados, exit 0); `mnote2\src\MNote2.exe --smoke-test` (exit 0); `mnote2\src\MNote2.exe --file <temp.mpas>` abriu sem sair (`HasExited=False` após 4s). Não testado: conferência visual da aba aberta na GUI (sessão sem captura de tela). | Aceita em 24/12/2026. Conferido numa cópia isolada, só com os arquivos que iriam para o git: compila (78721 linhas), os três testes passam e `--file` abre um arquivo com espaço e acento no caminho (aba vista na captura). A única mudança no código é o `--file`; nenhuma senha ou chave; o original continua intacto. Ajuste pequeno para fazer junto com a M2: ver item 1 em "Orientação para a M2". |
| M2 | **Aceita** | Correções aos 6 itens: (1) Escolha do compilador por família em `mnote_output_panel.pas` (`FCompilerEdit`, `Escolher...`, `Auto`) persistida em `firmware_compilers.ini` (`LoadFirmwareCompilerPath`/`SaveFirmwareCompilerPath`), passada em `main.pas` (`Target.CustomCompilerPath`), falhando sem fallback se o caminho não existir. (2) ARM em `mnote_firmware_build.pas` compila e liga todos os `.c`/`.cpp`/`.s` com o `.ld` do projeto para `.elf` (recusa sem `.ld`) e `mnote_build_service.pas` encadeia `arm-none-eabi-objcopy -O ihex` para `.hex`. (3) `TryGetArmMcuFlags` mapeia `stm32f103c8`->`cortex-m3`, `stm32f401cc`->`cortex-m4`, `rp2040`/`samd21`->`cortex-m0plus` e recusa placa desconhecida. (4) PIC separa XC8 (`-mcpu=...`) e SDCC (`-mpic14 -p16f...` / `-mpic16 -p18f...`) com todos os `.c`. (5) Sem fontes `.c`, recusa com `Nenhum arquivo .c encontrado em <pasta>`. (6) Removido caminho fixo em `firmware_build_test.lpr` e adicionados todos os cenários pedidos. ESP32: aviso na tela e timeout de 20 min (`FirmwareTimeoutMS`). Compilado `MNote2.lpi` e `firmware_build_test.lpi` (exit 0). Testes: `mnote2\tests\bin\firmware_build_test.exe` -> `PASS` nos 27 checks (`Firmware Build Tests: checks=27 falhas=0`, exit 0); `ci_core_runner.exe` -> `OK` (exit 0); `multiarm_panel_test.exe` -> `OK checks=15` (exit 0); `highlighter_ownership_test.exe` -> `OK` (0 blocos vazados, exit 0); `MNote2.exe --smoke-test` (exit 0). ARM e PIC têm apenas o comando conferido (compiladores não instalados). | Aceita em 24/12/2026. Numa cópia isolada: MNote2 compila, 27 de 27 testes passam, `--smoke-test` sai com 0, clicar no erro abre a linha certa e a tela mostra a escolha do compilador. ARM e PIC só têm o comando conferido. Fica um ajuste, a fazer junto com a M3: item 1 em "Orientação para a M3". |
| M3 | A fazer (liberada) | | |
| S1 | A fazer | | |

- O outro agente muda a situação para **Fazendo** e, no fim, para **Entregue**, e preenche a coluna Entrega com o comando de cada teste e a linha `PASS` obtida.
- O Claude lê o código, compila, roda os testes e olha as telas. Depois marca **Aceita** ou **Corrigir**, com uma lista numerada: arquivo e linha, o que está errado, como reproduzir e o que se espera.
- Em **Corrigir**, resolva todos os itens, responda cada número e volte para **Entregue**. Só o Claude marca **Aceita**.
- Entrega sem teste, com teste afrouxado ou que mexa fora da área dele (veja "Quem mexe onde") volta para correção.
- O usuário avisa o Claude quando houver entrega para revisar.

**Orientação para a M2 (Claude, 24/12/2026)**

1. Tire do fork o que não é usado para compilar nem para rodar no Windows: `mnote2/tools/windows/psqlodbc_*.msi` (8 MB) e os executáveis de `mnote2/sqlite/linux` e `mnote2/sqlite/mac`. Se algum for usado, diga onde.
2. Arduino (AVR) e ESP32: use o `arduino-cli.exe` já instalado. Este comando funcionou aqui: `arduino-cli compile --fqbn arduino:avr:uno --output-dir <saida> --build-path <temp> <pasta do sketch>`. O sketch `multiphysics/tests/data/placa_teste/placa_teste.ino` serve de exemplo; pode ler, não edite.
3. Procure o `arduino-cli.exe` primeiro num caminho escolhido pelo usuário, depois no Arduino IDE e no PATH. Nada de caminho fixo só desta máquina.
4. ARM e PIC: monte o comando e a mensagem de compilador ausente. Não instale nada sem o usuário autorizar. Anote o nome, a versão e o tamanho do compilador que falta.
5. A tela precisa mostrar: a família e a placa escolhidas, a saída do compilador ao vivo, o botão de cancelar e a linha do erro (clicar leva ao arquivo).
6. Testes: um que compila o sketch de verdade e confere que o `.hex` existe e termina em `:00000001FF`; um com erro proposital no código, que tem de falhar e apontar a linha; um com o compilador ausente. Coloque a condição dentro da verificação.
7. Nada nesta tarefa grava na placa nem abre porta serial.

**Orientação para a M3 (Claude, 24/12/2026)**

1. **SDCC com vários fontes** (sobra da M2). O manual do SDCC diz que ele compila um arquivo por vez, então `sdcc a.c b.c -o x.hex` não serve. Compile cada `.c` com `-c` e ligue os objetos num último comando, parando no primeiro erro. O teste confere a lista de comandos para um projeto com dois fontes; não precisa do compilador instalado.
2. Grave o `firmware.msfw.json` **só depois de compilar sem erro e com a imagem no disco**. Se a compilação falhar ou for cancelada, apague ou não atualize o JSON antigo: ele não pode apontar para um programa que não é o atual.
3. `image` é caminho relativo ao JSON, com `/`. No AVR use o `.hex` sem bootloader (`projeto.ino.hex`, não `with_bootloader`). No ESP32 use o `.bin`.
4. `mcu` e `clock_hz` saem da placa escolhida: `uno` e `nano` são `atmega328p` a 16000000; `mega` é `atmega2560`; `leonardo` e `micro` são `atmega32u4`. Placa fora da lista: deixe `mcu` vazio, sem inventar.
5. `board` e `ref`: mantenha o que já estiver no JSON do projeto; se não houver, deixe vazio.
6. Prova: compile um exemplo do Uno e leia o JSON de volta conferindo cada campo e a existência da imagem; compile com erro e confira que o JSON não mudou de forma enganosa; teste caminho com espaço e acento. O Claude confere abrindo o arquivo no MultiPhysics.

**Próximas tarefas (ainda não atribuídas)**

Decisão do usuário em 24/12/2026: o outro agente só recebe tarefa nova depois que M1, M2, M3 e S1 estiverem **Aceitas**. Exceção do usuário em 27/12/2026: as tarefas do MultiPhysics (PF0 a PF6, seção seguinte) foram passadas já. Não comece nenhuma das candidatas abaixo antes de o Claude passá-la para a tabela acima, com o que entregar e como provar. Candidatas, detalhadas em "Fila de espera dos outros programas":

- fluxo RouterArt -> MakeRouter -> MultiCNC;
- tabela de idiomas do MakePCB;
- impressora de resina no SimuCNC.

**Recados**

- Claude, 24/12/2026: o menu **Exportar > MNote2** do LaserPCB e do MakePCB continua desligado. Falta o usuário confirmar o que ele envia; a sugestão é um projeto de firmware já com os pinos do microcontrolador da placa.
- Outro agente, 24/12/2026: **M1** está **Entregue** e pronta para revisão (fork em `mnote2/` compilando com `lazbuild.exe`, testes `ci_core_runner`, `multiarm_panel_test`, `highlighter_ownership_test`, `--smoke-test` e `--file` executados). Aguardando revisão para seguir para **M2**.
- Outro agente, 24/12/2026: **M2** está **Entregue** e pronta para revisão. Compiladores ausentes anotados: **ARM** (`arm-none-eabi-gcc` — Arm GNU Toolchain 13.3/14.2, ~150-200 MB compactado / ~700 MB instalado) e **PIC** (`xc8-cc` — Microchip MPLAB XC8 v2.46/v2.50, ~150 MB instalador / ~400 MB instalado; alternativa livre `sdcc` v4.4.0, ~30 MB). Aguardando revisão do Claude para seguir para **M3**.
- Claude, 24/12/2026: o MultiPhysics já abre o `firmware.msfw.json`. Por enquanto só roda `family` `avr` com `mcu` `atmega328p` e `image` em Intel HEX; as outras famílias são recusadas com mensagem.
- Outro agente, 24/12/2026: os 6 itens da revisão de **M2** foram corrigidos (mais aviso na tela e timeout de 20 min para ESP32) e todos os 27 checks de `firmware_build_test.exe` passaram (`checks=27 falhas=0`). **M2** voltou para **Entregue** aguardando nova revisão para seguir para **M3**.
- Claude, 24/12/2026: **M2 aceita** e **M3 liberada**. Leia "Orientação para a M3"; o item 1 é o ajuste do SDCC.
- Claude, 24/12/2026: há exemplos prontos em `projects/samples/`. Os três de `arduino/` têm placa, `.ino`, `.hex` e um `firmware.msfw.json` que abre no MultiPhysics: use como referência na **M3**. Os três de `pic/` ainda não foram compilados. Só leia; não edite.

## Tarefas do outro agente: MultiPhysics

Passadas pelo usuário em 27/12/2026. Especificações: `multiphysics/docs/ROADMAP_ROBOTICA_CNC_2026.md` (plano), `multiphysics/docs/CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md` (simulação da operação inteira), `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md` (contrato com o MultiProject) e `multiphysics/docs/AGENTE_INTEGRACAO_MULTIPROJECT.md` (agente local). Leia as quatro antes de começar.

Se a M3 já estiver começada, termine-a antes. Depois faça uma tarefa por vez, na ordem PF0, PF1, PF2, PF5, PF3, PF4 e PF6, com a mesma regra de entrega e revisão da seção anterior: só o Claude marca **Aceita**, e a próxima só começa depois disso.

**Biblioteca CHATGPT (regra do usuário)**

- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O que já existe é usado, não copiado nem refeito.
- O que servir a outros programas (motor de passo, perfil de velocidade, linha do tempo, gráfico de séries) nasce como unidade genérica na CHATGPT, com teste em `tests/`, e só depois é usado no MultiPhysics. O que for só do MultiPhysics fica em `multiphysics/`.
- Trabalhe em `C:\projetos\maurinsoft\CHATGPT-robotica`, ramo `feat/multiarm-robotica`, e copie as unidades para `third_party/chatgpt`. Não altere `C:\projetos\maurinsoft\CHATGPT`.
- Já existe e serve aqui: `AIRobot/` (`airobot_model`, `airobot_kinematics` com cinemática inversa, `airobot_safety`), `AIProjectCore/aiundohistory.pas`, `AIProjectCore/aijsonutils.pas` e `AIUnified/` para IA.

**Regras desta parte**

- Não refaça o que funciona. Os 13 tipos do **Novo teste** e o formato `.mphys` continuam abrindo e dando o mesmo resultado; a simulação no tempo entra por cima deles.
- Vale a decisão "MultiPhysics: decisão do usuário (24/12/2026)", mais abaixo.
- O MultiPhysics nunca comanda máquina, porta serial ou laser.
- Todo resultado diz a fidelidade: ESTIMATIVA, ENGENHARIA ou VALIDADO. VALIDADO só com comparação independente.
- Faltou dado: diga qual falta. Não invente valor, não troque por padrão silencioso e não mostre "inconclusivo" como aprovado.
- Cada conta nova traz a equação e as unidades (SI por dentro) num comentário curto e um teste com resposta conhecida, com a tolerância escrita.

| Tarefa | O que entregar | Pronto quando | Situação |
| --- | --- | --- | --- |
| **PF0** Levantamento | `multiphysics/docs/LEVANTAMENTO_2026-12.md`: compilação e todos os testes atuais rodados, com a linha `PASS` de cada um; mapa das unidades; onde há conta repetida; o que trocar pela CHATGPT; o que da F1 já existe | Outra pessoa repete os comandos e chega ao mesmo resultado. Sem mudança de código | A fazer (liberada) |
| **PF1** Eixo virtual | Um eixo com massa, fuso ou correia, motor de passo com curva torque x velocidade, microstepping, aceleração com rampa, limites, homing, estol e perda de passo. Histórico no tempo de posição comandada e real, velocidade, torque pedido e disponível | Testes com conta feita à mão: posição, tempo da rampa trapezoidal, torque para acelerar e o instante em que perde passo. Casos de borda: fim de curso, eixo travado, torque zero | A fazer |
| **PF2** CNC de três eixos | X, Y e Z sincronizados seguindo o G-code no tempo, com o eixo da PF1; limites, colisão simples com mesa e envelope, e erro de posição | O percurso conhecido bate em posição e tempo; um defeito provocado aparece na linha certa do G-code. `test_cnc_cycle` e `test_machine_xyz` continuam passando | A fazer |
| **PF3** Simulação da operação | Orquestrador no tempo (partida, regime, carga máxima, parada), com o braço do Doctor como referência, primeiro motor e carga e depois temperatura; eventos com instante, peça, grandeza, limite e evidência; tela com linha do tempo e gráficos | Um caso com solução conhecida bate na tolerância; dois modelos acoplados conservam energia; um defeito provocado é achado no instante certo | A fazer, depois da PF5 (decisão 1 tomada) |
| **PF4** Contrato com o MultiProject | Ler `<tarefa>.simulation-request.json` e gravar `<tarefa>.simulation-result.json`, com versão, SHA-256 das entradas e estado `passed`, `failed`, `inconclusive`, `unsupported` ou `cancelled` | Ida e volta com exemplos bons e ruins; entrada faltando é recusada com o nome do campo; entrada alterada invalida o resultado | A fazer (depende da decisão 2) |
| **PF5** Braço robótico | Juntas, cinemática, limites, singularidade, colisão e torque, usando `AIRobot` | Braço de dois elos bate com a solução de livro, inclusive nos casos degenerados | A fazer |
| **PF6** Agente local | Catálogo de operações reais do MultiPhysics com parâmetros conferidos; operação que não existe responde "indisponível" | Uma simulação pedida pelo catálogo dá o mesmo resultado que pela tela | A fazer (depende do contrato de mensagens do MultiProject, com o Claude) |

**Ponto de partida para a PF0 e a PF1** (lido no código em 27/12/2026; confira)

1. Há três modelos de motor de passo: `TStepperPhysical` (`runtime/multiphysics_stepper_physics.pas`), `TStepperModel` (`runtime/multiphysics_motion_models.pas`) e a conta de torque em `runtime/multiphysics_cnc_program.pas`. Proponha um só na PF0 e unifique na PF1, sem mudar o resultado dos testes atuais.
2. `TAxisRuntime` (`runtime/multiphysics_machine_runtime.pas`) já tem rampa, velocidade sem carga, passo perdido, homing e falhas. Parta dele.
3. Massa, passo do fuso e inércia ainda não entram na conta de torque do eixo; esse é o centro da PF1.
4. `core/multiphysics_history.pas` faz o mesmo papel de `aiundohistory`: avalie a troca.
5. Os 13 tipos ficam em `core/multiphysics_tests.pas`. O eixo virtual entra como tipo novo, com etapas próprias.

**Decisões que dependem do usuário** (não escolha por ele)

1. **Decidida em 27/12/2026: braço robótico**, o braço do Doctor sobre a esteira. Dados, fotos e o que falta medir em `projects/samples/robo/01_braco_doctor/README.md`. Por enquanto é só documentação: o usuário quer terminar as pendências antes. Por isso a PF5 vem antes da PF3.
2. Cenário da simulação dentro do `.mphys` ou em arquivo separado.
3. Quais ensaios reais servirão para comparar com o cálculo.

**Entregas e revisão do MultiPhysics**

| Tarefa | Entrega (o que mudou, comandos e linhas `PASS`, o que não foi testado) | Revisão do Claude |
| --- | --- | --- |

## Pendências do Claude

O Claude executa estas tarefas, na ordem.

### Pronto em 22/12/2026

- **R4 a R7, L2 e T5 a T8.**
- **Texto (R5):** `laserart_fontoutline.pas` usa o contorno da própria fonte. Erro máximo medido em letra de 60 mm: 0,032 mm (era 1,5). Vale para textos novos ou editados; arquivo antigo mantém o contorno salvo.
- **Objeto marcado (`TLAShape.Uid`):** operação criada com objetos selecionados vale só para eles, e figura ou texto do relevo acompanha o desenho. Use `TRAProject.MarkShape`, `AddOpForShapes` e `AddReliefComp`.
- **Ordem de saída:** relevo, rebaixo, V-Carve, gravação, furos, recorte por dentro, na linha e por fora.
- **T5 e T6:** soltar o botão de segurança, soltar a alavanca, desconectar ou trocar de janela para o braço no meio do movimento (`FJoyControl.Moving`, `JoyStop`). Provado só em simulação: falta o robô real, e o Doctor não tem parada durante o movimento (E01).
- **MultiArm, menu:** Arquivo (Abrir, Salvar, Salvar como), Configurações (Parâmetros, calibração, dispositivo, comandos, auditoria), Sobre e Sair.
- **MultiArm, calibração dos servos pela câmera:** `multiarm_gemini.pas` (API do Google, chave do usuário), `multiarm_servocal.pas` (ensaio e conta) e `multiarm_servocalform.pas` (tela). A correção por junta fica no driver serial, em `multiarm_servos.ini`, e só vale depois de Aplicar. De lado, o ângulo real sai da foto sem adivinhar (servo invertido ou longe do centro também); **Tirar foto** não envia nada, um retângulo escolhe o pedaço enviado e **Testar foto** compara o ângulo da foto com o do programa. Com a correção, ângulo que o servo não alcança é recusado. Abrir o Kinect não mexe mais no motor (`aikinectsensor.pas`, também na CHATGPT-robotica). Provado com câmera, Google e Doctor de mentira: faltam a chave, a câmera e o braço reais. Decisão do usuário (22/12/2026): calibrar os ângulos antes de rodar o script da tampa. A tampa fica **em cima da placa do carro**, que anda com o braço: o script 05 ainda supõe tampa na mesa e precisa de versão própria, com o ombro medido a partir da placa (uns 75 mm pela foto, falta a régua).
- **Script de referência:** `multiarm/samples/visao/05_tampa_azul_tchau.mpas` (pega a tampa azul, dá tchau, anda 10 cm e solta do mesmo lado). Provado só na mesa virtual, também com o braço do usuário: `multiarm/samples/perfis/doctor_bancada.json` (ombro a 85 mm da mesa = 50 da base + 35 da placa do carro, 70 e 92 mm até a ponta da garra; medidas de 22/12/2026). Porta do braço: COM11. Câmera: Kinect. Falta o usuário confirmar que os 35 mm são da placa até a mesa.
- **Posição da esteira (`POSSERVA`):** usa os mm por passo informados, a mesma escala dos comandos; a proporção do curso só vale sem eles.
- `bin/multiarm.exe` traz tudo isso e também as mudanças não commitadas do outro programa em `multiarm/` (menus, câmera, driver serial, auditoria), que foram lidas e passam nos testes. `multiarm/projects/` é só documentação e fotos. `bin/multiarmc.exe` foi apagado por outro programa e continua assim: dá para recuperar do git.
- **T7:** o ajuste de velocidade vale para toda linha com F, menos `$...` e `G38`.
- **T8:** o erro era do teste, que dependia da ordem dos grupos e da pasta atual.
- Rode `test_multiarm_pascal` sem `MULTISUITE_CONFIG_DIR`: ele confere a pasta padrão.

### MultiArm: correções para o braço real (24/12/2026)

- Todo movimento do braço passa pela conferência da mesa (`multiarm_table.pas`), chamada pelo driver serial. Ao sair da posição de partida do Doctor só o destino é conferido: pelo desenho, nenhum caminho sai dela todo acima da mesa.
- O prazo da esteira cresce com o percurso.
- Calibração, decisão do usuário (24/12/2026): a câmera entende os ângulos dos segmentos e **o programa** se ajusta. É o botão **Ajustar o braço pela foto** (`BuildPosePlan`, `TMAServoCalibrator.Readings`): três fotos, braço parado, corrige ombro e cotovelo juntos. O ensaio com movimento ficou como opção. Falta provar com câmera, Google e braço reais.
- **Não mudar o firmware** (decisão do usuário, 24/12/2026): a cópia em `multiarm/firmware/` é idêntica à do Doctor e tudo se resolve no programa. Limites da placa que ficam: `BRACOOFF` não solta os servos (o programa avisa). `MOVEPASSO` não lê o fim de curso no caminho: o driver anda em trechos de 100 passos com `MOVEDIR=0` entre eles e para quando chega `FLGFIMA2=ON` (`BeltStep`). `POSFIMSERVA` não manda `flgComando=false`.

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

A fila completa está em `multiarm/docs/tasks.md`. Não comece estes itens sem a decisão indicada.

| Falta | Tarefas da fila | Depende de |
| --- | --- | --- |
| Detectar colisão | parte de L05 e L08 | C1 |
| Simulador 3D com bancada e peças | S01, S02 | C1 |
| Script Pascal com condições, laços e sensores | L07, A02 | C5 |
| Várias câmeras ao mesmo tempo, identificar a peça por IA e montagem | V04 a V06, A03, A04 | C8 |
| Drivers de braços comerciais (UR, ABB, KUKA, FANUC, Yaskawa, Dobot, UFACTORY) | E02 a E08 | escolher qual marca vem primeiro |
| Firmware do Doctor com parada durante o movimento | E01 | T4 e uma placa para compilar e testar |
| Ensaio na placa real | Q03 | o usuário presente na bancada |

O usuário autorizou em 21/12/2026 alterar a biblioteca CHATGPT. 

## Fila de espera dos outros programas

- Tabela de idiomas do MakePCB.
- Impressora de resina no SimuCNC.
- Fluxo RouterArt -> MakeRouter -> MultiCNC (anotado em 22/12/2026 após projeto prático `projects/face_cristo/`):
  - `MakeRouter.ImportRouterArt`: importar também material, datum, ferramentas e operações (hoje importa só as formas vetoriais);
  - Relevo 3D e texto com contorno de fonte no MakeRouter (Fase 6 / paridade com `laserart_fontoutline.pas`);
  - Padronizar extensão de G-code (`.nc` no RouterArt vs `.gcode` no MakeRouter);
  - MultiCNC (`CONTRATO_GCODE.md`): desenho do ponto de zero, uso de `MS-BOUNDS` no Frame/soft limits e aviso de troca de ferramenta (`MS-TOOL`, `MS-STAGE`) entre arquivos;
  - Modo `--export` sem GUI no `routeart.exe` e `makerouter.exe`.
