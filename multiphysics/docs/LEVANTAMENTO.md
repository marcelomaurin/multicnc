# PF0 — Levantamento do MultiPhysics

Data: 27/12/2026. Agente: ChatGPT. Ramo: fila. Base de leitura imutável: `edb8784b6837794ec46194a8bdbf598191fadc3f`. Estado: **Entregue para revisão / não aceito**. Nenhuma alteração em código executável. Evidências de compilação, testes, medições e capturas incorporadas da base Linux do Claude e da CI; Windows permanece não testado.

## 1. Compilação, testes e reprodutibilidade

Inventário de 70 unidades e 45 programas de teste. Leitura por ChatGPT da revisão publicada `edb8784b6837794ec46194a8bdbf598191fadc3f`. O ambiente ChatGPT não dispõe de FPC/Lazarus/Xvfb nem checkout local (Git HTTPS retornou falha de certificado, sem contornar TLS). **A compilação e a execução foram realizadas pelo Claude e corroboradas pela CI do GitHub;** veja [base Linux do Claude](tarefas/entregas/PF0/base_linux/README.md). Claude usou `f97397a`, árvore limpa, diferenças documentais em relação à base de leitura; Linux x86_64, FPC 3.2.2, Lazarus 3.0, GTK2, 1360 × 880, sem CalculiX.

| Comando e executor | Resultado |
| --- | --- |
| `python3 tools/verify_suite.py console multiphysics` (Claude) | 41 PASS, 1 FAIL, 42 compilados; log em [testes_console.txt](tarefas/entregas/PF0/base_linux/testes_console.txt) |
| `lazbuild --ws=gtk2 -B multiphysics/src/app/multiphysics.lpi` (Claude) | compilação exit 0 |
| `xvfb-run -a` com test_board_ui, test_document_ui, test_wizard_ui (Claude) | 2 PASS, 1 FAIL |
| `multiphysics --capture=<tipo> <arquivo.png>` (Claude) | 13 capturas em [telas](tarefas/entregas/PF0/base_linux/telas/) |
| `bash tests/run_all.sh` (GitHub Actions, Linux) | MultiPhysics: 41 PASS e 1 FAIL; saída integral relevante na seção 9 |
| `python3 tools/verify_suite.py gui --run` (GitHub Actions, Linux) | app e 3 projetos GUI compilados, comando global exit 1 por falhas de outros módulos |
| `C:\lazarus\lazbuild.exe --cpu=x86_64 --os=win64 --ws=win32 multiphysics\src\app\multiphysics.lpi` | Windows não executado |

| Teste | Execução | Evidência de resultado |
| --- | --- | --- |
| `tests/test_actuator_scheduler.lpr` | PASS — Linux, base Claude | PASS actuator scheduler pos=0.031416 |
| `tests/test_assembly_contact.lpr` | PASS — Linux, base Claude | PASS contato colado e importacao da montagem (21 verificacoes) |
| `tests/test_avr.lpr` | PASS — Linux, base Claude | PASS ATmega328P com programa real do Arduino (22 verificacoes) |
| `tests/test_board.lpr` | PASS — Linux, base Claude | PASS placa com ATmega328P: analise e programa rodando (47 verificacoes) |
| `tests/test_board_faults.lpr` | FAIL — Linux, base Claude | EFOpenError: Unable to open file projects/samples/arduino/01_semaforo/semaforo.mpcb; da raiz: PASS defeitos de placa (25 verificacoes) |
| `tests/test_board_ui.lpr` | PASS — Linux, base Claude | 24 verificações (base Claude) |
| `tests/test_buoyancy.lpr` | PASS — Linux, base Claude | PASS buoyancy |
| `tests/test_ccx.lpr` | PASS — Linux, base Claude | PASS integracao CalculiX (35 verificacoes) |
| `tests/test_cfd.lpr` | PASS — Linux, base Claude | PASS escoamento externo (Lattice Boltzmann) (38 verificacoes) |
| `tests/test_circuit_netlist.lpr` | PASS — Linux, base Claude | PASS netlist e circuitos (36 verificacoes) |
| `tests/test_cnc_cycle.lpr` | PASS — Linux, base Claude | PASS CNC X=100mm, lost-step, limit and protection |
| `tests/test_common_electronics.lpr` | PASS — Linux, base Claude | PASS common electronics |
| `tests/test_degradation_faults.lpr` | PASS — Linux, base Claude | PASS degradation corrosion oxidation short circuit |
| `tests/test_digital_power.lpr` | PASS — Linux, base Claude | PASS digital and power electronics |
| `tests/test_document_ui.lpr` | PASS — Linux, base Claude | 17 verificações (base Claude) |
| `tests/test_document_workflow.lpr` | PASS — Linux, base Claude | PASS documento, historico, STL e descoberta CalculiX (17 verificacoes) |
| `tests/test_electromagnetics.lpr` | PASS — Linux, base Claude | PASS electromagnetics |
| `tests/test_energy_chemistry.lpr` | PASS — Linux, base Claude | PASS energy and chemistry |
| `tests/test_environment.lpr` | PASS — Linux, base Claude | PASS environment |
| `tests/test_extended_models.lpr` | PASS — Linux, base Claude | PASS extended component models |
| `tests/test_fem_benchmarks.lpr` | PASS — Linux, base Claude | PASS benchmarks FEM B1-B8 (32 verificacoes) |
| `tests/test_geometry_mesh.lpr` | PASS — Linux, base Claude | PASS geometria e malha (58 verificacoes) |
| `tests/test_graph_runtime.lpr` | PASS — Linux, base Claude | PASS graph runtime components=6 links=6 |
| `tests/test_hydro.lpr` | PASS — Linux, base Claude | PASS atmosfera e flutuacao (23 verificacoes) |
| `tests/test_integration_suite.lpr` | PASS — Linux, base Claude | PASS integrated CNC machine components=7 telemetry=101 |
| `tests/test_machine_faults.lpr` | PASS — Linux, base Claude | PASS machine faults |
| `tests/test_machine_xyz.lpr` | PASS — Linux, base Claude | PASS CNC XYZ + spindle |
| `tests/test_materials.lpr` | PASS — Linux, base Claude | PASS expanded materials library |
| `tests/test_mcu.lpr` | PASS — Linux, base Claude | PASS MCU peripherals and program |
| `tests/test_mcu_graph.lpr` | PASS — Linux, base Claude | PASS MCU por eventos e grafo (10 verificacoes) |
| `tests/test_mcu_stepper.lpr` | PASS — Linux, base Claude | PASS ESP32 -> STEP/DIR = 200 |
| `tests/test_mechanics.lpr` | PASS — Linux, base Claude | PASS gravity traction friction motion |
| `tests/test_mna.lpr` | PASS — Linux, base Claude | PASS MNA divider Vmid=5.000 |
| `tests/test_newton_ode.lpr` | PASS — Linux, base Claude | MultiPhysics Newton/ODE: OK (Vd=0.6505 V, ripple=1.51 V, DP45 630 passos, Van der Pol T=6.6600) |
| `tests/test_physical_devices.lpr` | PASS — Linux, base Claude | PASS physical devices |
| `tests/test_project_analysis.lpr` | PASS — Linux, base Claude | PASS projeto e analise (30 verificacoes) |
| `tests/test_rigidbody.lpr` | PASS — Linux, base Claude | PASS rigidbody 6DOF |
| `tests/test_runtime.lpr` | PASS — Linux, base Claude | PASS coupled runtime t=10.00 V=23.81 I=3.74 speed=100.37 temp=25.85 |
| `tests/test_samples.lpr` | PASS — Linux, base Claude | PASS exemplos de projects/samples (131 verificacoes) |
| `tests/test_scheduler.lpr` | PASS — Linux, base Claude | PASS scheduler V=12.00 I=0.100 |
| `tests/test_studies.lpr` | PASS — Linux, base Claude | PASS estudos e tipos de teste (66 verificacoes) |
| `tests/test_system_models.lpr` | PASS — Linux, base Claude | PASS modelos de sistema (30 verificacoes) |
| `tests/test_transient_nonlinear.lpr` | PASS — Linux, base Claude | PASS transient and nonlinear models |
| `tests/test_unified_merge.lpr` | PASS — Linux, base Claude | PASS Assembly + electrical unified contract |
| `tests/test_wizard_ui.lpr` | FAIL — Linux, base Claude | erro 232 ao executar SolveClick (cthreads ausente) |

