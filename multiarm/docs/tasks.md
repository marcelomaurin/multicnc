# MultiArm — fila de desenvolvimento
Atualizado em 20/12/2026. Todas as tarefas abaixo estão pendentes. Repositórios: **LIB = marcelomaurin/CHATGPT**; **APP = marcelomaurin/multicnc (multiarm)**; **REF = marcelomaurin/doctor ou cockpit_drone, somente leitura/referência**.

## Regra obrigatória para agentes de IA
Leia README.md, REQUISITOS.md, ARQUITETURA.md e PROTOCOLOS_E_REFERENCIAS.md antes de executar. Respeite dependências e escopo. Para cada tarefa: pesquisar o componente existente (fonte, testes, pacote, exemplos); reutilizar quando serve; estender quando parcial; implementar somente ausência comprovada. Registrar caminhos, commits, decisões, testes executados e resultados (não executado não é aprovado). A IA está autorizada a criar tarefas intermediárias neste tasks.md para cumprir os objetivos: usar ID filho (ex.: L02.1), indicar tarefa mãe, repositório, dependências, motivo, aceite e status. Não apagar requisitos nem declarar integração/homologação sem evidência. Alterações comuns são feitas no CHATGPT; MultiArm deve consumir componentes comuns. Evitar cópia duplicada. Parar e solicitar decisão se existir conflito de escopo, segurança, licença ou interface incompatível. Não executar hardware real automaticamente.

## Fase 0 — descoberta e portabilidade
- [x] D01 **LIB** — Inventariar TAI_Arm_robot, Viewer, pacote industrial, entradas, visão, scripts e componentes de automação existentes; produzir matriz reutilizar/estender/criar. Aceite: caminhos, símbolos e testes reais.
  - Feito em 20/12/2026, CHATGPT `1e0128d`: `pacote/DOC/AI Industrial/ROBOTICA_INVENTARIO.md`. Achados: `aiarm_robot.pas` mistura modelo, cinemática e GLScene (sem teste); não há contrato de driver, drivers comerciais, calibração, fusão nem motor de script na biblioteca; PascalScript existe na instalação do Lazarus (candidato para L07).
- [ ] D02 **REF/APP** — Inventariar Robo01, BRobotico, firmware e arquivos mecânicos/eletrônicos Doctor; identificar licença e protocolo de cada versão. Aceite: lista de arquivos e hashes/origem.
- [ ] D03 **APP** — Portar Robo01 para multiarm/src, renomear projeto MultiArm, remover dependências laboratoriais; manter programação por ensino/repetição. Dep.: D01,D02. Aceite: compilação Lazarus e abertura sem conexão física.
- [ ] D04 **APP** — Portar firmware e projeto mecânico Doctor para multiarm/firmware e multiarm/projects/doctor. Dep.: D02. Aceite: fontes, modelos, instruções, origem verificadas.
- [ ] D05 **LIB/APP** — Documentar contratos versionados e estratégia Git entre repositórios. Dep.: D01. Aceite: API pública acordada e revisão rastreável.

## Fase 1 — biblioteca de automação (CHATGPT)
- [x] L01 **LIB** — Reaproveitar/estender modelo de juntas existente: cadeia, tipos rotativa/prismática, geometria, limites, velocidade, TCP e perfil JSON. Dep.: D01. Aceite: testes de serialização e diferentes eixos.
  - Feito em 20/12/2026, CHATGPT `1e0128d`: `pacote/AI Industrial/airobot_model.pas` (`TAIRobotModel`, perfil `CHATGPT.RobotProfile` v1, cinemática direta com orientação, importação do JSON do `TAI_Arm_robot` sem converter geometria, com aviso). Decisão: núcleo novo sem interface; o `TAI_Arm_robot` continua para desenho. Teste `tests/test_airobot_model.lpr`: 34 verificações aprovadas (braço plano 2R, cartesiano, SCARA, base girada, limites, ida e volta do JSON, versão futura recusada, importação da amostra de 4 eixos).
- [x] L02 **LIB** — Classe-base de driver e registro por modelo/controlador; capacidades, conexão, telemetria, estados, erros, movimento, garra/I/O, espera e parada; transportes serial/TCP/UDP/HTTP existentes. Dep.: D01,D05. Aceite: driver fake e contrato sem UI.
  - Feito em 20/12/2026, CHATGPT `1e0128d`: `airobot_driver.pas` (`TAIRobotDriver`, `RegisterRobotDriver`/`CreateRobotDriver`), `airobot_fakedriver.pas` (`fake`). Habilitação explícita; driver físico exige `AuthorizePhysicalMotion` e perfil com modo físico; recebido ≠ concluído; rejeitado não transmite; capacidades = perfil ∩ driver; origem da posição declarada. E/S digital e transportes ficam para L03/L04. Teste `tests/test_airobot_driver.lpr`: 51 verificações aprovadas, 10 execuções seguidas estáveis. Observação: D05 (documento de contrato entre repositórios) ainda pendente; o contrato está descrito no inventário.
