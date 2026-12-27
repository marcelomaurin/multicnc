# MultiProject — arquitetura de agentes especializados e analista de projeto

**Estado:** proposta conceitual para implementação futura. **Origem:** discussão de concepção sobre experiência conversacional de engenharia, inspirada na interação entre Geordi La Forge e o computador da Enterprise, sem pressupor capacidades fictícias. **Integração:** MultiSuite, MultiProject, MultiCAD, MultiPhysics, MultiCNC e demais aplicações.

## 1. Visão

**Regra principal (usuário, 27/12/2026):** o analista não chama nenhum agente enquanto o projeto não estiver totalmente definido e aprovado. Tudo o que este documento descreve sobre agentes vale só depois disso, na produção. Ver `multiproject/docs/CONVERSA_COMO_CENTRO.md`.

O demandante conversa prioritariamente com o **Analista de Projeto**, agente coordenador residente no MultiProject. O analista interpreta a necessidade, esclarece requisitos, cria e acompanha o plano, distribui trabalho para agentes especialistas residentes em cada aplicação e apresenta uma resposta consolidada ao demandante.

Cada aplicação é dona das competências e ferramentas do seu domínio. A arquitetura é **agêntica e distribuída por especialidade**, mas com **mediação central de comunicação e decisões** pelo Analista de Projeto. Os especialistas não devem impor decisões a outros domínios nem exigir que o demandante acompanhe conversas técnicas fragmentadas.

Exemplo: “Quero desenvolver um motor de combustão interna de quatro cilindros.” O Analista de Projeto conduz a definição de potência, combustível, uso, limites e critérios; cria propostas de tarefas; solicita modelagem ao agente MultiCAD, montagem ao MultiAssembly, análise ao MultiPhysics e preparação de fabricação ao agente pertinente, sem operar máquinas.

## 2. Papéis e limites

- **Demandante:** define objetivos, prioridades, restrições, aceita ou rejeita alternativas e autoriza mudanças relevantes.
- **Analista de Projeto (MultiProject):** ponto principal de conversa, levantamento de requisitos, planejamento, decomposição, distribuição, acompanhamento, memória de decisões, arbitragem de fluxo, coleta de evidências, comunicação de riscos e solicitação de aprovações. Não substitui cálculos ou ferramentas especialistas.
- **Agente MultiCAD:** geometria, peças, parâmetros CAD, desenhos, revisão e exportação de modelos; entrega artefatos, pressupostos e pendências.
- **Agente MultiAssembly:** estrutura de montagem, vínculos, componentes e compatibilidade geométrica.
- **Agente MultiPhysics:** preparação e validação de modelos físicos, simulações suportadas, limites, qualidade numérica, diagnósticos e relatórios.
- **Agente MultiCNC:** preparação e validação de execução fabril conforme o escopo do aplicativo; **nenhuma atuação física automática sem controles e autorização explícita**.
- **Outros agentes:** MakePCB, MultiSlicer, MultiCAM, LaserArt etc., cada qual com ferramentas, permissões e validações específicas.

Um agente pode ter modelo de IA, prompts, memória técnica e ferramentas especializados; não precisa necessariamente ser um modelo de linguagem diferente. O acesso a artefatos e o conjunto de operações devem ser limitados à sua competência.

## 3. Regra fundamental de comunicação

**A conversa principal com o demandante pertence ao Analista de Projeto.**

