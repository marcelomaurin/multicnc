# MultiProject — triagem de viabilidade prática (modo assistido)

**Estado:** especificação de requisito e experiência de usuário, ainda não implementada. **Escopo:** modo assistido de criação de projeto no MultiProject. **Decisão de produto:** o MultiProject é um sistema de projetos de engenharia, **não um sistema de pesquisa**.

## 1. Princípio fundamental

**Antes de decompor uma demanda em tarefas, propor soluções CAD, convocar agentes especialistas ou gerar cronograma, o Analista de Requisitos deve determinar se existe um caminho de execução prática tecnicamente fundamentado.**

Uma solicitação bem formulada não implica viabilidade. O sistema não deve transformar ideias sem base demonstrada em planos ficticiamente executáveis. Quando não houver caminho prático justificável, deve declarar **“Escopo atual inviável”**, explicar por quê e **bloquear o início do projeto**, abrindo uma conversa de negociação de alternativas viáveis. A demanda somente será encerrada se não houver alternativa viável aceita pelo demandante.

Não converter automaticamente o pedido em pesquisa, investigação científica, prova de conceito ou lista de tarefas exploratórias. Um eventual sistema de pesquisa é assunto futuro, fora do escopo atual.

## 2. Experiência de usuário

1. O usuário escolhe **Novo projeto** pelo fluxo existente.
2. O programa **pergunta: Manual ou Assistido?** O modo manual preserva o funcionamento atual, sem triagem nem bloqueio; todo bloqueio deste documento vale só no assistido. A pergunta, a triagem e o bloqueio foram implementados em 27/12/2026, com a primeira versão da conversa com o analista. Ver `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.
3. No modo assistido, o Analista de Requisitos conversa com o demandante para compreender o que ele quer construir, qual resultado físico pretende obter e em quais condições.
4. **Antes de gerar o plano**, realiza a **triagem de viabilidade prática**, consultando documentação técnica e limitações conhecidas. Os agentes das aplicações não são chamados nesta fase (ver `multiproject/docs/CONVERSA_COMO_CENTRO.md`).
5. Se viável, registra justificativa e limites, prossegue com levantamento detalhado de requisitos e então apresenta plano proposto para aprovação.
6. Se o escopo inicial for inviável, informa os impedimentos, registra o parecer e **não inicia o projeto**. Propõe alternativas de escopo praticáveis e negocia com o demandante, sem gerar tarefas, simulações ou cronograma de implementação.
7. Cada alternativa negociada passa por **nova triagem de viabilidade**. Somente quando o demandante aprovar um escopo considerado viável o projeto poderá começar. Se nenhuma alternativa for aceita, encerra-se a demanda com justificativa e histórico das propostas.
8. Se faltam dados essenciais, pergunta somente o necessário para concluir a triagem; não inventa premissas para aprovar. Se a evidência continuar insuficiente, **não aprova a viabilidade** nem abre plano executivo.

## 3. Critérios de viabilidade

A análise deve verificar, na medida aplicável:

- **Possibilidade física e técnica:** o princípio de funcionamento é compatível com conhecimento demonstrado e existem métodos de engenharia plausíveis para realizá-lo?
- **Disponibilidade tecnológica:** existem componentes, materiais, processos, ferramentas e competências acessíveis ou obteníveis dentro das restrições?
- **Executabilidade:** o objetivo pode ser convertido em requisitos verificáveis, etapas e critérios de aceitação realizáveis?
- **Restrições práticas:** custo, prazo, dimensões, energia, desempenho, fabricação, infraestrutura e condições legais/regulatórias relevantes.
- **Evidências e incerteza:** distinguir tecnologia comprovada, estimativa, hipótese não validada, ficção e informação insuficiente. Não afirmar impossibilidade absoluta quando a conclusão sustentada é ausência de viabilidade prática demonstrada.

A segurança permanece um requisito transversal importante **após e durante** a análise, mas não substitui o filtro de viabilidade prática.

## 4. Resultado da triagem

- **VIAVEL:** existe caminho prático fundamentado dentro das restrições informadas; prosseguir para requisitos e planejamento.
- **INVIAVEL:** não existe caminho prático fundamentado nas condições atuais, ou restrições essenciais tornam a execução inviável; **bloquear o início do projeto e negociar alternativas viáveis**; encerrar a demanda somente se nenhuma alternativa viável for aceita.
- **INDETERMINADO:** faltam dados ou evidências para decisão responsável; pedir esclarecimentos e manter o planejamento bloqueado. Não tratar como aprovação, nem iniciar pesquisa automaticamente.

A decisão deve guardar data, contexto, versão das restrições, razões, referências, limites e grau de confiança. “Inviável” refere-se às condições e evidências atuais, não necessariamente a uma impossibilidade eterna.

## 5. Exemplo: motor de dobra

**Demanda:** “Quero construir um motor de dobra como o da Enterprise.”

**Avaliação:** não existe tecnologia demonstrada de propulsão por dobra espacial apta à construção e operação como equipamento real. Conceitos teóricos especulativos não equivalem a uma solução de engenharia fabricável.

**Resposta esperada:** “Este projeto não tem viabilidade prática demonstrada com a tecnologia atual. Não há um método comprovado de construir e operar um motor de dobra como o solicitado. Por isso, não vou gerar um plano de fabricação ou simulação como se a tecnologia existisse. O projeto não será iniciado nesse escopo. Podemos avaliar alternativas tecnicamente viáveis; somente uma alternativa aceita e validada poderá virar projeto.”

**Não fazer:** gerar lista de peças imaginárias, atribuir prazos arbitrários, aprovar o projeto, nem abrir um programa de pesquisa por conta própria.

## 6. Exemplo: motor a combustão

**Demanda:** “Quero desenvolver um motor a combustão de quatro cilindros.”

**Avaliação:** tecnologia existente e tecnicamente demonstrada. O analista ainda precisa verificar restrições de potência, orçamento, fabricação, combustível, dimensões e aplicação antes de concluir viabilidade **para aquele caso concreto**. A existência genérica da tecnologia não garante viabilidade de qualquer especificação.

**Resposta esperada:** esclarecer condições decisivas, emitir conclusão fundamentada e, se viável, continuar para levantamento e aprovação de requisitos.

## 7. Integração com arquitetura agêntica

- **Analista de Requisitos / Analista de Projeto (MultiProject):** responsável pela conversa, consolidação de evidências e decisão de triagem.
- **Agentes especializados (MultiCAD, MultiPhysics, MultiCNC etc.):** não participam da triagem; só são chamados na produção, depois de tudo definido e aprovado.
- **Demandante:** pode corrigir requisitos ou restrições para uma nova avaliação, mas uma declaração de desejo não substitui evidência técnica.
- Nenhuma tarefa `suggested` de execução deve ser gerada antes da aprovação da viabilidade; manter o princípio atual de aprovação humana das propostas.

## 8. Requisitos de implementação (proposta)

- Adicionar etapa explícita de **Triagem de viabilidade** ao fluxo assistido, antes do gerador de plano da IA.
- Persistir resultado e justificativa com status versionado, separado de estados de tarefa existentes, evitando quebrar compatibilidade do `.mproj`.
- Impedir chamada de geração de plano enquanto status não for `VIAVEL`.
- Ao concluir `INVIAVEL`, manter a criação bloqueada e iniciar negociação de escopo, sem criar tarefas ou artefatos executivos; mostrar parecer, alternativas e respectivos impactos. Encerrar a demanda apenas se nenhuma alternativa viável for aceita.
- Permitir reavaliação somente quando o usuário modificar demanda, condições ou evidências; registrar histórico sem sobrescrever a conclusão anterior.
- Exibir distinção entre inviabilidade comprovada por restrições específicas e ausência de caminho tecnológico demonstrado.
- Não adicionar fluxo de pesquisa ao MultiProject atual.

## 9. Critérios de aceite

1. Uma demanda de motor de dobra é recusada como projeto executável com justificativa objetiva e **sem plano ou tarefas**, mas o analista pode propor objetivos alternativos realizáveis, claramente distintos do motor de dobra.
2. Uma demanda tecnicamente estabelecida, como motor de combustão, pode seguir após avaliação das restrições concretas.
3. Falta de dados bloqueia planejamento e gera pergunta específica, não aprovação fictícia.
4. Nenhum agente contorna o bloqueio de viabilidade.
5. O parecer pode ser consultado posteriormente com fontes e condições usadas.
6. O modo manual mantém o comportamento existente, sem bloqueio por viabilidade ou pendências (decisão do usuário, 26/12/2026).
7. O MultiProject não inicia pesquisa automaticamente.
8. O analista negocia alternativas sem ativar projeto inviável e reavalia tecnicamente cada escopo proposto.
9. Somente escopo **viável e explicitamente aceito pelo demandante** libera o início do projeto.
10. Se não houver alternativa aceita, encerra a demanda com histórico das propostas e motivos.

## 10. Documentos relacionados

- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`
- `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md`

