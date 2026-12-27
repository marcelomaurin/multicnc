# MultiPhysics — Plano geral de evolução para robótica, CNC e automação
Data: 26/12/2026 | Estado: PLANEJADO, não implementado | Ramo de referência: fila

## 1. Visão e posicionamento
Evoluir o MultiPhysics como ambiente de engenharia e gêmeo digital especializado em máquinas CNC, robôs, eletrônica de controle e automação. ANSYS, COMSOL e simuladores de robótica servem como referências de qualidade, verificação e usabilidade; não é objetivo copiar todos os seus módulos. Preservar o FEM, CFD, circuitos e integrações já existentes. O MultiPhysics simula; o MultiCNC permanece responsável pelo controle da máquina física.

## 2. Estado inicial e limites
O README 0.2.2 declara FEM linear TET4/TET10, térmica permanente, termomecânica, modal, contato colado, CalculiX opcional, circuitos, runtime eletromecânico, CNC virtual e CFD estimativo. Isso não equivale a validação experimental. STL é inspecionado como superfície, sem malha FEM volumétrica. CalculiX real e pacotes homologados ainda exigem verificação. Nenhuma funcionalidade abaixo deve ser marcada como concluída sem código, teste e evidência.

## 3. Entregas por área
### A. Fundação e confiabilidade
- Inventariar código, testes, dependências, formatos e contratos entre módulos; identificar duplicações e regressões.
- Estabelecer build reproduzível Lazarus/FPC para Windows e Linux, testes console, CI, fixtures, cobertura de erros e desempenho.
- Padronizar unidades SI, coordenadas, transformações, precisão, tolerâncias, mensagens, versionamento e migração de projetos.
- Registrar proveniência, solver, versão, hipóteses, qualidade de malha, convergência, incerteza e fidelidade ESTIMATIVA/ENGENHARIA/VALIDADO em tela e exportações.
- Criar benchmarks analíticos, comparação independente com CalculiX real e ensaios físicos quando disponíveis.

### B. Núcleo mecânico e FEM
- Auditar matrizes, condições de contorno, cargas, reações, contatos, elementos TET4/TET10, solvers e pós-processamento.
- Validar estática, térmica, termomecânica e modal; adicionar malha volumétrica de geometrias CAD/STL com verificação de qualidade.
- Evoluir gradualmente para térmica transiente, contato com atrito/separação, plasticidade e grandes deslocamentos, cada um com benchmark.
- Incorporar vibração forçada, amortecimento, rigidez de conjuntos, folgas, backlash, fadiga e efeitos térmicos relevantes a máquinas.
- Manter CFD como estimativa até validação; priorizar refrigeração, fluxo de ar e remoção de calor de motores/spindles.

### C. Cinemática e dinâmica de robôs
- Modelo hierárquico de elos/juntas (revoluta, prismática), referenciais, limites, massas, inércias e centros de massa.
- Cinemática direta e inversa, jacobiano, singularidades, espaço de trabalho, velocidades e acelerações.
- Dinâmica de juntas, gravidade, torque, atrito, transmissão, redutores, flexibilidade e consumo.
- Planejamento de trajetória, interpolação, jerk, perfis trapezoidais/S-curve, colisão e distância de segurança.
- Sensores virtuais (encoder, fim de curso, IMU, força, corrente) e ruído configurável.
- Importação de braços/montagens do MultiAssembly; comparação entre trajetória comandada e simulada.

### D. Máquinas CNC
- Eixos lineares/rotativos, cartesianas, pórticos, mesas móveis, cinemáticas alternativas e múltiplos eixos.
- Motor de passo, servo, spindle, drivers, fuso, correia, cremalheira, guias, massa, inércia e carga.
- Curvas torque × velocidade, microstepping, aceleração/jerk, perda de passos, estol, limites e homing.
- Força de corte, deflexão, chatter/ressonância, erro dimensional, temperatura, potência e consumo, com hipóteses explícitas.
- Simulação segura de G-code, movimentos rápidos, ferramenta/peça, envelope, colisão, limites e estimativa de tempo.
- Perfis para router, laser e impressora 3D; diferenças físicas documentadas (laser não usa força de corte).
- Primeiro incremento: um eixo com massa, fuso, motor de passo, torque, aceleração, limites e perda de passos; depois XYZ e máquinas completas.