Duas falhas de infraestrutura de teste, não ignoradas: board_faults exige raiz (Claude executou da raiz e passou os 25 checks); wizard_ui aborta por falta de cthreads no Linux antes de Interfaces; ainda não corrigido. A PF0 só registra. As duas correções ficam para uma ficha de código, a combinar com Claude. Nenhum teste foi afrouxado. CalculiX externo real não foi executado.

## 2. Mapa das unidades

Consumidores e testes indicam referência textual direta ao identificador da unidade nos arquivos .pas/.lpr lidos (comentários removidos); não garantem cobertura de cada método, nem ausência de consumidor fora do módulo. Prefixos omitidos nas duas últimas colunas: `multiphysics_` e `test_`. Linhas contam a quebra final. Unidades sem consumidor nem teste interno direto: marcar para triagem, **não remover**. O ponto de entrada `src/app/multiphysics.lpr` carrega main/i18n e contexto de tarefa da suíte.

| Unidade | Linhas | Responsabilidade | Consumidores internos diretos | Testes com referência direta |
| --- | ---: | --- | --- | --- |
| `src/app/multiphysics_i18n.pas` | 777 | Tabela traduzida da interface | app/multiphysics.lpr | wizard_ui |
| `src/app/multiphysics_main.pas` | 4581 | Janela principal, fluxo, documentos, execução e visualização | app/multiphysics.lpr | board_ui, document_ui, wizard_ui |
| `src/ccx/multiphysics_ccx.pas` | 644 | Exportação e leitura do resultado CalculiX | main, analysis | ccx, document_workflow |
| `src/core/multiphysics_board.pas` | 725 | Importação de placa e diagnóstico de rede | boardsim, boardstation | board, board_faults, board_ui, samples |
| `src/core/multiphysics_energy_chemistry.pas` | 38 | Combustíveis, baterias e energia química | nenhum interno localizado | energy_chemistry, system_models |
| `src/core/multiphysics_environment.pas` | 27 | Parâmetros de ambiente e presets | main, scenario, buoyancy | buoyancy, environment |
| `src/core/multiphysics_history.pas` | 74 | Histórico de snapshots JSON | main | document_workflow |
| `src/core/multiphysics_materials.pas` | 106 | Biblioteca e propriedades de materiais | main, assembly_import | assembly_contact, degradation_faults, materials, project_analysis, studies |
| `src/core/multiphysics_project.pas` | 690 | Documento .mphys, geometria, cargas e parâmetros | main, analysis, assembly_import, coupling, solver | assembly_contact, document_ui, document_workflow, project_analysis, studies, system_models, wizard_ui |
| `src/core/multiphysics_scenario.pas` | 17 | Tipo de cenário e nível de fidelidade | main, analysis | assembly_contact, project_analysis, studies |
| `src/core/multiphysics_tests.pas` | 217 | Catálogo de 13 análises e etapas | main, wizard | board_ui, studies, wizard_ui |
| `src/core/multiphysics_types.pas` | 44 | Tipos de material e física | main, energy_chemistry, environment, materials, project, tests, analysis, assembly_import, degradation, fatigue, coupling, solver | assembly_contact, degradation_faults, document_workflow, materials, project_analysis, studies, system_models, wizard_ui |
| `src/core/multiphysics_units.pas` | 69 | Conversões SI e interface | main | project_analysis |
| `src/dynamics/multiphysics_buoyancy.pas` | 14 | Empuxo de corpo rígido | main | buoyancy |
| `src/dynamics/multiphysics_cfd.pas` | 1158 | CFD por Lattice Boltzmann D3Q19 | main | cfd |
| `src/dynamics/multiphysics_hydro.pas` | 303 | Atmosfera, arrasto e estabilidade hidrostática | main | hydro, studies |
| `src/dynamics/multiphysics_mechanics.pas` | 36 | Atrito e movimento linear | nenhum interno localizado | mechanics |
| `src/dynamics/multiphysics_rigidbody.pas` | 17 | Estado de corpo rígido | main, buoyancy, mechanics | buoyancy, rigidbody |
| `src/dynamics/multiphysics_vector.pas` | 15 | Vetores tridimensionais | main, ccx, project, buoyancy, cfd, hydro, mechanics, rigidbody, analysis, fem, sparse, assembly_import, geometry, stl, contact, mesh, view3d | assembly_contact, buoyancy, ccx, cfd, fem_benchmarks, geometry_mesh, hydro, mechanics, project_analysis, rigidbody, studies |
| `src/examples/multiphysics_cnc_reference.pas` | 9 | Grafo de CNC de referência | nenhum interno localizado | integration_suite |
| `src/examples/multiphysics_cnc_stepper.pas` | 9 | Grafo de CNC com motores de passo | nenhum interno localizado | nenhum direto localizado |
| `src/fem/multiphysics_analysis.pas` | 553 | Orquestração da análise FEM | main | assembly_contact, project_analysis, studies |
| `src/fem/multiphysics_fem.pas` | 1271 | Elementos TET4/TET10, térmica, modal | ccx, analysis | ccx, fem_benchmarks |
| `src/fem/multiphysics_sparse.pas` | 1078 | Álgebra esparsa, Cholesky e PCG | main, ccx, analysis, fem | ccx, fem_benchmarks |
| `src/geometry/multiphysics_assembly_import.pas` | 260 | Importa peças do MultiAssembly | main | assembly_contact, studies |
| `src/geometry/multiphysics_geometry.pas` | 371 | Primitivas e transformações | main, project, cfd, hydro, analysis, fem, assembly_import, stl, contact, mesh, view3d | assembly_contact, ccx, cfd, fem_benchmarks, geometry_mesh, hydro, project_analysis, studies |
| `src/geometry/multiphysics_stl.pas` | 157 | Superfície STL para inspeção | main | document_workflow |
| `src/instruments/multiphysics_instruments.pas` | 15 | Instrumentação de snapshots | nenhum interno localizado | integration_suite, system_models |
| `src/instruments/multiphysics_machine_instruments.pas` | 9 | Instrumentação do runtime CNC | nenhum interno localizado | nenhum direto localizado |
| `src/mesh/multiphysics_contact.pas` | 390 | Contato colado por amarração | ccx, analysis, fem | assembly_contact, ccx |
| `src/mesh/multiphysics_mesh.pas` | 1284 | Malhador tetraédrico e qualidade | main, ccx, cfd, hydro, analysis, fem, sparse, stl, contact, view3d | assembly_contact, ccx, cfd, document_workflow, fem_benchmarks, geometry_mesh, hydro, studies |
| `src/runtime/multiphysics_avr.pas` | 1348 | Simulador de instruções ATmega328P | boardsim | avr, board, samples |
| `src/runtime/multiphysics_axis_control.pas` | 17 | Comandos de eixo, limites e proteção | machine_runtime | cnc_cycle |
| `src/runtime/multiphysics_boardsim.pas` | 706 | Integra AVR e circuito | boardstation | board, board_faults, board_ui, samples |
| `src/runtime/multiphysics_circuit_models.pas` | 26 | Modelos elétricos reduzidos | nenhum interno localizado | extended_models |
| `src/runtime/multiphysics_cnc_program.pas` | 370 | Parser e verificador G-code | main | studies |
| `src/runtime/multiphysics_common_electronics.pas` | 33 | Modelos de componentes eletrônicos | nenhum interno localizado | common_electronics |
| `src/runtime/multiphysics_component_library.pas` | 143 | Fábrica de componentes de grafo | cnc_reference, cnc_stepper, graph_runtime, unified_import | actuator_scheduler, mcu_graph, scheduler |
| `src/runtime/multiphysics_components.pas` | 44 | Fonte, motor DC, carga, PID e térmica | main, faults, runtime | studies, system_models |
| `src/runtime/multiphysics_degradation.pas` | 19 | Corrosão e degradação | main, fatigue | degradation_faults, studies |
| `src/runtime/multiphysics_digital_power.pas` | 36 | Portas lógicas, temporizador e potência | nenhum interno localizado | digital_power, mcu_stepper, system_models |
| `src/runtime/multiphysics_electrical_faults.pas` | 15 | Modela falhas elétricas | nenhum interno localizado | degradation_faults |
| `src/runtime/multiphysics_electromagnetics.pas` | 34 | Campos magnéticos e bobinas | nenhum interno localizado | electromagnetics, system_models |
| `src/runtime/multiphysics_fatigue.pas` | 182 | Vida útil, curva S-N e Miner | main | studies |
| `src/runtime/multiphysics_faults.pas` | 11 | Injeção de falhas no runtime DC | nenhum interno localizado | nenhum direto localizado |
| `src/runtime/multiphysics_graph.pas` | 70 | Grafo de componentes e conexões | main, cnc_reference, cnc_stepper, component_library, graph_runtime, machine_runtime, scheduler, unified_import | actuator_scheduler, graph_runtime, integration_suite, mcu_graph, scheduler, unified_merge |
| `src/runtime/multiphysics_graph_runtime.pas` | 19 | Executa grafo no runtime DC | main | graph_runtime, integration_suite, mcu_graph |
| `src/runtime/multiphysics_machine_faults.pas` | 80 | Injeta falhas no eixo CNC | main | machine_faults, system_models |
| `src/runtime/multiphysics_machine_runtime.pas` | 316 | Runtime CNC com rampas e proteção | main, machine_instruments, machine_faults | machine_faults, machine_xyz, system_models |
| `src/runtime/multiphysics_mcu.pas` | 31 | Perfis de microcontrolador virtual | mcu_program | mcu, mcu_graph, mcu_stepper |
| `src/runtime/multiphysics_mcu_program.pas` | 147 | Sequência de instruções/eventos de MCU | nenhum interno localizado | mcu, mcu_graph |
| `src/runtime/multiphysics_motion_models.pas` | 28 | Motor de passo por pulso, servo, BLDC e transmissão | scheduler | extended_models |
| `src/runtime/multiphysics_physical_devices.pas` | 31 | Atuadores e motores reduzidos | nenhum interno localizado | physical_devices |
| `src/runtime/multiphysics_runtime.pas` | 25 | Simulação de motor e controle | main, graph_runtime | runtime, studies, system_models |
| `src/runtime/multiphysics_runtime_types.pas` | 13 | Relógio e snapshots eletromecânicos | main, instruments, components, faults, graph_runtime, runtime, scheduler, coupling | actuator_scheduler, graph_runtime, integration_suite, runtime, scheduler, studies, system_models |
| `src/runtime/multiphysics_scheduler.pas` | 29 | Agendador de fases do grafo | nenhum interno localizado | actuator_scheduler, scheduler |
| `src/runtime/multiphysics_stepper_physics.pas` | 10 | Contagem de passos e perda por torque | machine_runtime | cnc_cycle |
| `src/runtime/multiphysics_unified_import.pas` | 35 | Conversão de componentes de montagem em grafo | nenhum interno localizado | unified_merge |
| `src/solver/multiphysics_circuit_newton.pas` | 877 | MNA não linear e Newton global | boardsim, netlist | board, newton_ode |
| `src/solver/multiphysics_coupling.pas` | 86 | Acoplamento runtime para FEM | main | integration_suite, system_models |
| `src/solver/multiphysics_mna.pas` | 78 | MNA linear DC | scheduler | mna, system_models, transient_nonlinear |
| `src/solver/multiphysics_netlist.pas` | 550 | Parser netlist e estudos de circuito | main | circuit_netlist |
| `src/solver/multiphysics_nonlinear.pas` | 15 | Newton isolado para diodo e MOSFET | nenhum interno localizado | transient_nonlinear |
| `src/solver/multiphysics_ode.pas` | 193 | Integradores RK4 e Dormand-Prince | nenhum interno localizado | newton_ode |
| `src/solver/multiphysics_solver.pas` | 18 | Interface de solver alternativo | nenhum interno localizado | nenhum direto localizado |
| `src/testing/multiphysics_check.pas` | 64 | Asserções e encerramento dos testes | nenhum interno localizado | assembly_contact, avr, board, board_faults, board_ui, ccx, cfd, circuit_netlist, document_ui, document_workflow, fem_benchmarks, geometry_mesh, hydro, mcu_graph, project_analysis, samples, studies, system_models, wizard_ui |
| `src/ui/multiphysics_boardstation.pas` | 1054 | Interface de bancada de placa | main | board_ui |
| `src/ui/multiphysics_chart.pas` | 249 | Gráfico de séries temporais | main | nenhum direto localizado |
| `src/ui/multiphysics_view3d.pas` | 922 | Visualização de malha e resultados | main | nenhum direto localizado |
| `src/ui/multiphysics_wizard.pas` | 462 | Assistente Novo teste | main | wizard_ui |

