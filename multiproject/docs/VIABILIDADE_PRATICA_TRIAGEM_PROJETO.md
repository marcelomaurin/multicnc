# MultiProject — triagem obrigatória de viabilidade prática

**Estado:** especificação de requisito e experiência de usuário, ainda não implementada. **Escopo:** modo assistido de criação de projeto no MultiProject. **Decisão de produto:** o MultiProject é um sistema de projetos de engenharia, **não um sistema de pesquisa**.

## 1. Princípio fundamental

**Antes de decompor uma demanda em tarefas, propor soluções CAD, convocar agentes especialistas ou gerar cronograma, o Analista de Requisitos deve determinar se existe um caminho de execução prática tecnicamente fundamentado.**

Uma solicitação bem formulada não implica viabilidade. O sistema não deve transformar ideias sem base demonstrada em planos ficticiamente executáveis. Quando não houver caminho prático justificável, deve declarar **“Projeto inviável”**, explicar por quê e **encerrar o fluxo de criação do projeto**.

Não converter automaticamente o pedido em pesquisa, investigação científica, prova de conceito ou lista de tarefas exploratórias. Um eventual sistema de pesquisa é assunto futuro, fora do escopo atual.

## 2. Experiência de usuário

1. O usuário escolhe **Novo projeto** pelo fluxo existente.
2. Seleciona **Manual** ou **Assistido**. O modo manual preserva o funcionamento atual; não se deve afirmar que essa seleção já está implementada.
3. No modo assistido, o Analista de Requisitos conversa com o demandante para compreender o que ele quer construir, qual resultado físico pretende obter e em quais condições.
4. **Antes de gerar o plano**, realiza a **triagem de viabilidade prática**, consultando documentação técnica, limitações conhecidas e, se necessário, especialistas das aplicações, via Analista de Projeto.
5. Se viável, registra justificativa e limites, prossegue com levantamento detalhado de requisitos e então apresenta plano proposto para aprovação.
6. Se inviável, informa a conclusão e a justificativa de forma objetiva, registra o resultado da triagem e **encerra o fluxo**, sem gerar tarefas, simulações ou cronograma de implementação.
7. Se faltam dados essenciais, pergunta somente o necessário para concluir a triagem; não inventa premissas para aprovar. Se a evidência continuar insuficiente, **não aprova a viabilidade** nem abre plano executivo.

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
- **INVIAVEL:** não existe caminho prático fundamentado nas condições atuais, ou restrições essenciais tornam a execução inviável; **encerrar o projeto/fluxo de criação** com motivo.
- **INDETERMINADO:** faltam dados ou evidências para decisão responsável; pedir esclarecimentos e manter o planejamento bloqueado. Não tratar como aprovação, nem iniciar pesquisa automaticamente.

A decisão deve guardar data, contexto, versão das restrições, razões, referências, limites e grau de confiança. “Inviável” refere-se às condições e evidências atuais, não necessariamente a uma impossibilidade eterna.

## 5. Exemplo: motor de dobra

**Demanda:** “Quero construir um motor de dobra como o da Enterprise.”

**Avaliação:** não existe tecnologia demonstrada de propulsão por dobra espacial apta à construção e operação como equipamento real. Conceitos teóricos especulativos não equivalem a uma solução de engenharia fabricável.

**Resposta esperada:** “Este projeto não tem viabilidade prática demonstrada com a tecnologia atual. Não há um método comprovado de construir e operar um motor de dobra como o solicitado. Por isso, não vou gerar um plano de fabricação ou simulação como se a tecnologia existisse. A criação do projeto será encerrada.”

**Não fazer:** gerar lista de peças imaginárias, atribuir prazos arbitrários, aprovar o projeto, nem abrir um programa de pesquisa por conta própria.

## 6. Exemplo: motor a combustão

**Demanda:** “Quero desenvolver um motor a combustão de quatro cilindros.”

**Avaliação:** tecnologia existente e tecnicamente demonstrada. O analista ainda precisa verificar restrições de potência, orçamento, fabricação, combustível, dimensões e aplicação antes de concluir viabilidade **para aquele caso concreto**. A existência genérica da tecnologia não garante viabilidade de qualquer especificação.

**Resposta esperada:** esclarecer condições decisivas, emitir conclusão fundamentada e, se viável, continuar para levantamento e aprovação de requisitos.

## 7. Integração com arquitetura agêntica

- **Analista de Requisitos / Analista de Projeto (MultiProject):** responsável pela conversa, consolidação de evidências e decisão de triagem.
- **Agentes especializados (MultiCAD, MultiPhysics, MultiCNC etc.):** podem fornecer pareceres técnicos delimitados, mas não iniciar execução nem aprovar unilateralmente a demanda.
- **Demandante:** pode corrigir requisitos ou restrições para uma nova avaliação, mas uma declaração de desejo não substitui evidência técnica.
- Nenhuma tarefa `suggested` de execução deve ser gerada antes da aprovação da viabilidade; manter o princípio atual de aprovação humana das propostas.

## 8. Requisitos de implementação (proposta)

- Adicionar etapa explícita de **Triagem de viabilidade** ao fluxo assistido, antes do gerador de plano da IA.
- Persistir resultado e justificativa com status versionado, separado de estados de tarefa existentes, evitando quebrar compatibilidade do `.mproj`.
- Impedir chamada de geração de plano enquanto status não for `VIAVEL`.
- Ao concluir `INVIAVEL`, finalizar o assistente sem criar tarefas ou artefatos executivos; oferecer visualização do parecer.
- Permitir reavaliação somente quando o usuário modificar demanda, condições ou evidências; registrar histórico sem sobrescrever a conclusão anterior.
- Exibir distinção entre inviabilidade comprovada por restrições específicas e ausência de caminho tecnológico demonstrado.
- Não adicionar fluxo de pesquisa ao MultiProject atual.

## 9. Critérios de aceite

1. Uma demanda de motor de dobra é recusada como projeto executável com justificativa objetiva e **sem plano ou tarefas**.
2. Uma demanda tecnicamente estabelecida, como motor de combustão, pode seguir após avaliação das restrições concretas.
3. Falta de dados bloqueia planejamento e gera pergunta específica, não aprovação fictícia.
4. Nenhum agente contorna o bloqueio de viabilidade.
5. O parecer pode ser consultado posteriormente com fontes e condições usadas.
6. O modo manual mantém o comportamento existente; mudanças de governança nesse modo exigem decisão de produto separada.
7. O MultiProject não inicia pesquisa automaticamente.

## 10. Documentos relacionados

- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`
- `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md`

**Esta entrega é somente documentação. Não há implementação, compilação nem testes executados.**