- [ ] L03 **LIB** — Driver Doctor para protocolo confirmado, distinguir legado Robo01 de MOVESERVO; parser, validação, timeout, ACK e estado. Dep.: L02,D02. Aceite: testes de quadros válidos/inválidos, perda de link.
- [ ] L04 **LIB** — Thread de comunicação, fila, cancelamento, watchdog, confirmação e logs; inspiração Cockpit Drone. Dep.: L02. Aceite: testes de desconexão e cancelamento.
- [ ] L05 **LIB** — Cinemática direta/inversa e planejamento por tipo; aproveitar solver CCD existente quando adequado, incluir orientação quando necessária, limites, singularidade e colisão. Dep.: L01. Aceite: casos alcançáveis/inviáveis por topologia; não simular suporte inexistente.
- [ ] L06 **LIB** — Executor determinístico de automação, gravador de movimentos e formato versionado, pausa/repetição/passo a passo. Dep.: L02,L04,L05. Aceite: roundtrip e sequência repetível em fake.
- [ ] L07 **LIB** — Integrar mecanismo Pascal existente; API restrita, comandos tipados, variáveis, loops, condição, espera, callbacks de visão e orçamento de execução. Dep.: D01,L06. Aceite: scripts de exemplo e rejeição de operações não autorizadas.
- [ ] L08 **LIB** — Segurança determinística, validadores e estado de habilitação explícita, falha segura e limites. Dep.: L02,L04,L05. Aceite: rejeição de comandos inválidos antes de transmissão.
  - [x] L08.1 (mãe L08, LIB, dep. L01/L02) — Validação antes da transmissão: quantidade de juntas, valores inválidos, limites, velocidade, curso da garra (`airobot_safety.pas`); habilitação explícita e falha que exige reconhecimento. Coberto por `test_airobot_driver`. Falta em L08: limites de espaço de trabalho, colisão, vigia de comunicação (L04) e política de garra em falha.

## Fase 2 — equipamentos e firmware
- [ ] E01 **APP** — Separar firmware Doctor genérico do transporte laboratorial, corrigir condição de acionamento, limites de eixo, escalas, bloqueios, parser e confirmação; preservar fontes de referência. Dep.: D04,L03,L08. Aceite: compilação para placa identificada, testes de protocolo e parada; sem alegar ensaio físico.
- [ ] E02 **LIB** — Driver Universal Robots (URScript, RTDE, Dashboard por capacidade). Dep.: L02,L04,L08. Aceite: vetores de protocolo e fake/virtual.
- [ ] E03 **LIB** — Driver ABB (RWS; EGM somente se permitido e validado). Dep.: L02,L04,L08. Aceite: mocks e modos suportados explícitos.
- [ ] E04 **LIB** — Driver KUKA (EthernetKRL/RSI/mxAutomation conforme opção). Dep.: L02,L04,L08. Aceite: protocolo verificado, mock e restrições.
- [ ] E05 **LIB** — Driver FANUC (KAREL/USM). Dep.: L02,L04,L08. Aceite: sessão mock e erros.
- [ ] E06 **LIB** — Driver Yaskawa (HSES/YMConnect conforme controlador). Dep.: L02,L04,L08. Aceite: testes de mensagens e estados.
- [ ] E07 **LIB** — Driver Dobot (TCP por versão). Dep.: L02,L04,L08. Aceite: comandos/feedback em mock.
- [ ] E08 **LIB** — Driver UFACTORY (SDK ou protocolo documentado; reutilizar Modbus quando cabível). Dep.: L02,L04,L08. Aceite: testes e capacidades.
- [ ] E09 **APP** — Catálogo/perfis de fabricantes e tipos; indicar estágio (descrição/driver/teste/simulação/hardware). Dep.: L01,L02,E01–E08 conforme disponibilidade. Aceite: seleção por modelo sem alterar aplicação.
 
