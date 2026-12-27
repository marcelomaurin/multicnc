# MultiProject — Pendências, decisões e revisão integral em cascata

**Estado:** especificação proposta; documentação apenas, sem alteração de código. **Aplicação:** criação assistida, planejamento e execução de projetos.

## 1. Princípio: o modo escolhido define se há bloqueio

**Decisão do usuário (26/12/2026): o MultiProject não é travado.** Ao criar um projeto, o programa pergunta: **Manual** ou **Assistido**?

- **Modo manual:** funciona como hoje, sem bloqueio por dúvidas, viabilidade, incongruências ou pendências. O usuário monta e conduz o projeto. Pendências podem ser registradas e aparecem como aviso; a revisão em cascata é opcional.
- **Modo assistido:** o Analista de Projeto conduz a conversa e valem as regras deste documento. O projeto não começa nem continua com dúvidas, hipóteses não validadas, decisões pendentes ou incongruências em aberto. Uma nova dúvida suspende o projeto inteiro, e a retomada exige a revisão em cascata.

Vale para todas as especificações do MultiProject e dos agentes: onde um texto falar em bloquear, impedir ou suspender o projeto, trata-se do modo assistido. Projetos existentes continuam no modo manual.

**Nos dois modos:** nada é marcado como resolvido, aprovado ou validado sem ter sido; as verificações de artefato que o programa já faz continuam; e movimento de máquina, laser ou impressora depende de ação explícita do usuário e dos intertravamentos do MultiCNC.

A revisão em cascata, quando feita, começa **na primeira tarefa do projeto** e percorre todas as tarefas e subtarefas na sequência lógica, mesmo que o impacto pareça localizado.

## 2. Captura e resolução de pendências

Cada pendência recebe ID, descrição detalhada, origem, momento da detecção, tarefas e requisitos relacionados, classificação, responsável e estado. Estados propostos: aberta, em análise, resolvida aguardando revisão, revisão em andamento, encerrada após validação.

A IA pode investigar, propor alternativas e, só durante a produção, consultar agentes especialistas, mas não inventa certezas nem toma decisões de escopo pelo demandante. A resolução deve conter: pergunta original, resposta acordada, evidências e referências, justificativa, alternativas consideradas, pessoa que aprovou, data, versões dos requisitos e artefatos envolvidos.

**A resolução é um artefato permanente do projeto**, com histórico e rastreabilidade, não apenas uma mensagem de chat. Uma pendência não desaparece: fica registrada com a decisão e o efeito sobre o projeto.

## 3. Bloqueio de início e continuidade (somente no modo assistido)

No modo manual, as situações abaixo geram aviso e registro, sem impedir o usuário de prosseguir.

- **Antes da abertura executiva:** verificar viabilidade, escopo e requisitos aprovados, referências e incongruências; qualquer pendência aberta impede liberação do projeto.
- **Durante o trabalho:** uma nova dúvida, hipótese não comprovada, contradição ou decisão relevante suspende novas execuções e aprovações. Registrar o estado dos trabalhos em andamento e colocar a execução em condição segura; a implementação concreta deve prever parada segura de máquinas sem desligamentos perigosos ou perda de dados.
- A resolução da dúvida **não libera imediatamente** a execução: exige revisão integral em cascata, atualização da versão e revalidação.
- Somente quando todas as pendências estiverem resolvidas, a revisão concluída e a nova versão aprovada o projeto pode prosseguir.

## 4. Revisão em cascata desde a primeira tarefa

Obrigatória no modo assistido; opcional no manual. Após resolver uma dúvida:

1. Congelar a versão anterior como histórico, registrar a resolução e criar uma **nova revisão do projeto**.
2. Retornar à **primeira tarefa da estrutura**, inclusive tarefas já concluídas. Ordenar por dependências e, dentro de cada nível, por sequência definida e rastreável. Em caso de múltiplas tarefas iniciais paralelas, todas entram na revisão.
3. Para cada tarefa e subtarefa, verificar: requisitos, especificação narrativa, entradas, decisões, artefatos, versões, critérios de aceitação, vínculos, dependências, recursos, custos, duração, riscos, validações e entregas.
4. Classificar impacto: sem impacto (registrar verificação e evidência); requer ajuste (alterar e versionar); invalida resultado (reabrir tarefa/artefato e reexecutar verificações); ou nova pendência (interromper revisão e resolver antes de avançar).
5. **Repactuar cada atividade atingida:** propor o que muda em especificação, resultado esperado, prazo, custo, recurso e dependências, e aplicar só o que a pessoa aceitar (ver `multiproject/docs/CONVERSA_COMO_CENTRO.md`). Aplicar ajustes, propagar consequências às tarefas dependentes e **continuar a inspeção até a última tarefa**, mesmo quando não for encontrado impacto em etapas intermediárias.
6. Reavaliar o conjunto: viabilidade, coerência entre requisitos e artefatos, cobertura de requisitos, grafo de dependências, prazos, recursos e critérios de aceite.
7. Apresentar relatório comparativo da revisão, alterações e decisões; solicitar aprovação necessária do demandante e, no modo assistido, liberar retomada somente após passar todas as verificações.