## 3. Cálculos repetidos: comportamento atual e recomendação preliminar

| Caminho | Modelo | Critério legado |
| --- | --- | --- |
| runtime/multiphysics_stepper_physics.pas, ExecuteSteps | Passo discreto, capacidade constante | Capacidade RunningTorque; se <=0 usa HoldingTorque. Carga absoluta acima da capacidade perde todo o lote. |
| runtime/multiphysics_motion_models.pas, StepperPulse | Cinemática ideal de pulso, ângulo em radianos | Incremento direção × 2π/(passos por volta × max(1,micropassos)); MaxTorque e Inertia não entram na decisão. |
| runtime/multiphysics_machine_runtime.pas, AvailableTorque e StepAxis | Rampa temporal e curva linear | T = Tbase × max(0,1−abs(v)/v0), carga fixa. Ao estolar zera velocidade e acumulador, mas tenta de novo. |
| runtime/multiphysics_cnc_program.pas, MoveTo | Avaliação por segmento de G-code | Curva linear em mm/min; carga + torque de aceleração constantes, verificação com velocidade do trecho. Ponto final é nominal, mesmo quando perde passos. |

### Comparação executada — Linux, base Claude

Programa [compara_motor.lpr](tarefas/entregas/PF0/base_linux/compara_motor.lpr) e [saída integral](tarefas/entregas/PF0/base_linux/compara_motor.txt). Motor 1,2 N·m, 80 passos/mm, torque zero a 100 mm/s, velocidade alvo 75 mm/s, aceleração 1.000 mm/s², percurso 50 mm.