## Fase 3 — visão e IA (CHATGPT)
- [ ] V01 **LIB** — Captura de múltiplas câmeras, IDs, timestamps, resolução, cache e sincronização; examinar TAIOpenCV/TAIFrameBuffer/AI Input. Dep.: D01. Aceite: duas fontes independentes, perda de uma fonte sinalizada.
- [ ] V02 **LIB** — Calibração intrínseca/extrínseca, câmera fixa ou na junta (hand-eye), referenciais base/TCP/cena. Dep.: V01,L01. Aceite: transformações testadas, erro de calibração documentado.
- [ ] V03 **LIB** — Detector de peça e estimativa de pose 2D/3D por métodos adequados; IA para identidade/classificação; escore e validade temporal. Dep.: V01,V02. Aceite: peça nominal, deslocada, girada, ausente e ambígua.
- [ ] V04 **LIB** — Fusão multicâmera, associação e rejeição de observações incompatíveis. Dep.: V02,V03. Aceite: testes com oclusão e conflito.
- [ ] V05 **LIB** — Correção visual da pose nominal, replanejamento limitado e validado; integração com executor Pascal e política de erro. Dep.: V03,V04,L05,L06,L08. Aceite: pick-and-place adaptado sem sair de limites; peça impossível rejeitada.
- [ ] V06 **LIB** — Verificação de pega, destino e montagem, logs/evidências e recuperação parametrizada. Dep.: V05. Aceite: resultado correto/incorreto distinguido e falhas registradas.

## Fase 4 — aplicação e simulador
- [ ] A01 **APP** — Interface MultiArm baseada em Robo01: catálogo, conexão, operação manual/juntas, joystick, telemetria, gravação. Dep.: D03,L02,L06,E09. Aceite: ensina, salva, carrega e reproduz com driver fake.
- [ ] A02 **APP** — Editor Pascal e passos, breakpoints/pausa, repetição, validação e histórico. Dep.: A01,L07. Aceite: alteração do roteiro sem recompilar.
- [ ] A03 **APP** — Configuração 3D de bancada, peças, ferramenta e múltiplas câmeras selecionando ponto/orientação/vínculo; interface de calibração e monitor. Dep.: L01,V01,V02. Aceite: salvar/reabrir cena e câmeras.
- [ ] S01 **LIB** — Backend/driver simulador com mesmo contrato, estados e telemetria, sem porta real. Dep.: L02,L05,L08. Aceite: mesmo script executa no fake/simulador.
- [ ] S02 **APP** — Executável simulador 3D independente, reaproveitar Viewer e motores existentes; importar modelos do Doctor e modelos genéricos. Dep.: S01,D04. Aceite: robô, mesa, peças, juntas e colisões visíveis.
- [ ] S03 **APP/LIB** — Câmeras sintéticas, simular deslocamento/rotação/oclusão da peça e falhas; alimentar pipeline real de visão, sem usar pose privilegiada como resultado de reconhecimento. Dep.: S02,V01,V03. Aceite: imagens por câmera e cenários reproduzíveis.
- [ ] A04 **APP** — Integrar IA/visão à sequência; interface para selecionar câmeras e tolerâncias; exibir correções e inspeção final. Dep.: A02,A03,V05,V06,S03. Aceite: demo nominal, deslocada e ausente.
- [ ] A05 **APP** — Integração MultiSuite, atalhos, atualização, build e instalador; integração MultiCAD/MultiAssembly/MultiProject quando contratos existentes permitirem. Dep.: A01–A04,S02. Aceite: compilação/testes e manifesto de dependência CHATGPT.

## Fase 5 — validação e entrega
- [ ] Q01 **LIB** — Testes unitários de perfis, transportes, drivers, cinemática, scripts, calibração, fusão, limites e falhas; regressões do pacote industrial. Dep.: L/V/E correspondentes. Aceite: logs reproduzíveis.
- [ ] Q02 **APP** — Teste fim a fim nominal, deslocado, girado, ocluído, ausente, perda de comunicação, limite e parada; mesma automação em simulação. Dep.: A04,S03. Aceite: relatório com métricas e evidências.
- [ ] Q03 **APP/LIB** — Ensaios de hardware por controlador/modelo somente em bancada autorizada e avaliação de risco; separar testes físicos de simulados. Dep.: Q01,Q02 e autorização específica. Aceite: relatório por equipamento ou marcado não testado.
- [ ] Q04 **APP** — Manual usuário e desenvolvedor, exemplos, lista compatibilidade real, versão e release, sem afirmar homologação. Dep.: A05,Q01,Q02. Aceite: instalação, exemplos e documentação coerentes.