A inspeção é **integral**, mas a reexecução física ou digital só é exigida para o que realmente foi invalidado; tarefas sem impacto ficam registradas como verificadas, não são refeitas sem necessidade.

## 5. Descrições detalhadas em todos os níveis

O Analista e os agentes especializados devem produzir documentação **rica e suficientemente narrativa** para projeto, tarefas e subtarefas: contexto, finalidade, justificativa, descrição técnica, procedimento, entradas, saídas, premissas validadas, limites, referências, riscos, dependências, critérios mensuráveis de aceitação e evidências de conclusão.

O padrão completo está em `multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md`. Não usar apenas títulos genéricos ou resumos insuficientes. Detalhe não autoriza invenção: lacunas relevantes viram pendências registradas, que só bloqueiam o projeto no modo assistido.

## 6. Artefatos de revisão e rastreabilidade

Registros conceituais propostos:
- `ProjectRevision`: versão anterior/nova, motivo, resolução que a originou, autor, data, estado de revisão e aprovação.
- `PendingDecision`: ID, pergunta, origem, evidências, responsável, resposta, aprovação, estado e versões afetadas.
- `RevisionInspection`: versão, ID de cada tarefa/subtarefa, ordem de inspeção, achados, classificação de impacto, ajustes, artefatos invalidados, verificações, decisão e resultado.
- `ChangeImpactReport`: comparativo entre versões, lista integral das tarefas examinadas, alterações, novas dependências, resultados de testes e autorização de retomada.

Todos os documentos e referências relevantes devem ser vinculados ao `.mproj` por identificadores e versões, com integridade verificável.

## 7. Agentes especializados

O Analista de Projeto coordena a revisão e media consultas aos agentes das aplicações. Um agente MultiCAD, por exemplo, pode precisar reavaliar dimensões, geometria e arquivos gerados; MultiPhysics pode revalidar simulações; MultiCNC pode reavaliar fabricação. O parecer técnico deve apontar artefatos e evidências. No modo assistido, nenhum agente ignora o bloqueio global; em nenhum caso um agente libera unilateralmente o projeto.

## 8. Exemplo (no modo assistido)

Durante a construção de um motor, surge uma dúvida sobre a temperatura máxima do material da carcaça. O MultiProject suspende o avanço, investiga com agentes apropriados e solicita aprovação da decisão. A resposta e as evidências tornam-se artefato. Cria-se uma nova revisão e o sistema percorre **desde a primeira tarefa**, inclusive especificações já aprovadas: requisitos do motor, desenho da carcaça, peças relacionadas, montagem, simulação, fabricação e testes. Em cada tarefa registra se houve impacto e corrige o que for necessário. Somente após percorrer toda a estrutura, revalidar e aprovar a nova versão o projeto é retomado.

## 9. Critérios de aceite

1. Ao criar um projeto, o programa pergunta Manual ou Assistido. No modo manual, o projeto inicia e continua com pendência aberta, mostrando aviso. Os itens 2, 4, 7 e 8 valem no modo assistido.
2. No modo assistido, não é possível iniciar projeto com pendência aberta, e nova pendência bloqueia o avanço do projeto inteiro até resolução e revisão.
3. Resolução gera artefato versionado com pergunta, resposta, evidências, responsável e aprovação.
4. Toda resolução relevante cria revisão nova e **inspeciona todas as tarefas e subtarefas desde a primeira**, inclusive concluídas.
5. A revisão documenta explicitamente ausência ou presença de impacto por tarefa.
6. Mudanças se propagam em cascata; artefatos e resultados invalidados são reavaliados.
7. Uma nova pendência encontrada na revisão impede a retomada.
8. O sistema só libera o projeto após revisão integral, revalidação e aprovações necessárias.
9. Todas as tarefas e subtarefas têm descrições técnicas e narrativas completas.
10. A revisão não obriga refazer fisicamente tarefas comprovadamente não afetadas.

## 10. Documentos relacionados

- `multiproject/docs/VIABILIDADE_PRATICA_TRIAGEM_PROJETO.md`
- `multiproject/docs/REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`
- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`

**Importante:** estes comportamentos são requisitos para a evolução do MultiProject, não funcionalidades confirmadas como já implementadas.
