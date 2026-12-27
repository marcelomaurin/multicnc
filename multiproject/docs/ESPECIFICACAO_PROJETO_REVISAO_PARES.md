# MultiProject — Documento de Especificação do Projeto e Revisão por Pares

**Status:** requisito funcional proposto para implementação; não significa funcionalidade existente.

## Objetivo

O MultiProject deve **gerar automaticamente um Documento de Especificação do Projeto (DEP)** a partir da conversa de levantamento de requisitos, referências e decisões registradas pelo Analista. O documento é um artefato versionado, legível e suficientemente detalhado para que terceiros compreendam, revisem e aprovem o projeto **sem depender da presença do solicitante que conversou com a IA**.

## Papéis distintos

- **Solicitante/interlocutor:** explica a necessidade, fornece referências e responde às perguntas do analista. Não é necessariamente quem tem competência para aprovar.
- **Analista de Projeto (IA):** conduz o levantamento, documenta requisitos, elabora o DEP, verifica lacunas e encaminha revisões.
- **Revisor(es) por pares:** profissionais designados para examinar requisitos, coerência, viabilidade, riscos, critérios de aceite e evidências; podem devolver comentários, pedidos de alteração ou parecer.
- **Aprovador(es) autorizados:** responsáveis formais por aprovar escopo, especificação e revisões. A aprovação do solicitante não substitui autorização formal quando os papéis são diferentes.
- **Agentes especializados:** emitem pareceres técnicos e evidências, mas não assumem autoridade de aprovação por padrão.

Os papéis e permissões devem ser configuráveis por projeto, com identificação, data e trilha de auditoria. Uma mesma pessoa pode ocupar mais de um papel somente se a política do projeto permitir; revisão por pares independente deve preservar a separação exigida.

## Conteúdo mínimo do DEP

1. Identificação, objetivo, contexto, motivação e partes interessadas.
2. Problema a resolver, resultados esperados, benefícios e critérios de sucesso.
3. Escopo incluído, exclusões, limites, interfaces e premissas **já validadas**.
4. Requisitos funcionais e não funcionais **individualmente identificados**, narrados com detalhes, critérios mensuráveis e prioridade.
5. Referências visuais, desenhos, vídeos, manuais, documentos e suas fontes, versões, licenças conhecidas e aprovações.
6. Restrições técnicas, normas aplicáveis quando verificadas, materiais, processos, segurança, recursos e orçamento.
7. Alternativas avaliadas e justificativa da viabilidade prática do escopo.
8. Matriz de rastreabilidade requisito ↔ referência ↔ decisão ↔ tarefa/subtarefa ↔ entregável ↔ validação.
9. Análise de congruência, riscos, dependências e interfaces entre módulos.
10. Estratégia de verificação, validação, testes e critérios de aceitação.
11. Proposta de EAP, tarefas/subtarefas, responsáveis, durações e dependências, quando a fase de planejamento estiver aprovada.
12. Histórico de revisões, pendências resolvidas, pareceres dos revisores e aprovações formais.

A redação deve ser extensa o suficiente para eliminar ambiguidades relevantes, com linguagem técnica clara, contexto e justificativas; evitar apenas tópicos telegráficos. **Não inventar fatos:** lacunas geram perguntas e impedem aprovação até resolução.

## Fluxo de elaboração, revisão e aprovação

1. O solicitante conversa com o Analista e fornece necessidades e referências.
2. O Analista produz o DEP preliminar, detalhado, com vínculos aos artefatos originais.
3. Antes de submeter, executa triagem de viabilidade e incongruências, resolvendo dúvidas com o interlocutor e especialistas.
4. Envia uma **versão congelada** do DEP a revisores por pares designados. Cada comentário aponta seção, requisito, evidência, gravidade, autor e data.
5. O Analista consolida os pareceres, apresenta conflitos e negocia alterações; não elimina objeções técnicas por conta própria.
6. Toda alteração gera nova revisão do DEP e, se aplicável, nova rodada de revisão por pares. Pareceres e respostas tornam-se artefatos permanentes.
7. O(s) aprovador(es) formal(is), que podem ser diferentes do interlocutor, aprovam **a versão específica** do documento e do escopo.
8. Só então o MultiProject libera o planejamento assistido e propõe automaticamente tarefas e subtarefas; o plano gerado também passa pela revisão e aprovação pertinente antes da execução.
9. Uma nova dúvida ou mudança posterior bloqueia o avanço, gera artefato de resolução, nova versão e revisão integral em cascata **desde a primeira tarefa**, conforme a política já documentada.

**Estados sugeridos:** em elaboração → em revisão por pares → devolvido para ajustes / revisado → aguardando aprovação formal → aprovado / rejeitado / substituído. Não permitir execução com DEP sem aprovação vigente ou parecer bloqueante aberto.

## Requisitos de interface

- Visão única de documento com navegação por seções, requisitos, referências visuais e comentários ancorados.
- Comparação entre versões, alterações destacadas, autor, data e motivo.
- Painel de revisores, pareceres, divergências e aprovações; permissões por papel.
- Exportação para PDF e formato editável, preservando identificadores e histórico, sem depender da conversa.
- Integração com arquivos e revisões do projeto `.mproj`.

## Critérios de aceite

- O DEP é gerado a partir de informações confirmadas e pode ser compreendido por revisor externo à conversa.
- Interlocutor e aprovador são papéis separados; nenhuma aprovação é presumida.
- Revisores por pares conseguem comentar, solicitar mudanças e emitir parecer sobre versão específica.
- Uma objeção bloqueante ou dúvida não resolvida impede aprovação e início/continuidade.
- Toda revisão conserva versões, pareceres, evidências e aprovações anteriores.
- O gerador de tarefas usa somente o escopo formalmente aprovado.
- Mudanças após aprovação acionam revisão de impacto integral em cascata.

## Relação com outras especificações

- `multiproject/docs/REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`
- `multiproject/docs/VIABILIDADE_PRATICA_TRIAGEM_PROJETO.md`
- `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`
- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`
