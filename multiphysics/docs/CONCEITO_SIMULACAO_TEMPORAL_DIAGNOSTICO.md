# MultiPhysics — Conceito de simulação temporal multifísica e diagnóstico explicativo
Data: 26/12/2026
Status: PROPOSTA CONCEITUAL — não implementada
Escopo: discussão de produto e arquitetura; não altera motores de cálculo existentes.

## 1. Visão
Inspirado na interação com o computador da Enterprise em Star Trek: A Nova Geração, o usuário descreve um equipamento ou operação, o sistema constrói ou carrega um modelo, simula sua operação do início ao fim e relata prioritariamente desvios, falhas e riscos. Resultados normais ficam disponíveis para inspeção, sem sobrecarregar a apresentação.

A simulação não é apenas uma coleção de testes independentes. Ela acompanha a evolução temporal do sistema completo e relaciona causas e consequências entre domínios físicos.

## 2. Experiência pretendida
1. Usuário escolhe um projeto ou solicita em linguagem natural: “Simule este motor desde a partida até a carga máxima”.
2. O MultiPhysics identifica geometria, materiais, massas, motores, alimentação, sensores, ambiente, condições de contorno e sequência operacional.
3. Regras determinísticas propõem os módulos físicos e acoplamentos aplicáveis; IA opcional auxilia a interpretação e aponta informações faltantes, mas não inventa parâmetros.
4. O programa mostra o modelo, as hipóteses e dados ausentes, permitindo confirmação e edição antes da execução.
5. O orquestrador executa os modelos durante toda a operação, com passos de tempo e ritmos apropriados a cada domínio.
6. A interface reproduz a operação em 3D e numa linha do tempo; destaca eventos anormais, instante, componente, variável, limite e efeitos correlatos.
7. O relatório explica causas prováveis com rastreabilidade para dados calculados, sem apresentar inferências como certezas.

## 3. Modelo temporal
- Definir tempo inicial, tempo final, condições iniciais e perfil de operação: partida, aceleração, regime, carga variável/máxima, desaceleração e parada.
- Cada domínio pode exigir escala de tempo diferente: controle e eletrônica rápidos; mecânica intermediária; térmica mais lenta.
- O orquestrador troca estados e forças nos pontos de sincronização, executa iterações de acoplamento quando necessárias e registra erros de convergência.
- Eventos discretos (fim de curso, saturação, falha de alimentação, colisão, mudança de carga) podem modificar a evolução do modelo.
- “Fatiar no tempo” é uma metáfora útil, mas a integração numérica deve usar métodos adequados, passos adaptativos quando necessários e controle de erro.
- Guardar estados, amostras, máximos/mínimos, instantes críticos, eventos e versões dos modelos para repetibilidade.

## 4. Camadas e acoplamentos
- Mecânica e dinâmica: posições, velocidades, acelerações, forças, torques, inércias, atrito.
- Estrutural e vibrações: deformações, tensões, modos e resposta dinâmica.
- Elétrica e controle: tensão, corrente, torque eletromagnético, drivers, PID, sensores e falhas.
- Térmica: perdas, aquecimento, refrigeração e dilatação.
- Fluidos e flutuabilidade: empuxo, arrasto, escoamento e interação com a estrutura quando suportados.
- Ambiente: gravidade, temperatura externa, cargas e perturbações.
- Os módulos só são habilitados se houver modelo e dados suficientes. Não afirmar que todo acoplamento já existe.

## 5. Diagnóstico orientado a anomalias
- Definir limites de projeto, margens, condições de segurança, tolerâncias e qualidade de resultados.
- Detectar ultrapassagens, tendências, picos, instabilidades, eventos e falhas de convergência.
- Correlacionar sequência temporal e dependências físicas para sugerir causa provável, efeitos subsequentes e ações de investigação.
- Distinguir: evento observado no cálculo, hipótese causal, estimativa, resultado validado e dado insuficiente.
- Apresentar explicitamente “inconclusivo” quando faltarem dados ou validação; ausência de alerta não é garantia de segurança.
- A IA pode narrar os eventos e sugerir testes, mas toda afirmação quantitativa deve apontar para saídas verificáveis do solver.