| Modelo | Carga 0,5 N·m | Carga 0,2 N·m |
| --- | --- | --- |
| ExecuteSteps(10) | 10 feitos, 0 perdidos | 10 feitos, 0 perdidos |
| StepperPulse x10 | 0,0785398 rad = 0,1250 mm | mesmo resultado |
| TMachineRuntime | posição 50,000 mm ao fim dos 5,000 s medidos, 140 perdidos, primeira perda 0,0590 s, sem motivo de desarme | posição 50,000 mm, 0 perdas |
| RunCNCProgram | alvo nominal 50,000 mm, 0,742 s, 1 erro de torque na linha 3 (0,30 disponível vs 0,50 requerido) | alvo nominal 50,000 mm, 0,742 s, nenhum erro de torque |

O tempo de 5,000 s do runtime é a janela de execução do teste (5.000 iterações de 0,001 s), não tempo até alcançar o alvo. O CNC indica aviso de spindle desligado em ambos os casos, separado do erro de torque. O runtime atual perde passos e ainda chega ao alvo porque realimenta sua posição real; o modelo ideal por pulso ignora torque, e o verificador de programa mantém trajetória nominal. A PF1 deve separar posição comandada e real, com estol persistente no novo modo. Preservar as saídas legadas. A comparação não é calibração física.

