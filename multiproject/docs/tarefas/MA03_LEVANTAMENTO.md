# MA03: levantamento completo

> **Situação em 27/12/2026.** Parte 1 enviada: `TAISurvey` (CHATGPT), `src/core/multiproject_survey.pas`, contrato v2 em `src/integration/multiproject_analyst.pas`, bloqueio (`SurveyLock`, dentro de `DecisionLock`), gravação no `.mproj` e a conversa inteira (Anotado/Corrigir, troca, valor sugerido, três saídas, resumo e "Está certo"). **Falta a parte 2:** o painel "O que já sabemos" à direita (com Mudar, De onde veio e Ver o entendimento), as capturas e a entrega. Os textos do painel já estão nos 11 idiomas.

**1. Contexto.** É a fase Entender. Hoje o analista ajuda a escrever o objetivo e, com a viabilidade aceita, o programa já deixa gerar tarefas. O usuário corrigiu isso: **o analista não chama ninguém e não faz nada enquanto não estiver tudo definido.** A MA04, a MA05, a MA06 e a MA07 usam o que esta tarefa guarda.

**2. Finalidade.** Fazer o analista saber o que ainda não sabe. Se sair errado, ele começa a produzir com lacuna, e a dúvida aparece com a peça já feita.

**3. Requisitos atendidos.** `../CONVERSA_COMO_CENTRO.md`, "Fase 1" e "Passagem".

**4. Entradas.** MA02; `TPJAnalystReply` e o contrato `MultiProject.AIAnalyst` v1; `DecisionLock`.

**5. Especificação**

**Itens do levantamento**

| Grupo | Item | Sempre pergunta |
| --- | --- | --- |
| O que é | para que serve; quem usa; onde fica; o que já existe parecido | sim |
| Funcionamento | o que acontece, em ordem; o que a pessoa faz e o que ele faz; quando dá errado; ligar, parar e emergência | sim |
| Especificações | medidas; peso e carga; velocidade ou tempo; energia; materiais; precisão; ambiente (calor, água, poeira); aparência | conforme o projeto |
| Limites | o que fica de fora; máquinas e recursos que tem; quantidade; prazo; custo | sim |
| Conferência | como saber que ficou pronto | sim |

O analista pode acrescentar itens próprios do projeto ("vazão", "número de botões"). Não pode apagar os que sempre pergunta.

**Estado do item**

| Estado | Significa | Conta como resolvido |
| --- | --- | --- |
| `open` | sem resposta | não |
| `asking` | perguntado agora | não |
| `answered` | respondido pela pessoa | sim |
| `estimated` | valor sugerido pelo analista e **aceito** pela pessoa, com a base escrita | sim, marcado como estimativa |
| `not_applicable` | não se aplica, com o motivo | sim |

**Requisitos.** Das respostas saem requisitos numerados: `RQ-01`, texto, como conferir, item de origem, data e estado (`proposed`, `confirmed`, `rejected`, `replaced`). O ID nunca é reaproveitado.

**No `.mproj`:** `survey` (itens) e `requirements`. Use um registro genérico na CHATGPT se servir a outros projetos do usuário (o Planejador é candidato).

**Contrato `MultiProject.AIAnalyst` v2:** além de `message`, traz `survey_updates` (item, valor, trecho da fala da pessoa que sustenta), `new_items`, `requirements`, `asking` (até 2 itens) e `quick_replies` (até 3). O programa confere que o **trecho citado existe na conversa**; sem ele, a atualização é recusada. É isso que impede a IA de inventar resposta.

**Bloqueio.** `DecisionLock` passa a incluir: levantamento com item não resolvido, ou entendimento não confirmado. Com isso, geração por IA, regras, aceite de sugestão, avanço de tarefa e abertura de ferramenta com tarefa ficam parados. No manual, nada muda.

**Interface**

![O que já sabemos](telas/tela_1_entender.png)

**Painel "O que já sabemos"** (direita):

- Topo: "9 de 16" e os grupos. Cada item tem ponto de cor, nome e a resposta em uma linha.
- **Clicar num item** leva a conversa para ele: o campo ganha o assunto e o analista pergunta. Se já respondido, abre a resposta com **Mudar** e **De onde veio**, que rola até a fala.
- Item recém-anotado acende por 2 s em azul-claro.
- **Ver o entendimento** fica apagado até zerar; a dica diz o que falta.
- Percentual não aparece: a pessoa não corre para fechar número.

**Na conversa**

- Depois de cada resposta, linha cinza: "Anotado: alcance 200 mm. Corrigir". **Corrigir** abre o valor ali mesmo.
- **Não sei:** o analista oferece três saídas em botões: "Me ajude a medir", "Sugira um valor", "Volto nisso depois". O sugerido vem com a base e só vale com o aceite.
- **"Tanto faz"** não vira resposta sozinho: ele sugere e pede o aceite.
- Resposta que muda outra já dada: "Isso muda o que você disse antes: era 200 mm, agora 300 mm. Uso o novo?"
- Pessoa que manda um texto enorme de uma vez: o analista resume em lista o que anotou e pergunta só o que falta.
- Assunto fora do projeto: responde curto e volta à pergunta pendente.

**Fechamento.** Com tudo resolvido, o analista diz: "Não tenho mais dúvidas. Confira se entendi:" e mostra um cartão com o resumo por grupo, as estimativas destacadas, **Está certo** e **Quero corrigir**. "Está certo" fecha a versão do entendimento.

**Estados:** vazio, parcial, com estimativas, com item reaberto depois de fechado, tudo resolvido, e projeto assistido antigo (já tem objetivo e tarefas: o analista propõe preencher pelo que existe e a pessoa confirma).

**6. Interfaces.** Aceitar o entendimento grava também `ObjectiveShort`, `ObjectiveLong`, `ObjectiveScope` e `ObjectiveSuccess`, para as telas atuais e o parecer de viabilidade continuarem valendo.

**7. Procedimento.** Núcleo e testes primeiro; depois o contrato com respostas gravadas; depois o painel; por fim o bloqueio.

**8. Decisões.** Lista de itens guardada pelo programa, e não só na memória da IA: assim "falta algo?" tem resposta certa, e trocar de IA não perde o trabalho. O roteiro não aparece como formulário de preencher.

**9. Proibido.** A IA marcar item como respondido sem fala que sustente. Pular item obrigatório. Criar tarefa, chamar agente ou simular nesta fase. Mostrar 16 perguntas de uma vez.

**10. Riscos.** Virar interrogatório: agrupe por assunto e aproveite o que a pessoa já disse. IA que repete pergunta: mande os itens resolvidos no pedido. Conversa comprida: o levantamento vai inteiro no pedido, e a conversa só o final.

**11. Resultado esperado.** `multiproject_survey.pas`, painel, contrato v2, testes e capturas.

**12. Pronto quando**

- com um item obrigatório aberto, os cinco caminhos de geração recusam com o motivo e o nome do item;
- resposta da IA com trecho que não está na conversa é recusada;
- corrigir um valor atualiza o item, o requisito e a linha da conversa num só desfazer;
- a jornada completa, com IA simulada, vai do vazio ao "Está certo";
- mudar uma resposta depois de fechado reabre o entendimento e avisa.

**13. Parar e perguntar.** Se um item da lista parecer inútil para a maioria dos projetos dele.

**14. Referências.** `../CONVERSA_COMO_CENTRO.md`, `src/integration/multiproject_analyst.pas`.
