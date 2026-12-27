# MultiProject — requisitos visuais, artefatos de referência e análise de incongruências

**Estado:** especificação funcional e de experiência de usuário; não implementada por este documento. **Escopo:** modo assistido, captura de requisitos e validação prévia ao início de projetos de engenharia.

## 1. Princípio

**Os bloqueios deste documento valem somente no modo assistido.** Ao criar o projeto, o programa pergunta Manual ou Assistido; no manual, incongruências são aviso e o usuário decide. Ver `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.

Durante a conversa com o demandante, o Analista de Requisitos deve **apresentar visualmente** propostas de requisitos, coletar e organizar referências, documentar processos de funcionamento e fabricação e **obter aprovação explícita** antes de converter propostas em requisitos contratuais do projeto.

**Antes de iniciar o projeto, o MultiProject deve identificar e resolver contradições entre requisitos, referências, artefatos e restrições.** Um conjunto contraditório não pode ser liberado para planejamento executivo.

Esta etapa complementa a **triagem de viabilidade prática**: viabilidade e congruência são verificações diferentes, ambas necessárias. O MultiProject não inicia projetos inviáveis ou com incongruências críticas não resolvidas.

## 2. Fluxo conversacional e visual

1. O demandante inicia novo projeto e o programa pergunta: Manual ou Assistido? Os passos seguintes são do modo assistido.
2. O Analista de Requisitos conversa para compreender a demanda e verificar viabilidade prática; se inviável, negocia alternativas, sem iniciar projeto.
3. Durante a captura, a pessoa pode fornecer fotos, exemplos de produtos, desenhos, vídeos, manuais, especificações, descrições de operação, fluxos de fabricação e outros materiais relevantes ao contrato.
4. A IA pode **pesquisar ou gerar uma referência visual** para esclarecer a intenção: “É desse jeito que você quer?”. Exibir origem, licença/condições de uso quando conhecidas, e avisar se é referência ilustrativa ou representação técnica.
5. A pessoa confirma, rejeita ou pede modificações. **A imagem apresentada não é automaticamente um requisito aprovado.**
6. O sistema salva a referência selecionada como **artefato versionado do projeto**, vinculando-a à proposta de requisito, com origem, contexto, data e decisão do demandante.
7. A IA redige um requisito **verificável** e apresenta texto, mídia associada, medidas, tolerâncias, condições e critérios de aceite. A pessoa aprova a **versão específica**.
8. Antes de liberar o início do projeto, o sistema executa uma **análise de incongruências** entre todos os requisitos, artefatos, processos e restrições.
9. Conflitos são apresentados com os itens envolvidos, a razão do conflito e alternativas de correção. O demandante decide o ajuste; a IA não altera silenciosamente requisitos aprovados.
10. A análise é repetida após cada ajuste relevante. Somente com **escopo viável, requisitos aprovados e conflitos bloqueantes resolvidos** o projeto pode seguir para planejamento e execução.

## 3. Artefatos que o MultiProject deve gerenciar

- Fotos de referência de produtos e componentes.
- Imagens pesquisadas, geradas ou fornecidas pelo demandante.
- Desenhos, esboços, modelos e documentos técnicos.
- Descrições e diagramas de funcionamento.
- Descrições, fluxogramas e registros de processos de produção.
- Catálogos, manuais, normas, vídeos e outras fontes relacionadas ao contrato.
- Requisitos, critérios de aceite, decisões, justificativas e pareceres de viabilidade/congruência.

**Responsabilidade:** o MultiProject organiza, indexa, relaciona, versiona e documenta essas referências no contexto do projeto. Modelos CAD e artefatos técnicos nativos continuam sob responsabilidade de suas aplicações; referenciar por identificador, caminho e hash, evitando cópias desnecessárias.

## 4. Estados e aprovação

**Artefato de referência:** coletado → apresentado → selecionado/rejeitado → versionado e vinculado. A seleção de uma referência não implica que todas as características visuais sejam exigências.

**Requisito:** proposto → em revisão → aprovado/rejeitado → eventualmente substituído por nova revisão aprovada.

O registro de aprovação deve conter: usuário responsável, data/hora, versão, conteúdo textual aprovado, identificador e versão/hash dos artefatos associados e critérios verificáveis. Mudança posterior invalida a aprovação anterior naquilo que foi alterado e exige nova confirmação.

A interface deve permitir visualizar lado a lado a referência, a interpretação da IA e o requisito escrito, com ações **Aprovar**, **Solicitar alteração** e **Rejeitar**.

## 5. Análise de incongruências

A análise deve buscar, pelo menos:
- **Dimensional/geométrica:** imagem ou modelo incompatível com medidas, folgas, volumes ou interfaces exigidas.
- **Funcional:** dois requisitos determinam comportamentos mutuamente exclusivos.
- **Operacional:** um processo exige condição proibida por outro (temperatura, pressão, sequência, energia etc.).
- **Material e fabricação:** material, método ou tolerância incompatível com processo ou equipamento disponível.
- **Desempenho/recursos:** potência, consumo, custo, massa, prazo ou outras metas que não podem coexistir sob as restrições assumidas.
- **Documental:** versões divergentes de desenhos, normas, catálogos ou instruções; duplicações conflitantes.
- **Visual-semântica:** referências visuais sugerem atributos incompatíveis, mas sem assumir que uma foto prova dimensões ou propriedades não documentadas.

A IA pode **sinalizar suspeitas** com explicação e evidências. Verificações determinísticas e cálculos devem confirmar conflitos técnicos quando aplicável; pareceres dos agentes especialistas, só na produção. **Não declarar uma contradição como comprovada apenas por interpretação de imagem ou por inferência de IA.**

Cada achado deve indicar: IDs e versões dos itens envolvidos, descrição, categoria, gravidade, evidência, confiança, impacto e alternativas de resolução.

**Gravidade:** bloqueante (impossibilita cumprir simultaneamente requisitos aprovados), relevante (precisa de esclarecimento antes de congelar escopo) e informativa (possível ambiguidade, sem bloqueio automático). Uma suspeita não confirmada exige revisão, não rejeição arbitrária.

## 6. Exemplo

O demandante aprova uma imagem de referência de um equipamento compacto, um requisito de gabinete com largura máxima de 300 mm e outro requisito que impõe um conjunto interno de 380 mm sem possibilidade de reposicionamento.

O MultiProject apresenta os dois requisitos, o desenho/foto e as medidas que sustentam o conflito. Sugere alternativas: ampliar o gabinete, substituir/reduzir o conjunto ou revisar a disposição. **Não escolhe por conta própria.** Após a decisão do demandante, atualiza propostas, solicita aprovações das revisões e verifica novamente a congruência.

## 7. Modelo de dados proposto (não implementado)

- `Requirement`: id, revision, text, category, measurable_acceptance, status, approvals, artifact_refs.
- `ReferenceArtifact`: id, type, uri_or_path, hash, source, license, description, extracted_claims, project_links, revision.
- `Conflict`: id, item_refs_and_revisions, class, severity, status, evidence_refs, rationale, proposed_resolutions, resolution_decision.
- `Approval`: actor, timestamp, target_id, target_revision, decision, comment.

Guardar no projeto os vínculos e registros de aprovação; arquivos externos permanecem versionados/referenciados com integridade. Evitar interpretar descrições acima como schema já existente.

## 8. Integração agêntica

O Analista de Projeto no MultiProject é o interlocutor único do demandante. Durante o levantamento ele não chama agentes: resolve conversando, com referências e cálculos (ver `multiproject/docs/CONVERSA_COMO_CENTRO.md`). Na produção, se precisar confirmar incompatibilidade mecânica, elétrica, térmica ou fabril, consulta os agentes MultiCAD, MultiPhysics, MultiCNC ou outros por mensagens rastreáveis. Os especialistas devolvem evidências e limitações; o Analista consolida e pede decisão humana quando necessária.

## 9. Critérios de aceite

1. A IA apresenta uma referência visual e pergunta se corresponde à intenção; o usuário pode confirmar, rejeitar ou ajustar.
2. A referência confirmada é salva como artefato com origem, versão e vínculo ao requisito, **sem aprovação implícita do requisito**.
3. O requisito só entra na base aprovada após aceite explícito de sua versão e critérios.
4. O MultiProject identifica e apresenta incompatibilidades entre múltiplos artefatos e requisitos antes do início do projeto.
5. Conflitos bloqueantes impedem a liberação; a resolução exige alteração rastreada e aprovação da versão revisada.
6. Uma alteração em imagem, desenho ou requisito reabre verificações afetadas.
7. Sem viabilidade prática demonstrada, não se inicia projeto, mesmo que não haja conflitos documentais.
8. O projeto guarda evidências suficientes para justificar cada requisito e cada decisão.
9. A coleta e negociação de referências ocorre antes do início executivo, sem produzir tarefas de fabricação prematuramente.

## 10. Relação com outras decisões

- `multiproject/docs/VIABILIDADE_PRATICA_TRIAGEM_PROJETO.md`: triagem, negociação de alternativas e bloqueio de demandas inviáveis.
- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`: analista mediador e agentes especialistas.
- `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md`: validação temporal posterior ao escopo consolidado.

**Entrega documental apenas:** não altera código nem afirma que os fluxos descritos já funcionam.