O perfil legado também aparece em axis_control.StepDemand (velocidade constante, arredonda e força pelo menos um passo), machine_runtime.StepAxis (rampa e resto fracionário) e cnc_program.MoveTo (tempo estimado por trecho, sem série real). Conservar a semântica através de adaptadores de compatibilidade e usar um núcleo genérico único para o tipo novo; não trocar silenciosamente o significado de RunningTorque=0 nem a política de estol. O modelo PF1 exige estol persistente até novo comando; oferecer tal semântica apenas ao modelo novo até que equivalência legada seja demonstrada.

Outras duplicações relevantes: history.TPhysicsHistory vs CHATGPT.TAIUndoHistory (fotos antes/depois e pilhas diferentes); MNA linear simplificada vs MNA global não linear; motor DC reduzido vs BLDC e dispositivos rotativos (não são modelos intercambiáveis). A comparação quantitativa de modelos de passo está acima; demais duplicações são candidatos de investigação, sem alegação de equivalência física. Não recomendar apagar solvers simplesmente por semelhança.

## 4. Biblioteca CHATGPT (cópia vendorizada, não alterada)

- `third_party/chatgpt/AIProjectCore/aiundohistory.pas`: snapshots, transações aninhadas, suspensão e redo. Reutilização futura exige adaptador e prova de Undo/Redo, estado modificado e restauração de JSON; risco de perder semântica de snapshots atuais.
- `AIProjectCore/aijsonutils.pas`: leitura tipada, preservação de campos desconhecidos e gravação atômica; candidato PF4 com testes de versão, erros e preservação de .mphys.
- `AIRobot/airobot_model.pas`: modelo serial, juntas revolutas/prismáticas, limites e cinemática direta, perfil JSON. Usa mm e graus, enquanto núcleo MultiPhysics usa SI; conversão explícita na fronteira.
- `AIRobot/airobot_kinematics.pas`: inversa LM com tolerâncias e limites; não substitui dinâmica, torque, singularidade e colisão.
- `AIRobot/airobot_safety.pas`: valida limites e velocidade de comando; não é simulador de colisão nem certificação de segurança. Não invocar driver físico.
- `AIUnified/aicapabilities.pas` e AIUnified: registro de capacidades e adaptadores de IA; PF6 depende de contrato de operações reais, não apenas chat.
- Nenhuma unidade Pascal com nome de motor de passo, movimento, trajetória, timeline ou chart foi localizada na árvore de `third_party` desta revisão. Isso não comprova que a biblioteca externa CHATGPT-robotica esteja sem a funcionalidade. Antes de PF1, verificar o ramo `feat/multiarm-robotica` da biblioteca original designada e criar lá o núcleo genérico e testes se realmente faltar; copiar versão idêntica. Não editar o CHATGPT principal.

## 5. Rastreabilidade da PF1

| Requisito | Estado estático | Evidência / lacuna |
| --- | --- | --- |
| Massa, inclinação, atrito, carga de corte | Falta | TAxisRuntime só recebe LoadTorque fixo; sem cálculo F=m·a+... |
| Fuso | Parcial | ScrewLinearPosition usa passo em mm; falta cálculo de torque e rendimento integrado ao eixo |
| Correia | Falta | Não identificada no runtime de eixo |
| Inércia motor/fuso | Parcial | Campo no TStepperModel não usado no pulso; falta torque inercial no eixo |
| Curva torque × velocidade | Parcial | AvailableTorque e MoveTo implementam reta, sem tabela medida, sem interpolação da falha |
| Micropasso | Parcial | StepperPulse usa resolução; TAxisRuntime recebe StepsPerMM pronto |
| Perfil triangular/trapezoidal | Parcial | StepAxis e MoveTo; não há modelo genérico comum |
| Limites | Existe no legado | UpdateLimits limita posição e indica extremos; prova de contagem e choque pendente |
| Homing | Existe no legado | HomeAxis busca AtMin com limite de tempo; sensor preso pode zerar incorretamente, comportamento explícito |
| Perda de passos / estol | Parcial | ExecuteSteps lote inteiro; StepAxis tenta retomar; PF1 exige latch até novo comando |
| Eixo vertical parado | Falta | StepAxis verifica torque apenas se Demand <> 0 |
| Registro temporal | Parcial | relógio TMachineRuntime e gráficos do módulo; sem evento de falha interpolado e sem séries completas de eixo ideal × real |
| Estimativa / engenharia / validado | Parcial | TFidelityLevel e classificação já existem; garantir propagação no novo modelo |
| Tela de tipo Eixo virtual e ajuda | Falta | TTestKind tem 13 tipos, não inclui Eixo virtual |
| Exemplo numérico de PF1 | Falta execução | A ficha contém resultado analítico; precisa de teste próprio em Pascal |

