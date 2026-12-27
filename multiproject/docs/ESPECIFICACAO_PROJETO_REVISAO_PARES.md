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

A redação deve ser extensa o suficiente para eliminar ambiguidades relevantes, com linguagem técnica clara, contexto e justificativas; evitar apenas tópicos telegráficos. **Não inventar fatos:** lacunas geram perguntas e ficam registradas; no modo assistido, impedem a aprovação até a resolução.

## Configuração de etapas opcionais

**Atualização do usuário (27/12/2026):** no modo assistido, a documentação do projeto é **sempre gerada** ao fechar o escopo. A aprovação é opcional, pode ser de outra pessoa e tem parâmetros próprios em [APROVACAO_DO_PROJETO.md](APROVACAO_DO_PROJETO.md). A revisão por pares continua opcional. O texto abaixo vale no que não contrariar isso.

**Correção de escopo acordada:** geração formal do Documento de Especificação do Projeto, revisão por pares e emissão de Documento de Aprovação são **três etapas independentes e opcionais**, configuráveis no fluxo de cada projeto. Não são requisitos obrigatórios de todos os projetos. Ao habilitar cada etapa, o MultiProject cria as tarefas e subtarefas correspondentes, com responsáveis, dependências, artefatos, critérios de aceite e vínculos aos requisitos. Ao dispensá-la, registra a escolha, autor e justificativa, sem gerar tarefas dessa etapa. A seleção pode ser revisada mediante controle de mudanças.

O documento de especificação, os pareceres e o documento de aprovação, **quando produzidos**, tornam-se artefatos versionados vinculados ao projeto e à sua matriz de rastreabilidade. O documento de aprovação formal atesta apenas o que foi efetivamente aprovado por autoridade designada; nunca deve ser fabricado para um fluxo que dispensou aprovação formal. A aprovação de conteúdo e escopo pelo responsável aplicável ao fluxo só é exigida para liberar a execução no modo assistido.

**Modo do projeto:** ao criar o projeto, o programa pergunta Manual ou Assistido. No manual, dúvidas, hipóteses, decisões pendentes e incongruências geram aviso, sem bloqueio. No assistido, o projeto não inicia nem continua com elas em aberto, e mudanças seguem bloqueio e revisão em cascata. Regra completa em `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`, seção 1.

## Fluxo de elaboração, revisão e aprovação

1. O solicitante conversa com o Analista e fornece necessidades e referências. O fluxo configura quais das três etapas documentais opcionais serão utilizadas.
2. **Se habilitada a geração do DEP**, o Analista produz o documento preliminar, detalhado, com vínculos aos artefatos originais; caso contrário, mantém os requisitos e decisões registrados no projeto.
3. Antes de submeter, executa triagem de viabilidade e incongruências, resolvendo dúvidas com o interlocutor, sem chamar os agentes das aplicações.
4. **Se habilitada a revisão por pares**, envia a versão congelada do DEP ou o pacote de requisitos equivalente a revisores designados. Cada comentário aponta seção, requisito, evidência, gravidade, autor e data.
5. O Analista consolida os pareceres, apresenta conflitos e negocia alterações; não elimina objeções técnicas por conta própria.
6. Toda alteração gera nova revisão do DEP e, se aplicável, nova rodada de revisão por pares. Pareceres e respostas tornam-se artefatos permanentes.
7. **Se habilitada a etapa de documento de aprovação**, o(s) aprovador(es) formal(is), que podem ser diferentes do interlocutor, aprovam uma versão específica e o sistema emite o documento correspondente. Se dispensada, registra-se a decisão/autorização aplicável ao fluxo sem emitir documento formal.
8. No modo assistido, somente após resolver todas as pendências e concluir as etapas habilitadas o MultiProject libera o planejamento assistido e propõe automaticamente tarefas e subtarefas; o plano gerado também passa pela revisão e aprovação pertinente antes da execução.
9. No modo assistido, uma nova dúvida ou mudança posterior bloqueia o avanço, gera artefato de resolução, nova versão e revisão integral em cascata **desde a primeira tarefa**, conforme a política já documentada.

**Estados sugeridos:** em elaboração → em revisão por pares → devolvido para ajustes / revisado → aguardando aprovação formal → aprovado / rejeitado / substituído. No modo assistido, não permitir execução com parecer bloqueante aberto, decisão pendente ou falta de aprovação exigida pelo fluxo configurado. Não exigir DEP ou documento formal quando a respectiva etapa foi dispensada.

## Requisitos de interface

- Visão única de documento com navegação por seções, requisitos, referências visuais e comentários ancorados.
- Comparação entre versões, alterações destacadas, autor, data e motivo.
- Painel de revisores, pareceres, divergências e aprovações; permissões por papel.
- Exportação para PDF e formato editável, preservando identificadores e histórico, sem depender da conversa.
- Integração com arquivos e revisões do projeto `.mproj`.

## Critérios de aceite

- Quando habilitada, a geração do DEP produz texto baseado em informações confirmadas, compreensível por revisor externo à conversa.
- Interlocutor e aprovador são papéis separados; nenhuma aprovação é presumida.
- Quando habilitada, a revisão por pares permite comentar, solicitar mudanças e emitir parecer sobre versão específica.
- No modo assistido, uma objeção bloqueante ou dúvida não resolvida impede aprovação e início/continuidade.
- Toda revisão conserva versões, pareceres, evidências e aprovações anteriores.
- No modo assistido, o gerador de tarefas usa somente escopo validado e autorizado conforme o fluxo configurado, sem exigir documentos formais dispensados.
- Mudanças após aprovação acionam, no modo assistido, revisão de impacto integral em cascata; no manual, ela é opcional.

## Relação com outras especificações

- `multiproject/docs/REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`
- `multiproject/docs/VIABILIDADE_PRATICA_TRIAGEM_PROJETO.md`
- `multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`
- `multiproject/docs/ARQUITETURA_AGENTES_ESPECIALIZADOS.md`

## Testes das opções de fluxo

- Projeto simples com as três etapas dispensadas: registra escolhas, não cria documentos formais; no modo manual, avisa das pendências e segue; no assistido, bloqueia.
- Projeto com somente especificação: gera DEP, mas não presume revisão por pares nem emite documento de aprovação.
- Projeto com revisão por pares e sem documento de aprovação: registra pareceres e decisão de liberação, sem inventar certificado.
- Projeto com todas as etapas: gera documentos, tarefas e aprovações vinculados à versão correta.
- Mudança após liberação, no modo assistido: suspende avanço, resolve dúvida, registra artefato e revisa desde a primeira tarefa.
