# MultiProject: documentação e aprovação do projeto

**Estado:** regra definida pelo usuário em 27/12/2026, ainda não programada. Modo assistido. Onde [ESPECIFICACAO_PROJETO_REVISAO_PARES.md](ESPECIFICACAO_PROJETO_REVISAO_PARES.md) disser diferente, vale este.

## A regra

1. Ao fechar o escopo, o analista **sempre gera a documentação do projeto**, com todos os detalhes, do jeito que ele vai ser feito.
2. **A aprovação é opcional.** O analista pergunta: **"Este projeto precisa de aprovação?"**
3. Quem desenvolve o projeto **pode não ser quem aprova**. Quando a aprovação está ligada, **nenhuma atividade começa antes de o aprovador aprovar**.

## Dois papéis diferentes

- **Desenvolvedor:** conversa com o analista, responde às perguntas e **confirma** que o entendimento está certo. Essa confirmação existe sempre e não é a aprovação.
- **Aprovador:** decide se o projeto pode começar. Pode ser outra pessoa, ou mais de uma, que não participou da conversa. Por isso a documentação precisa ser entendida por quem nunca a viu.

A mesma pessoa pode ter os dois papéis, se os parâmetros permitirem. O analista e os agentes nunca aprovam.

## A ordem

1. Levantamento completo, sem dúvida nem contradição, e projeto viável.
2. O analista gera a documentação completa.
3. O desenvolvedor lê e confirma.
4. O analista pergunta se precisa de aprovação.
   - **Não precisa:** registra que foi dispensada e por quem. A produção pode começar.
   - **Precisa:** pergunta quem aprova e como. O projeto fica **aguardando aprovação**.
5. O aprovador recebe a documentação e responde: aprova, recusa ou pede mudança, com o motivo.
6. Aprovado, o analista gera as tarefas, documenta cada uma e chama os agentes.

Recusa ou pedido de mudança volta para a conversa com o desenvolvedor. A documentação é refeita numa versão nova e enviada de novo.

Enquanto espera, dá para ler, conversar e corrigir a documentação. Não dá para gerar tarefa, chamar agente nem produzir.

## O que a documentação do projeto contém

Objetivo e uso; funcionamento passo a passo; requisitos numerados com os critérios; especificações com valores, unidades e tolerâncias; referências e imagens confirmadas, com a origem; como será construído, com que materiais, máquinas e programas; etapas previstas; prazo e custo estimados, marcados como estimativa; limites e o que fica de fora; riscos; parecer de viabilidade; decisões tomadas, com o motivo e o que foi descartado; e como conferir que ficou pronto.

Sai do que foi levantado na conversa, sem inventar. Tem número de versão, data e uma impressão digital (SHA-256) do conteúdo. É entregue num formato que o aprovador abre sem ter o MultiProject.

As fichas de cada tarefa são outra coisa ([DOCUMENTACAO_DAS_TAREFAS.md](DOCUMENTACAO_DAS_TAREFAS.md)): vêm depois da aprovação e detalham o que ela já descreve. Se uma ficha precisar mudar o que foi aprovado, isso é mudança do projeto e volta para a aprovação.

## Duas formas de aprovar

**1. O desenvolvedor avisa.** Ele diz ao analista: "o aprovador aprovou o projeto". O analista pergunta o que faltar (quem aprovou, quando, qual versão, por onde) e registra como **aprovação informada pelo desenvolvedor**, com o comprovante, se houver.

**2. O aprovador entra no sistema.** No MultiProject instalado no computador dele, ele se identifica, lê a documentação e aprova, recusa ou comenta. Fica registrada como **aprovação feita pelo aprovador**. Pronta na [MA12](tarefas/entregas/MA12/ENTREGA.md); precisa do PostgreSQL num servidor da rede.

As duas liberam o projeto, se os parâmetros aceitarem as duas. O registro nunca apresenta a primeira como se fosse a segunda.

## Parâmetros do projeto

O analista pergunta e a pessoa pode mudar nas opções do projeto. Toda mudança de parâmetro fica registrada, com autor e data.

| Parâmetro | Opções | Se ninguém disser nada |
| --- | --- | --- |
| Precisa de aprovação | sim ou não | o analista pergunta; não presume |
| Aprovadores | uma ou mais pessoas, com nome e contato | sem lista, ninguém aprova |
| Quantos precisam aprovar | todos, um só ou uma quantidade | todos |
| Formas aceitas | informada pelo desenvolvedor, direto no sistema ou as duas | as duas |
| O desenvolvedor pode ser aprovador | sim ou não | não |
| Mudança do projeto precisa de nova aprovação | sempre, só se mudar escopo, prazo ou custo, ou nunca | sempre |
| Prazo para responder | dias, ou sem prazo | sem prazo; passar do prazo só avisa, nunca aprova |

Desligar a aprovação ou trocar o aprovador com um pedido em andamento cancela o pedido, e isso aparece no histórico.

## A aprovação vale para uma versão

Aprova-se uma versão exata da documentação. Se ela mudar, a aprovação anterior continua no histórico, mas não vale para a nova. Quando uma dúvida na produção leva a repactuar e revisar o projeto, a versão nova volta ao aprovador conforme o parâmetro, mostrando só o que mudou, com o antes e o depois. Até a resposta, a produção fica parada.

## Pronto quando

- Com a aprovação ligada e sem resposta, nenhuma tarefa é gerada e nenhum agente é chamado, por nenhum caminho.
- Com ela dispensada, o projeto começa depois da confirmação do desenvolvedor, e a dispensa fica registrada.
- "O aprovador aprovou" dito na conversa libera o projeto só depois de saber quem e qual versão, e só se essa forma for aceita.
- Quem não está na lista não consegue aprovar.
- Mudar uma medida na documentação aprovada derruba a aprovação daquela versão.
- O histórico mostra quem pediu, quem respondeu, quando, por qual forma, qual versão e o motivo.

## Etapas para programar

| Etapa | O que entregar |
| --- | --- |
| **AP1** | Documentação completa gerada do levantamento, com versão, e a confirmação do desenvolvedor |
| **AP2** | Parâmetros, pergunta sobre a aprovação, espera e aprovação informada pelo desenvolvedor |
| **AP3** | Aprovador entrando no sistema |

A AP3 depende de identificar a pessoa de verdade. O banco PostgreSQL já guarda projetos, mas o programa ainda não tem cadastro nem entrada de usuários; digitar um nome não prova quem é.

## Por onde o aprovador entra (decidido em 27/12/2026)

**O MultiProject é um programa instalado no computador, não uma aplicação web.** O aprovador usa o próprio MultiProject no computador dele, ligado ao mesmo banco PostgreSQL. Não haverá página na internet.

Quem não tem o programa, ou trabalha com o projeto em arquivo, sem banco, recebe a documentação em arquivo; nesse caso vale a aprovação informada pelo desenvolvedor.