Testes legados relevantes (o que conferem no fonte):
- test_cnc_cycle: X=100 mm ±0,02; sem perdas no movimento normal; carga 2 >1,2 rejeita lote; limite e sobrecorrente/sobretemperatura.
- test_machine_xyz: posição final XYZ ±0,05 mm e spindle >11000 rpm; não verifica sincronismo de trajetória nem estol persistente.
- test_machine_faults: eixo travado causa alguma perda, circuito aberto desabilita comando, fim de curso preso sinaliza mínimo.
- test_extended_models: pulso aumenta ângulo, fuso de 5 mm gera 5 mm por volta; não verifica torque de passo.
- test_actuator_scheduler: posição positiva e 100 passos do relógio; não verifica resposta física nem unidade da série.
- test_studies: G-code, limites, arcos, conversão polegadas, comando não suportado, falha por eixo travado e torque insuficiente; não prova parada do eixo após o ponto de falha.
Não foi localizado teste direto nesses casos para estol persistente até novo comando; preservar a política legada independentemente de o teste só verificar resultado final.

## 6. Telas — Linux, base Claude

Capturas dos 13 tipos em GTK2, 1360 × 880; [evidências](tarefas/entregas/PF0/base_linux/telas/). Inspeção visual realizada pelo Claude, transcrita do [relatório de base](tarefas/entregas/PF0/base_linux/README.md). Não foram inspecionadas novamente por ChatGPT. Windows, 1024 × 768 e escala 150% não testados.

| Tipo | Captura |
| --- | --- |
| Resistência de peça | [static.png](tarefas/entregas/PF0/base_linux/telas/static.png) |
| Montagem com contatos | [contact.png](tarefas/entregas/PF0/base_linux/telas/contact.png) |
| Térmica | [thermal.png](tarefas/entregas/PF0/base_linux/telas/thermal.png) |
| Termomecânica | [thermomech.png](tarefas/entregas/PF0/base_linux/telas/thermomech.png) |
| Vibração modal | [modal.png](tarefas/entregas/PF0/base_linux/telas/modal.png) |
| Fadiga e corrosão | [life.png](tarefas/entregas/PF0/base_linux/telas/life.png) |
| Escoamento 3D | [cfd.png](tarefas/entregas/PF0/base_linux/telas/cfd.png) |
| Arrasto e empuxo | [drag.png](tarefas/entregas/PF0/base_linux/telas/drag.png) |
| Flutuação | [float.png](tarefas/entregas/PF0/base_linux/telas/float.png) |
| Motor e controle | [motor.png](tarefas/entregas/PF0/base_linux/telas/motor.png) |
| Máquina CNC | [cnc.png](tarefas/entregas/PF0/base_linux/telas/cnc.png) |
| Placa eletrônica | [board.png](tarefas/entregas/PF0/base_linux/telas/board.png) |
| Circuito (netlist) | [netlist.png](tarefas/entregas/PF0/base_linux/telas/netlist.png) |

