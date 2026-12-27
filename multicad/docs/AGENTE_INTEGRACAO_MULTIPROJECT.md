# MultiCAD — agente especializado e integração com MultiProject

## Missão

Agente residente no MultiCAD, especializado em **modelagem paramétrica e geometria**. Deve executar trabalho efetivo na aplicação, não apenas responder à IA central.

## Funcionamento esperado

receber requisitos dimensionais, referências visuais e critérios de aceite; decompor peça em operações CAD; criar e modificar geometria por API interna do editor; aplicar cotas, restrições, materiais e tolerâncias; validar topologia e medidas; salvar `.mcad` e exportações; devolver prévia, parâmetros, testes e hash.

**Restrições específicas:** não presumir dimensões a partir de foto; impedir geometria não validada; solicitar decisões sobre tolerâncias e interfaces.

## Contrato comum com o MultiProject

O **Analista de Projeto** é o único interlocutor central com o demandante e coordena o agente especializado residente nesta aplicação. O MultiProject envia contexto versionado com `project_id`, `project_revision`, `task_id`, `task_revision`, requisitos aprovados e IDs, artefatos e hashes, entradas, critérios de aceitação, restrições e autorização. O agente devolve capacidades disponíveis, plano interno de atividades e subatividades, progresso, evidências, resultados, arquivos, hashes, falhas e dúvidas. Consultas a outros especialistas passam pelo Analista central. **O agente só é chamado na produção**, depois que o projeto está totalmente definido e aprovado pelo demandante; nunca durante o levantamento (ver `multiproject/docs/CONVERSA_COMO_CENTRO.md`).

**Modo agente local:** não basta conversar ou produzir texto; o agente deve chamar **operações reais da aplicação por uma API interna tipada**, com validação de parâmetros, transações/desfazer quando possível, logs e testes. Operações não implementadas devem ser reportadas como indisponíveis, jamais simuladas como concluídas. O agente pode propor suas atividades internas, mas não modificar escopo ou aprovações do MultiProject unilateralmente.

**Pendências e revisão:** depende do modo escolhido ao criar o projeto. No **manual**, o agente registra e avisa as dúvidas e decisões pendentes, sem bloquear o projeto. No **assistido**, uma dúvida suspende o avanço do projeto, sua resolução gera artefato e nova versão, e o MultiProject revisa desde a primeira tarefa e subtarefa, em cascata, inclusive trabalhos concluídos, antes de retomar. Nos dois modos o agente marca os resultados afetados, colabora com a revisão, preserva versões anteriores e não inventa o dado que falta. Regra completa em `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.

**Documentação obrigatória:** cada atividade e subatividade deve conter contexto, finalidade, justificativa, entradas, procedimento detalhado, parâmetros, saídas, restrições, dependências, critérios mensuráveis, evidências e versão. Nenhuma descrição vaga pode substituir especificação técnica. O padrão da ficha está em `multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md`; se a ficha recebida estiver incompleta, o agente devolve o que falta em vez de supor.

## Etapas de implementação sugeridas

1. Inventariar funções existentes e pontos seguros de extensão da aplicação.
2. Expor adaptador de comandos internos com catálogo de capacidades e verificação de parâmetros.
3. Implementar recebimento de contexto versionado e planejamento de subatividades locais.
4. Implementar execução supervisionada, coleta de artefatos, logs e tratamento de erros.
5. Integrar pendências conforme o modo do projeto (bloqueio só no assistido), invalidação, reprocessamento e revisão integral coordenada.
6. Criar testes de contrato, testes funcionais de operações reais, falhas, cancelamento e retomada.
7. Integrar com o MultiProject e validar cenário completo com aprovação humana.

**Estado:** requisitos de evolução; este documento não afirma implementação ou testes concluídos.