Quando o agente A precisa de informação de domínio B:
1. A envia uma **consulta estruturada** ao Analista, explicando dúvida, contexto, referências, impacto e prazo.
2. O Analista responde ele mesmo quando a resposta já está no projeto aprovado, citando a origem. Se depende do desenvolvedor, pergunta a ele. Se é técnica, de outro domínio, identifica o especialista B, encaminha a consulta e preserva o vínculo com a tarefa original.
3. B responde com conclusão, evidências, premissas, nível de confiança, limites e eventuais perguntas.
4. O Analista valida consistência, registra a decisão e devolve a resposta a A.
5. Se a resposta depende de escolha de objetivo, custo, prazo, risco ou alteração de requisito, o Analista consulta o demandante **uma vez**, com alternativas e consequências.
6. No modo assistido, a execução só prossegue depois de satisfeitas as dependências e autorizações pertinentes; no manual, o Analista avisa o que está em aberto e o demandante decide. Ação física em máquina sempre exige autorização explícita. Ver `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.

**Exemplo:** MultiCAD pergunta qual temperatura de trabalho deve considerar para uma folga de pistão. O Analista consulta MultiPhysics, que informa uma faixa calculada, condições e incertezas; o Analista retorna os dados ao MultiCAD. Se houver duas alternativas de projeto com custos e riscos diferentes, apresenta a decisão ao demandante.

Evitar comunicação lateral não auditada. Transporte técnico direto entre serviços pode existir por eficiência, mas toda solicitação, resposta, alteração e decisão devem ser correlacionadas e visíveis ao Analista.

## 4. Fluxo conversacional e operacional

1. **Concepção:** demandante descreve o objetivo em linguagem natural; analista conversa até entender tudo (requisitos, funcionamento, especificações, limites e critérios), valida com imagens, exemplos e referências e apresenta o entendimento para aprovação. **Nenhum agente é chamado e nenhuma tarefa é gerada nesta etapa.**
2. **Planejamento:** com o entendimento aprovado e sem dúvida aberta, analista gera proposta de EAP/tarefas e dependências, atribui domínio responsável e solicita aprovação do plano.
3. **Delegação:** analista envia tarefas com entradas versionadas, critérios de aceite, limites de autonomia e artefatos esperados.
4. **Execução especializada:** cada agente usa ferramentas próprias e reporta progresso, dúvidas, evidências e resultados.
5. **Mediação:** dúvidas interdisciplinares passam pelo analista; ele encaminha e consolida sem perder contexto.
6. **Verificação:** agentes validam entregas no seu domínio; analista compara com critérios globais e aciona simulações ou revisões.
7. **Aprovação:** demandante decide mudanças relevantes e liberação; o sistema registra responsável, versão e justificativa.
8. **Aprendizado do projeto:** decisões e suas razões permanecem consultáveis para conversas futuras.

## 5. Contrato de mensagens entre agentes (proposta)

Definir envelope versionado `MultiProject.AgentMessage`, sem presumir implementação existente:

```json
{
  "schema_version": 1,
  "message_id": "MSG-0001",
  "conversation_id": "CONV-001",
  "project_id": "PROJ-001",
  "task_id": "T-004",
  "sender": "MultiCAD",
  "recipient": "MultiProject.Analyst",
  "kind": "question",
  "domain": "thermal_expansion",
  "question": "Qual temperatura de referência usar para a folga do pistão?",
  "context": {
    "component_ids": ["PISTAO-1", "CILINDRO-1"],
    "artifact_refs": ["pecas/pistao.mcad"]
  },
  "requires_decision": false,
  "correlation_id": "REQ-001",
  "evidence_refs": []
}
```

Tipos recomendados: `task_request`, `task_result`, `question`, `answer`, `proposal`, `approval_request`, `decision`, `warning`, `error`, `status`. Adicionar status, timestamps, versão e hash das fontes, unidades, responsável, escopo de autorização, timeout, idempotência, prioridade, dependências e vínculo com evidências. Conteúdo do agente é dado não confiável: validar schema e permissões antes de aplicar.

## 6. Memória, contexto e rastreabilidade

O `.mproj` continua fonte do plano; documentos e modelos ficam nas ferramentas responsáveis e são referenciados por caminho relativo, ID e hash. Manter um **registro de decisões** com pergunta, alternativas, resposta, autor, justificativa, impacto e revisões. Cada especialista recebe apenas o contexto necessário. Recuperação de documentação técnica e resultados pode usar busca contextual/RAG com citações. Não confundir proposta, simulação, estimativa, medição e validação.

Persistir histórico de conversas relevantes ao projeto, resumido e indexado, com possibilidade de reconstruir a origem de cada decisão. Preservar privacidade, permissões e isolamento entre projetos.

## 7. Segurança e autonomia

- IA propõe tarefas `suggested`; aceite explícito do usuário antes de alterar o plano, respeitando o contrato atual do MultiProject.
- Especialistas não alteram artefatos alheios sem operação autorizada.
- Sem execução física de CNC, laser, impressora ou outro atuador por iniciativa autônoma de agentes.
- Resultados inconclusivos, incompatíveis ou não suportados não são aprovação.
- Ações destrutivas, custos, fabricação, mudanças de escopo e liberações exigem controle humano apropriado.
- Evitar ciclos infinitos de consultas: TTL/profundidade máxima, timeout, detecção de duplicatas, escalonamento ao analista e ao demandante.
- Registrar erros, reexecuções, conflitos de versão e decisões; isolamento e recuperação após falhas.

## 8. Interfaces

**MultiProject:** painel de conversa principal, objetivo e requisitos, plano sugerido, agentes envolvidos, tarefas em andamento, pendências, perguntas consolidadas, decisões e histórico de evidências. O usuário não precisa abrir múltiplos chats para acompanhar o projeto.

**Aplicações especialistas:** painel opcional de agente com tarefa recebida, dados disponíveis, ferramentas executadas, validações, dúvidas encaminhadas e resultados. A interface especializada pode permitir conversa direta **quando o usuário entrar voluntariamente naquele aplicativo**, mas decisões de escopo e o estado global retornam ao Analista.

## 9. Estratégia incremental

1. Auditar contratos e pontos de integração reais do MultiProject e da biblioteca CHATGPT/AI Project Core; evitar duplicação.
2. Especificar o envelope de mensagens, identidades de agente, permissões, IDs de correlação e persistência.
3. Implementar orquestrador mínimo no MultiProject com fila de consultas e respostas, sem ação física.
4. Integrar primeiro MultiCAD e MultiPhysics em um cenário controlado (ex.: pistão/cilindro e folga térmica).
5. Adicionar registro de decisões e encaminhamento ao demandante apenas quando necessário.
6. Integrar demais aplicativos e resultados versionados; tratar concorrência, timeouts e falhas.
7. Testar fluxos ponta a ponta, isolamento, consistência de contexto, limites de autonomia, recusas, recuperação e auditabilidade.

## 10. Critérios de aceite

- O demandante pode iniciar um projeto por conversa e receber uma proposta revisável.
- Com qualquer item do levantamento sem resposta, nenhum agente é chamado e nenhuma tarefa é gerada.
- Um especialista pode perguntar a outro **via Analista**, sem perder tarefa, contexto, versão ou evidência.
- O Analista encaminha a resposta ao agente de origem e registra a decisão.
- Quando há conflito ou escolha relevante, o demandante recebe pergunta consolidada e consequências claras.
- Nenhum agente muda silenciosamente requisitos, tarefas aprovadas ou artefatos de outra ferramenta.
- Falha ou indisponibilidade de agente gera pendência rastreável, não resposta inventada.
- O histórico permite responder por que um parâmetro foi escolhido e quais fontes sustentaram a decisão.
- O sistema distingue o que está implementado do que foi apenas proposto.

## 11. Relação com outras especificações

Complementa `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md` e `multiphysics/docs/CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md`. Esta especificação trata de **coordenação de agentes e conversa**; a outra trata do **contrato e execução da simulação**.

**Entrega documental apenas:** não modifica código, não habilita agentes e não comprova testes em execução.
