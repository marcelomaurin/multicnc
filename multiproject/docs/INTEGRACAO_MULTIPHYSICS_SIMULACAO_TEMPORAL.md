# MultiProject ↔ MultiPhysics — contrato de simulação temporal multifísica

**Status:** especificação proposta; não implementada. **Escopo:** integração entre o projeto MultiSuite e o motor de simulação. **Regra:** nenhuma tarefa de projeto equivale a tempo físico de simulação.

## 1. Objetivo e experiência

O usuário cria um projeto no MultiProject, modela peças no MultiCAD, monta no MultiAssembly e define a operação pretendida. Na tarefa **Validação — Simulação completa**, aciona **Simular operação**. O MultiProject coleta os artefatos vinculados, prepara um cenário versionado e solicita ao MultiPhysics a análise temporal das físicas aplicáveis. O usuário pode inspecionar e aprovar hipóteses e parâmetros ausentes. O MultiPhysics calcula, registra eventos e retorna um diagnóstico estruturado. O MultiProject mostra os problemas relevantes e, no modo assistido, condiciona a liberação às evidências.

O comportamento esperado é semelhante a um diagnóstico de computador de bordo: resultados normais permanecem disponíveis, mas não dominam o resumo; anomalias são destacadas com **instante, componente, grandeza, limite, causa provável, evidências e consequências**. Não afirmar causalidade sem evidência.

## 2. Estado atual confirmado na leitura de fonte

- `multiproject/src/integration/multiproject_kinds.pas`: `tkValidation` abre `stiMultiPhysics`, com artefato `.mphys`.
- `multiproject/src/integration/multiproject_taskctx.pas`: gera `<artefato>.task.json` com especificação técnica, critérios, referências, entradas, saídas e hashes.
- `multiproject/src/integration/multiproject_artifacts.pas`: verifica artefatos, detecta mudanças e invalida dependências consumidoras.
- `multiphysics/src/core/multiphysics_project.pas`: projeto `.mphys` contém peças, materiais, geometria, condições de contorno, contatos, ambiente e parâmetros de análise; existe `TimeStep`.
- A existência desses campos **não prova** integração automática, solver temporal acoplado, execução ponta a ponta nem relatório causal. Isso exige implementação e testes.

## 3. Separação de responsabilidades

**MultiProject:** fonte do objetivo, requisitos, tarefas, revisões, proveniência, cenários e critérios de aceite; prepara a solicitação e acompanha seu estado; aplica o bloqueio de liberação no modo assistido.

**MultiCAD / MakePCB / MultiAssembly:** fontes dos modelos geométricos, eletrônicos e da montagem, inclusive identificação persistente de componentes, materiais, conexões e transformações.

**MultiPhysics:** valida parâmetros físicos, identifica módulos aplicáveis, resolve as físicas suportadas, sincroniza as trocas no tempo, detecta eventos, classifica fidelidade e emite resultados rastreáveis.

**IA opcional:** sugere mapeamentos, parâmetros e hipóteses, ajuda a interpretar diagnósticos; nunca inventa dados, substitui o solver ou libera fabricação sozinha.

## 4. Contrato de entrada proposto

Novo arquivo versionado `<tarefa>.simulation-request.json` (sem substituir `.mproj`, `.task.json` ou `.mphys`):

- `schema_version`, `request_id`, `project_id`, `task_id`, `scenario_id`, `created_at`;
- `model`: referências relativas a `.massembly`, `.mcad`, `.mpcb`, `.mphys`, SHA-256 de cada fonte, revisão e identificadores estáveis das peças;
- `components`: tipo, material, massa/inércia, geometria, juntas, vínculos, motores, drivers, sensores, controladores, fontes e conexões; campos opcionais explicitamente ausentes;
- `operation`: duração física em segundos, estados e comandos ao longo do tempo (partida, aceleração, regime, carga máxima, frenagem e parada), cargas variáveis, perfis de comando, condições iniciais;
- `environment`: gravidade, temperatura, fluido e demais condições pertinentes;
- `physics`: `auto_detect`, módulos obrigatórios/opcionais, acoplamentos e simplificações permitidas;
- `numerics`: passo de tempo máximo, tolerâncias, limites de iteração, estratégias de sincronização, precisão desejada e limites de recursos;
- `acceptance`: limites por grandeza com unidade SI, componente, janela temporal e severidade;
- `provenance`: origem de cada parâmetro (medido, catálogo, usuário, estimado, IA), data e confiança quando aplicável.