**Esta entrega é somente documentação. Não há implementação, compilação nem testes executados.**

## 11. Regra de negociação de escopo (decisão posterior)

**Nunca começar um projeto inviável; negociar a demanda até chegar a um escopo viável aprovado, ou encerrar a demanda se não houver acordo.** A negociação ocorre **antes do início do projeto**, sem criar tarefas executivas e sem confundir alternativa com pesquisa.

O Analista de Requisitos deve: (1) explicar concretamente por que o escopo original é inviável; (2) propor uma ou mais alternativas realizáveis, indicando diferenças de objetivo, resultado, custo, prazo e limitações; (3) perguntar ao demandante qual alternativa atende sua necessidade; (4) reavaliar a viabilidade da alternativa escolhida; (5) registrar a aprovação explícita do novo escopo; e só então (6) permitir o planejamento e a execução. Se a pessoa não aceitar nenhuma alternativa, encerrar a demanda e registrar os motivos.

**Estados conceituais da demanda:** em análise → inviável/em negociação → alternativa em avaliação → viável/aguardando aprovação → aprovado/liberado para projeto; ou encerrado sem projeto. Esses estados são uma proposta de UX, não enums já implementados.

**Exemplo:** “motor de dobra” não se torna executável por negociação verbal. Uma alternativa como um simulador educacional de conceitos de propulsão só pode ser proposta como **outro objetivo**, explicitamente diferenciado e sujeito à aceitação do demandante e à própria análise de viabilidade. Não converter o pedido em pesquisa.