### E. Eletrônica, firmware e controle
- Fontes, drivers, motores, sensores, encoders, relés, proteção, dissipação e falhas.
- Circuitos DC/transientes com modelos verificáveis; separar simulador de placa simplificado de SPICE completo.
- Controle PID/PI, malha aberta/fechada, saturação, amostragem, latência e resposta a perturbações.
- Integrar MakePCB/LaserPCB, perfis de MCU e firmware suportados; não afirmar suporte universal a ESP32/ARM/PIC.
- Injeção de falhas: perda de alimentação, sobrecorrente, sensor desconectado, falha de endstop, comunicação e parada.

### F. Gêmeo digital e integração MultiSuite
- Contrato versionado entre MultiCAD → MultiAssembly → MultiPhysics → MultiCNC.
- Preservar geometria, materiais, referenciais, juntas, conexões, cargas e parâmetros na importação/exportação.
- Cena 3D com reprodução de trajetória, resultados por cores, gráficos temporais, comparação comandado × simulado e relatórios.
- Importação opcional de telemetria real para comparar simulação e medição; exigir consentimento e isolamento.
- Nunca enviar comandos a máquinas físicas a partir do MultiPhysics; exportações para MultiCNC exigem validação independente e confirmação do operador.

### G. Experiência do usuário
- Assistentes para configurar CNC, braço robótico e testes de bancada; modelos e exemplos completos.
- Painel de propriedades, biblioteca de componentes, editor de juntas/cargas/contatos, timeline e visualização de falhas.
- Alertas de unidades, restrições insuficientes, malha ruim, resultado não convergido e hipótese inválida.
- Relatórios PDF/CSV/JSON, gráficos, documentação, tutoriais e exemplos reproduzíveis.

## 4. Fases e ordem de implementação
**F0 — Auditoria e baseline:** mapear código e contratos, compilar, rodar testes existentes, registrar falhas e métricas. Aceite: relatório com comandos, ambiente e resultados reproduzíveis.
**F1 — Eixo virtual isolado:** modelo determinístico de eixo de passo, fuso/correia, massa, aceleração, torque, limites e perda de passo, sem I/O físico. Aceite: testes analíticos de unidades, cinemática, dinâmica, bordas e falhas.
**F2 — CNC XYZ:** sincronização multi-eixos, G-code, trajetórias, homing virtual, limites, colisões e telemetria simulada. Aceite: cenários de movimento e segurança com resultados conhecidos.
**F3 — Robótica:** juntas, cinemática direta/inversa, singularidades, trajetória e colisões; depois torque e sensores. Aceite: benchmarks de manipuladores simples e casos degenerados.
**F4 — Integração:** contratos MultiCAD/MultiAssembly/MakePCB/MultiCNC, importação e exportação versionadas, UI 3D e relatórios. Aceite: exemplo ponta a ponta sem perda de unidades e referenciais.
**F5 — Engenharia avançada:** FEM CAD/STL, térmica transiente, vibração, contato, não linearidades e validação de CFD conforme prioridade. Aceite: benchmark independente e declaração de limites.
**F6 — Validação e distribuição:** testes Windows/Linux, CI, desempenho, documentação de usuário, exemplos, instalador e ensaios físicos controlados. Aceite: evidências e matriz de compatibilidade.

## 5. Critérios obrigatórios por tarefa
Cada implementação terá: ID, requisito, arquivos afetados, hipótese física, equações e unidades, caso de teste analítico, casos extremos, tolerância, risco de segurança, documentação, commit e estado (PENDENTE/EM ANDAMENTO/TESTADO/VALIDADO). Nenhum resultado recebe rótulo VALIDADO sem comparação com referência independente apropriada. Nenhum teste em hardware real é presumido.

## 6. Riscos e decisões
- Evitar reescrita ampla; desenvolver em módulos independentes e integrar por interfaces estáveis.
- Não confundir previsão de perda de passo, colisão ou estabilidade com garantia de segurança física.
- Separar modelos rápidos de pré-dimensionamento de solvers de engenharia; indicar incerteza.
- Compatibilidade de versões e migração dos projetos .mphys e montagens existentes são requisitos.
- Prioridade de produto: robótica/CNC/automação; recursos gerais de CAE entram quando apoiam esse objetivo.

## 7. Próxima ação
Executar F0, localizar runtime atual de eixos, modelos de motores, testes e contratos. Só então detalhar as tarefas de F1 com arquivos e assinaturas reais. Este documento é o escopo geral; não afirma que as entregas já foram implementadas.