Exemplo ilustrativo, **não aceito pelo código atual**:

```json
{
  "schema_version": 1,
  "request_id": "SIM-0001",
  "project_id": "PROJ-001",
  "task_id": "T-0011",
  "scenario_id": "carga-maxima",
  "model": {"assembly": "montagens/motor.massembly", "sources": []},
  "operation": {
    "duration_s": 60,
    "events": [
      {"time_s": 0, "action": "start"},
      {"time_s": 20, "action": "apply_load", "value": 1.0, "unit": "N.m"},
      {"time_s": 60, "action": "stop"}
    ]
  },
  "physics": {"auto_detect": true, "required": ["mechanical", "thermal"]},
  "numerics": {"max_step_s": 0.01},
  "acceptance": [{"component_id": "MOTOR-1", "quantity": "temperature", "max": 90, "unit": "degC"}]
}
```

O exemplo só define a intenção; exige resolução de geometria, materiais, propriedades elétricas e mecânicas antes de simular.

## 5. Descoberta automática e pré-voo

1. Resolver o grafo de dependências e carregar os arquivos com hash compatível.
2. Construir o grafo físico: corpos, juntas, atuadores, sensores, contatos, alimentação, controle e ambiente.
3. Validar unidades, referenciais, graus de liberdade, condições iniciais, parâmetros de materiais, cargas e intervalos temporais.
4. Selecionar módulos por regras determinísticas e registrar **por que** cada física entrou ou ficou fora; IA pode sugerir, mas não decidir silenciosamente.
5. Classificar capacidades como `supported`, `approximate`, `external_solver` ou `unsupported`. Nunca declarar análise executada quando for apenas estimativa.
6. Exibir pendências bloqueantes e hipóteses editáveis. Não preencher valores críticos sem confirmação.
7. Gerar `.mphys` derivado ou cenário referenciado, preservando os originais e a rastreabilidade.

## 6. Motor temporal e acoplamentos

Definir um **relógio de operação física** separado do cronograma de tarefas. Cada solver publica entradas/saídas com unidade, referencial, tempo e qualidade numérica. O orquestrador calcula passos compatíveis, interpola grandezas apenas quando fisicamente justificável e registra convergência, erro de conservação e defasagem. Permitir acoplamento unidirecional ou iterativo bidirecional conforme os modelos; interromper com `inconclusive` se a convergência falhar.

Exemplos de trocas: corrente → torque e calor; torque → velocidade e carga estrutural; deformação → desalinhamento; temperatura → propriedades e dilatação; controlador → comando; sensor → realimentação; empuxo → movimento e estabilidade. Não supor que todos esses solvers já existem.

Executar em etapas: casos analíticos simples; motor/carga/controle; mecânica/térmica; vibração; circuitos; fluidos/flutuabilidade; contato e outros domínios quando validados.

## 7. Contrato de saída e diagnóstico

Gravar `<tarefa>.simulation-result.json` e séries temporais em arquivos separados, com esquema versionado:

- `request_id`, hashes de entrada, versão dos solvers, ambiente de execução, início/fim, unidades e parâmetros;
- `status`: `passed`, `failed`, `inconclusive`, `unsupported`, `cancelled`;
- `coverage`: módulos realmente executados, simplificações, limites de validade e fidelidade;
- `events[]`: `time_s`, `component_id`, `quantity`, `observed`, `limit`, `unit`, `severity`, `evidence`, `probable_causes`, `downstream_effects`, `confidence`;
- `timeseries[]`: referência ao arquivo de dados, nomes das variáveis, unidades e amostragem;
- `summary`: violações, margens, avisos e critérios não avaliados;
- `diagnostics`: convergência, passos rejeitados, falhas numéricas e lacunas de entrada.

Exemplo de evento: aos 8,2 s o torque requerido supera o disponível; indicar o cálculo que sustenta o diagnóstico, e **não** afirmar perda de passos se ela não foi modelada ou medida.