## 6. Interface de resultados
- Vista principal: modelo 3D animado + linha do tempo da operação + painel de eventos.
- Resumo conciso: simulação concluída, falhou ou inconclusiva; quantidade e gravidade de alertas; cobertura dos domínios avaliados.
- Durante a reprodução, selecionar um evento leva ao instante e componente envolvidos; mostrar cores para temperatura, tensão, deformação, vibração e erro de posição, conforme dados existentes.
- Painel expandido por física: gráficos com unidades, parâmetros, limites, convergência, fidelidade, hipóteses e dependências.
- Relatório narrativo e técnico, exportável e reproduzível.

Exemplo **inteiramente ilustrativo**, não calculado:
“Aos 18,4 s, o torque requerido excedeu o torque disponível; aos 18,7 s, o modelo prevê perda de sincronismo. Causa provável: carga excessiva durante a aceleração.”
O relatório real precisaria apresentar a curva de torque, os parâmetros do motor, os critérios de detecção e o nível de confiança.

## 7. Arquitetura conceitual
Modelo de sistema → descoberta de domínios e validação de entradas → grafo de dependências → agendador temporal e acoplamento → solvers existentes ou futuros → coletor de séries e eventos → regras de diagnóstico → explicação opcional por IA → visualização e relatório.

Interfaces propostas, a detalhar após auditoria:
- Descritor de domínio: variáveis de entrada/saída, unidades, validade, condições iniciais, passos de tempo e capacidade de rollback.
- Contrato de acoplamento: mapeamento de variáveis, conservação física, tolerâncias e política de sincronização.
- Evento de diagnóstico: timestamp, origem, severidade, evidência numérica, limiar, hipótese causal, consequências e limitações.
- Registro de execução: versões, parâmetros, malhas, tolerâncias, sementes, falhas e desempenho.

## 8. Casos de referência
1. Motor elétrico: partida → aceleração → carga máxima → aquecimento → parada; avaliar torque, corrente, temperatura e falhas.
2. CNC: G-code ao longo do tempo, carga de corte, vibração, aquecimento, dilatação e erro de posição.
3. Braço robótico: trajetória, torque de juntas, singularidades, colisões, temperatura e consumo.
4. Sistema flutuante: carga variável, deslocamento de fluido, empuxo, calado e estabilidade; ondas e dinâmica acoplada apenas se modelos validados estiverem disponíveis.

## 9. Critérios de aceitação futuros
- Executar caso simples com solução analítica conhecida e reproduzir séries temporais dentro de tolerâncias definidas.
- Executar dois modelos acoplados com transferência de energia/força consistente e teste de convergência.
- Identificar evento injetado com instante, variável, limiar e evidência; não inventar causa quando ambígua.
- Exibir estados normal, alerta, falha e inconclusivo; permitir auditoria dos dados e hipóteses.
- Não emitir comandos diretamente a hardware real; separar claramente simulação de operação física.
- Manter compatibilidade com testes individuais e formatos de projeto existentes.

## 10. Relação com o roadmap geral
Este documento complementa ROADMAP_ROBOTICA_CNC_2026.md. O orquestrador temporal e o diagnóstico explicativo devem orientar a arquitetura antes da expansão de módulos específicos. A ordem detalhada de implementação depende da auditoria do código e de uma decisão posterior do usuário.

## 11. Referências conceituais
COMSOL Multiphysics, ANSYS Workbench/Twin Builder, MATLAB Simulink/Simscape, Siemens Simcenter Amesim e Modelica/OpenModelica demonstram aspectos de acoplamento físico e simulação temporal. Não se afirma equivalência funcional nem que reproduzam integralmente a experiência proposta.

**Nenhum código foi implementado por este documento.**