| Área | Defeito observado pelo Claude |
| --- | --- |
| Todas | Textos sem acento (Relatorio, Resistencia de peca, Termica, Maquina CNC); botão Desfa... e nomes da árvore cortados |
| Peças e escoamento | Escala (0 = e VTK (ParaVi... cortados |
| Termomecânica | etapa 4 cortada; fator de segurança 0,70 sem conclusão de que não atende |
| Motor | Perdas -> ter... cortado; selo Sem resultado apesar de ensaio pronto |
| Placa | Reinic... cortado; resultados sem conclusão |
| Motor, vida útil, flutuação, arrasto | gráficos misturam unidades sem escala no eixo |
| Peças | reação numérica -2.73E-09 deveria aparecer como aproximadamente zero |
| CNC | escala contínua 0–2 para categorias corte, rápido e erro |
| Resultados | conclusão não aparece primeiro |

## 7. Esperas e riscos a reproduzir

Pontos crHourGlass no `src/app/multiphysics_main.pas` na base: 2282 importação de montagem; 3205 MeshOnly; 3346 SolveSync (caminho de captura síncrona, não necessariamente ação interativa); 3803 MeshOnly na preparação CFD; 3854 CFD.Run quando Sync=True. Solver FEM e execução CFD possuem TSolveThread (3303 e 3866), mas a malha preparatória CFD ainda é síncrona. Tempos medidos/exibidos pelo programa na base Linux do Claude: estática 0,6 s; montagem 2,6 s; térmica 0,1 s; termomecânica 0,7 s; vibração 1,8 s; escoamento 33 s. São durações de cálculo, não medidas de congelamento da interface. Medir latência de UI separadamente nas próximas fichas; não declarar cinco bloqueios interativos sem reproduzir.

| Gravidade preliminar | Risco observado por leitura (não reproduzido) | Recomendação |
| --- | --- | --- |
| Alta | machine_runtime.StepAxis divide por StepsPerMM mesmo quando não >0; parâmetro inválido deve ser recusado | testar resolução nula e negativa |
| Alta | machine_runtime.StepAxis reinicia após estol; PF1 precisa de política distinta | preservar comportamento legado, teste de estol latched |
| Alta | machine_runtime.StepAxis conta passos antes de UpdateLimits limitar posição | testar consistência posição real/pulsos junto do fim de curso |
| Alta | cnc_program.MoveTo continua gravando posição nominal após ciLostSteps | PF2 separar comandado e real |
| Alta | scheduler.ActuatorPhase calcula velocidade com 2π/StepsPerRev, ignorando micropasso, e MechanicalPhase pode misturar rad/s com posição em mm após fuso | reproduzir com parâmetros conhecidos; não corrigir na PF0 |
| Média | scheduler.Reset não reinicializa explicitamente todos os campos internos do relógio/atuadores | reproduzir repetibilidade após Reset |
| Média | StepDemand força um passo em cada iteração sem fração acumulada | testar velocidades menores que um passo por dt |
| Média | curva linear de torque sem proveniência e parâmetros com defaults | manter ESTIMATIVA e entrada explícita no tipo novo |
| Média | Histórico duplicado com semânticas diferentes | teste de equivalência antes de migração |

## 8. Estado da entrega e pendências

D1 respondida pelo Claude: permite entregar com evidência Linux; Windows, 1024 × 768 e 150% ficam como não testados. Foram incorporados resultados reais dos 42 testes console, 3 testes GUI, 13 capturas, comparação de motores e tempos reportados. O teste board_faults passa da raiz, mas falha no runner; wizard_ui exige correção de cthreads ainda não testada. D2 fica registrada para definir a correção em tarefa de código. Nenhuma alteração em arquivos Pascal na PF0. Aguardando revisão **Aceita** do Claude antes de iniciar PF1. Nenhum firmware, máquina, laser ou porta serial acionado.

## 9. Atualização — resultado real da CI (27/12/2026)

A seção 1 descreve a ausência de compilador **neste ambiente** e o estado anterior à recuperação dos logs. Foi possível consultar os logs reais da execução GitHub Actions [Suite CI nº 52052292034](https://github.com/marcelomaurin/multicnc/actions/runs/52052292034), job `console-tests` 160945950005, exatamente na base `edb8784b6837794ec46194a8bdbf598191fadc3f`. Ambiente Ubuntu 26.04 (runner image ubuntu26/20261214.36), pacote FPC `3.2.2+dfsg-49`; comando `bash tests/run_all.sh` (todos os módulos). Exit 1 global. MultiPhysics: **41 PASS, 1 FAIL**, três testes de interface não pertencem a este job. Transcrição das linhas relevantes, sem interpretação como validação independente de modelo físico:

```text
2026-12-27T03:54:29.5741243Z PASS multiphysics/test_actuator_scheduler PASS actuator scheduler pos=0.031416
2026-12-27T03:54:29.5741981Z PASS multiphysics/test_assembly_contact PASS contato colado e importacao da montagem (21 verificacoes)
2026-12-27T03:54:29.5742760Z PASS multiphysics/test_avr PASS ATmega328P com programa real do Arduino (22 verificacoes)
2026-12-27T03:54:29.5743505Z PASS multiphysics/test_board PASS placa com ATmega328P: analise e programa rodando (47 verificacoes)
2026-12-27T03:54:29.5744090Z FAIL multiphysics/test_board_faults   $0000000000401EC8
2026-12-27T03:54:29.5745108Z EFOpenError: Unable to open file "projects/samples/arduino/01_semaforo/semaforo.mpcb": No such file or directory
2026-12-27T03:54:29.5746802Z PASS multiphysics/test_buoyancy PASS buoyancy
2026-12-27T03:54:29.5747185Z PASS multiphysics/test_ccx PASS integracao CalculiX (35 verificacoes)
2026-12-27T03:54:29.5747769Z PASS multiphysics/test_cfd PASS escoamento externo (Lattice Boltzmann) (38 verificacoes)
2026-12-27T03:54:29.5748487Z PASS multiphysics/test_circuit_netlist PASS netlist e circuitos (36 verificacoes)
2026-12-27T03:54:29.5749127Z PASS multiphysics/test_cnc_cycle PASS CNC X=100mm, lost-step, limit and protection
2026-12-27T03:54:29.5749683Z PASS multiphysics/test_common_electronics PASS common electronics
2026-12-27T03:54:29.5750415Z PASS multiphysics/test_degradation_faults PASS degradation corrosion oxidation short circuit
2026-12-27T03:54:29.5751521Z PASS multiphysics/test_digital_power PASS digital and power electronics
2026-12-27T03:54:29.5752607Z PASS multiphysics/test_document_workflow PASS documento, historico, STL e descoberta CalculiX (17 verificacoes)
2026-12-27T03:54:29.5753378Z PASS multiphysics/test_electromagnetics PASS electromagnetics
2026-12-27T03:54:29.5753997Z PASS multiphysics/test_energy_chemistry PASS energy and chemistry
2026-12-27T03:54:29.5754447Z PASS multiphysics/test_environment PASS environment
2026-12-27T03:54:29.5754911Z PASS multiphysics/test_extended_models PASS extended component models
2026-12-27T03:54:29.5755490Z PASS multiphysics/test_fem_benchmarks PASS benchmarks FEM B1-B8 (32 verificacoes)
2026-12-27T03:54:29.5756119Z PASS multiphysics/test_geometry_mesh PASS geometria e malha (58 verificacoes)
2026-12-27T03:54:29.5756810Z PASS multiphysics/test_graph_runtime PASS graph runtime components=6 links=6
2026-12-27T03:54:29.5757468Z PASS multiphysics/test_hydro PASS atmosfera e flutuacao (23 verificacoes)
2026-12-27T03:54:29.5758089Z PASS multiphysics/test_integration_suite PASS integrated CNC machine components=7 telemetry=101
2026-12-27T03:54:29.5758831Z PASS multiphysics/test_machine_faults PASS machine faults
2026-12-27T03:54:29.5759272Z PASS multiphysics/test_machine_xyz PASS CNC XYZ + spindle
2026-12-27T03:54:29.5759731Z PASS multiphysics/test_materials PASS expanded materials library
2026-12-27T03:54:29.5760199Z PASS multiphysics/test_mcu PASS MCU peripherals and program
2026-12-27T03:54:29.5760932Z PASS multiphysics/test_mcu_graph PASS MCU por eventos e grafo (10 verificacoes)
2026-12-27T03:54:29.5761472Z PASS multiphysics/test_mcu_stepper PASS ESP32 -> STEP/DIR = 200
2026-12-27T03:54:29.5761987Z PASS multiphysics/test_mechanics PASS gravity traction friction motion
2026-12-27T03:54:29.5762468Z PASS multiphysics/test_mna PASS MNA divider Vmid=5.000
2026-12-27T03:54:29.5763136Z PASS multiphysics/test_newton_ode MultiPhysics Newton/ODE: OK (Vd=0.6505 V, ripple=1.51 V, DP45 630 passos, Van der Pol T=6.6600)
2026-12-27T03:54:29.5763826Z PASS multiphysics/test_physical_devices PASS physical devices
2026-12-27T03:54:29.5764380Z PASS multiphysics/test_project_analysis PASS projeto e analise (30 verificacoes)
2026-12-27T03:54:29.5764887Z PASS multiphysics/test_rigidbody PASS rigidbody 6DOF
2026-12-27T03:54:29.5765435Z PASS multiphysics/test_runtime PASS coupled runtime t=10.00 V=23.81 I=3.74 speed=100.37 temp=25.85
2026-12-27T03:54:29.5766096Z PASS multiphysics/test_samples PASS exemplos de projects/samples (131 verificacoes)
2026-12-27T03:54:29.5766663Z PASS multiphysics/test_scheduler PASS scheduler V=12.00 I=0.100
2026-12-27T03:54:29.5767197Z PASS multiphysics/test_studies PASS estudos e tipos de teste (66 verificacoes)
2026-12-27T03:54:29.5767799Z PASS multiphysics/test_system_models PASS modelos de sistema (30 verificacoes)
2026-12-27T03:54:29.5768534Z PASS multiphysics/test_transient_nonlinear PASS transient and nonlinear models
2026-12-27T03:54:29.5769205Z PASS multiphysics/test_unified_merge PASS Assembly + electrical unified contract
2026-12-27T03:54:29.5820276Z aprovados=145 falhas=8 compilados=154
2026-12-27T03:54:29.5828920Z ##[error]Process completed with exit code 1.
```

### D2 — falha de diretório de trabalho

`test_board_faults.lpr:3,6,11,35,43`: o teste exige rodar na raiz e usa constante relativa `projects/samples/` para placa e firmware. `tools/verify_suite.py:117` executa os binários com `cwd=source.parent` (a pasta de testes). A mesma fixture `projects/samples/arduino/01_semaforo/semaforo.mpcb` existe na base (blob `bc505338fb4916775a5129756169465f68aa759d`); `test_samples` PASS 131 verificações e resolve a raiz de outra forma. Portanto a falha real é compatível com incompatibilidade de diretório de trabalho, não evidência de falha física dos 21 defeitos do teste. Recomendação: resolver ancestral da raiz a partir do diretório de execução e/ou binário, mantendo a falha explícita se a fixture faltar, e preservando todos os checks; validar da raiz e da pasta de teste. Alternativa: Claude executar binário na raiz como diagnóstico. Como PF0 §9 proíbe alteração de código e §13 manda parar se teste falhar, nenhuma correção foi aplicada sem revisão. D2 registrada em `AGENTS.md`.

A CI dos outros módulos tem falhas fora da nossa área, não alteradas. Evidências GUI posteriores da CI e do Claude estão registradas nas seções 1 e 6.

### Compilação gráfica — CI concluída

Mesmo run e commit, job `lazarus-build` 160945950446, Lazarus 4.4 (`4.4+dfsg-4`), comando `python3 tools/verify_suite.py gui --run`. O log comprova compilação dos quatro projetos MultiPhysics:

```text
2026-12-27T03:55:13.8687184Z OK multiphysics/src/app/multiphysics.lpi
2026-12-27T03:55:13.8687417Z OK multiphysics/tests/test_board_ui.lpi
2026-12-27T03:55:13.8687673Z OK multiphysics/tests/test_document_ui.lpi
2026-12-27T03:55:13.8687852Z OK multiphysics/tests/test_wizard_ui.lpi
2026-12-27T03:55:13.8705778Z ##[error]Process completed with exit code 1.
```

O exit 1 é do comando global (há falhas de compilação em outros módulos). Nenhum PASS de execução dos três testes GUI MultiPhysics foi localizado neste job; logo a compilação do app e dos testes é comprovada, não a execução visual nem o build Windows. As capturas dos 13 tipos foram realizadas separadamente pelo Claude (seção 6).