## 8. Interface

Na tarefa de validação do MultiProject: botão **Simular operação**, editor do cenário, pré-voo de dados e hipóteses, estado da execução e acesso ao relatório. No MultiPhysics: animação 3D com tempo, seleção de peça e sobreposições de tensão, deslocamento, temperatura, força e outras grandezas efetivamente calculadas. Mostrar linha do tempo com eventos filtráveis, gráficos por variável, comparação com limites e vínculo entre evento e evidência. Resumo curto com anomalias; detalhes técnicos sob demanda. Um resultado `inconclusive` jamais aparece como aprovação.

## 9. Liberação e revisão

**Regra do modo assistido.** No modo manual, o usuário pode prosseguir com resultado ausente, `failed`, `inconclusive` ou `unsupported`: o aviso e o estado real ficam registrados e nunca viram `passed`. Ver `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.

No modo assistido, a tarefa `tkValidation` só pode ser concluída com resultado associado ao **mesmo hash/revisão** das entradas e cenário, status `passed`, cobertura de todos os critérios obrigatórios e aprovação humana quando exigida. `failed`, `inconclusive` e `unsupported` bloqueiam a liberação automática. Mudanças em peças, montagem, parâmetros ou critérios invalidam o resultado e as tarefas consumidoras. Registrar exceções como dispensa explícita, com justificativa e responsável, sem falsificar aprovação técnica.

## 10. Etapas de implementação

1. **Auditoria:** mapear schemas reais de `.mproj`, `.task.json`, `.massembly`, `.mphys`, APIs CLI e verificadores; documentar lacunas e compatibilidade.
2. **Contrato:** schemas versionados de solicitação, eventos e resultados; validação, unidades, hashes, erros e migração.
3. **Preparação:** exportar cenário da tarefa de validação, resolver fontes e executar pré-voo com pendências explícitas.
4. **Execução mínima:** chamada do MultiPhysics para um caso temporal conhecido, estados de execução, cancelamento, logs e retorno estruturado.
5. **Orquestração:** descoberta de físicas e acoplamentos progressivos com controle de convergência e qualidade.
6. **Diagnóstico:** regras de limites, detecção temporal, encadeamento de evidências e explicações com causalidade qualificada.
7. **Interface:** timeline, visualização 3D, alertas e relatórios navegáveis.
8. **Gate e integração:** validação de hashes, cobertura, aprovação e invalidação de sucessoras.
9. **Validação e entrega:** testes de unidade, integração, regressão, Windows/Linux, casos de referência e documentação de limitações.

## 11. Critérios de aceite

- Um projeto com montagem e cenário completos inicia a simulação sem recadastrar manualmente as peças.
- Uma entrada obrigatória ausente bloqueia o pré-voo com mensagem específica.
- Os resultados identificam instante físico em segundos, componente, unidade, limite e evidência.
- Um caso conhecido reproduz resultados dentro de tolerâncias previamente estabelecidas; conservação e convergência são registradas.
- Uma falha física comprovada bloqueia a liberação no modo assistido e gera aviso no manual; simulação não suportada ou inconclusiva não é tratada como sucesso.
- Alterar artefato de origem invalida a simulação e a liberação dependente.
- Um cenário idêntico com a mesma versão de solver e configuração produz resultado reprodutível dentro da tolerância.
- Nenhum resultado estimado é rotulado como engenharia validada sem teste de referência.
- Testes automatizados cobrem parsing, integridade, acoplamentos, eventos, gate e regressões.

## 12. Riscos e decisões pendentes

**Riscos:** parâmetros incompletos, compatibilidade de unidades, malhas não adequadas, rigidez numérica, custo computacional, acoplamento instável, diagnósticos causais indevidos e confiança excessiva em estimativas.

**Decisões a validar antes da implementação:** formato final do contrato; extensão do `.mphys` ou cenário separado; primeiro equipamento de referência (motor DC, eixo CNC ou braço robótico); política de dispensas; solvers temporais inicialmente suportados; execução local/externa e formato de séries temporais.

**Não inclui nesta entrega:** alterações de código, novos solvers, alteração de arquivos de projeto ou validação executada. Documento de planejamento para desenvolvimento futuro.
