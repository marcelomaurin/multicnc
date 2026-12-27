# MultiProject: primeiro entender, depois produzir

**Execução:** as fichas detalhadas, com telas, estão em [tarefas/README.md](tarefas/README.md) (MA00 a MA12). Valem no lugar das etapas resumidas deste documento.

**Estado:** objetivo principal do modo assistido, definido pelo usuário em 27/12/2026 e corrigido por ele no mesmo dia. Onde outro documento permitir chamar agentes, criar tarefas ou simular antes da definição completa, vale este.

## A regra principal

**O analista não chama ninguém e não faz nada enquanto não estiver tudo definido.**

Primeiro ele conversa até entender muito bem o projeto. Só quando não há nenhuma dúvida sobre **o que** vai ser feito, **como** vai funcionar e **quais** são as especificações, ele chama os outros agentes, gera as tarefas, documenta cada uma e começa a produção.

## O que o usuário quer

Uma conversa fluente com o MultiProject, usando os agentes para resolver problemas, gerar ideias, perceber o que passou e corrigir, **até ter o produto pronto**. O programa é prático, sem personagem nem enredo de ficção.

## Fase 1: entender (só conversa)

O analista fala com a pessoa e com mais ninguém. Ele levanta:

- **O que é:** para que serve, quem usa, onde, o que já existe parecido.
- **Funcionamento:** o que acontece do começo ao fim do uso, passo a passo, inclusive quando dá errado.
- **Requisitos e especificações:** medidas, cargas, velocidade, energia, materiais, precisão, segurança, quantidade, prazo e custo.
- **Limites:** o que fica de fora, e as máquinas e os recursos que a pessoa tem.
- **Pronto quando:** como se vai conferir que ficou certo.

**Ele mostra o que entendeu, para validar.** Apresenta imagens, exemplos e referências e pergunta se é aquilo. Cada uma traz a origem e avisa se é só ilustração. A pessoa confirma, recusa ou pede mudança. Confirmar uma imagem confirma a ideia, não as medidas que aparecem nela. O que foi confirmado fica guardado no projeto, ligado ao requisito.

Ele também dá ideias, aponta o que não combina e diz quando algo não é viável, sempre conversando. Não inventa: o que não sabe, pergunta.

**Nesta fase são proibidos:** chamar os agentes dos outros programas, simular, desenhar peça ou placa, gerar tarefa, cronograma ou G-code.

## Passagem: tudo definido

O analista apresenta o entendimento completo: o que será feito, como funciona, as especificações, as referências confirmadas e como conferir. A fase 2 só começa quando, ao mesmo tempo:

1. não há dúvida aberta nem item do levantamento sem resposta (o que não se aplica fica marcado assim, com o motivo);
2. não há contradição entre requisitos, referências e limites;
3. o projeto foi considerado viável;
4. a documentação completa do projeto foi gerada e o desenvolvedor confirmou que está certa;
5. **se o projeto precisa de aprovação, o aprovador aprovou** essa versão. O analista pergunta se precisa, quem aprova e como; o aprovador pode não ser quem está desenvolvendo. Regra completa em [APROVACAO_DO_PROJETO.md](APROVACAO_DO_PROJETO.md).

O analista nunca passa sozinho para a fase 2, nem com pressa, nem com "depois a gente vê". Se falta algo, ele diz o que falta.

## Fase 2: produzir

1. **Gera as tarefas** a partir do que foi aprovado, com dependências.
2. **Documenta cada tarefa com o máximo de detalhe**, no padrão de [DOCUMENTACAO_DAS_TAREFAS.md](DOCUMENTACAO_DAS_TAREFAS.md). Documentação rasa gera trabalho raso: a tarefa só vai para o agente com a ficha completa.
3. **Chama os agentes:** MultiCAD, MakePCB, MultiAssembly, MultiPhysics e os de fabricação, cada um na sua tarefa.
4. **Acompanha na conversa:** traz os resultados, explica o que passou e o que falhou, propõe a correção e segue, até o produto pronto.

### Quando a dúvida aparece no meio da produção

É normal: no levantamento não havia dúvida nenhuma, e ela só aparece na hora de fazer um artefato. O caminho é sempre este:

1. **Parar e voltar para o projeto.** Quem está fazendo o artefato (a pessoa ou o agente) não decide sozinho nem segue com um palpite. A dúvida sobe para o analista, ligada à tarefa e ao artefato onde surgiu, e a produção para.
   **O MultiProject responde primeiro, se já souber.** Exemplo: o MultiCAD não entendeu um ponto da especificação da peça e devolve a pergunta.
   - **Se a resposta já está no projeto aprovado** (requisito, decisão, conversa ou referência), ele responde ao agente, dizendo de onde tirou, corrige a ficha que não estava clara e o trabalho segue. Não muda o projeto, então não há revisão. Fica registrado.
   - **Se não está,** ele pergunta ao desenvolvedor e segue os passos abaixo.
   - Ele nunca deduz nem escolhe o que parece mais provável. Na incerteza, pergunta. Duas respostas do projeto que não combinam também são dúvida.
2. **Levantar a dúvida.** O analista conversa com o desenvolvedor até a resposta ficar clara e aprovada, com o motivo registrado.
3. **Verificar o impacto, atividade por atividade.** Desde a primeira, inclusive as concluídas: não muda nada, precisa de ajuste ou o resultado não vale mais.
4. **Repactuar as atividades atingidas.** O analista propõe, para cada uma, o que muda na especificação, no resultado esperado, no prazo, no custo, no recurso e nas dependências. A pessoa aceita, recusa ou ajusta. Pode ser uma, várias ou todas; pode surgir atividade nova ou sair alguma.
5. **Revisionar o projeto.** Sobe a revisão, a versão anterior fica guardada e o novo combinado é aprovado, com o antes e o depois de prazo e custo.
6. **Continuar** de onde parou. Só é refeito o que perdeu a validade.

Se aparecer outra dúvida durante a verificação, ela é resolvida primeiro e a verificação recomeça.

## Exemplo

> **Pessoa:** Quero um braço que pegue uma peça e coloque numa caixa.
> **Analista:** Que peça é? Tamanho e peso, e de onde até onde ela vai?
> **Pessoa:** Uma tampinha, coisa de 5 gramas. Uns 20 centímetros.
> **Analista:** Achei três tipos de braço que fazem isso (mostra as imagens). Qual chega mais perto do que você imagina?
> **Pessoa:** O segundo, mas sem o motor aparecendo.
> **Analista:** Certo, motores escondidos. E se ele não conseguir pegar a tampinha: tenta de novo, para ou avisa?

A conversa continua até não restar pergunta. Só então vêm as tarefas, o desenho e a simulação.

## Regras que continuam valendo

- Máquina, laser e impressora só se movem com ação explícita no programa da máquina, nunca por mensagem da conversa.
- Todo número vem de um cálculo feito ou de um dado informado. Estimativa é chamada de estimativa.
- As telas servem para ver e conferir. Dúvidas, viabilidade, revisão e aprovações aparecem dentro da conversa.
- O modo manual continua como está.

## O que já existe e o que falta

| Parte | Situação |
| --- | --- |
| Conversa que ajuda a escrever o objetivo | Pronta, primeira versão |
| Dúvidas, bloqueio, viabilidade, revisão em cascata, cópia da versão anterior | Prontas, ainda em telas separadas |
| Dúvida na produção: parar, responder, conferir atividade por atividade, subir a revisão e continuar | Pronto, com a dúvida registrada à mão no MultiProject |
| Repactuar cada atividade (especificação, prazo, custo, recurso) dentro da revisão, com o antes e o depois | Pronto (MA10), sem ensaio com IA real |
| Agente levantar a dúvida enquanto faz o artefato, com o MultiProject respondendo o que já sabe | Pronto no MultiProject (MA11), testado com um agente de mentira; falta o lado do MultiCAD (CAD6) |
| Documentação completa do projeto e aprovação por outra pessoa | Falta |
| **Diferença a corrigir:** hoje, com a viabilidade aceita e sem dúvida aberta, já dá para gerar tarefas, mesmo sem o levantamento completo | A corrigir na CV1 |

## Etapas

| Etapa | O que entregar | Pronto quando |
| --- | --- | --- |
| **CV1** Levantamento completo | Roteiro do levantamento guardado no projeto (o que é, funcionamento, especificações, limites, conferência); o analista sabe o que falta e pergunta; entendimento apresentado e aprovado; nada é gerado antes disso | Com um item sem resposta, tarefas e agentes ficam bloqueados e o analista diz o que falta |
| **CV2** Imagens, exemplos e referências | O analista apresenta referências com origem; a pessoa confirma, recusa ou pede mudança; as confirmadas ficam ligadas ao requisito | Uma referência recusada não aparece no entendimento aprovado |
| **CV3** Contradições | Conferência entre requisitos, referências e limites antes da aprovação | Duas medidas que não cabem juntas impedem a aprovação e são explicadas |
| **CV3b** Repactuação | Na revisão, a atividade atingida recebe proposta de nova especificação, prazo, custo e recurso; a aprovação mostra o antes e o depois | Uma dúvida que muda o prazo de uma atividade muda o cronograma só depois do aceite, e tudo fica na revisão |
| **AP1 e AP2** Documentação e aprovação | Ver [APROVACAO_DO_PROJETO.md](APROVACAO_DO_PROJETO.md) | Com a aprovação ligada e sem resposta, nada começa |
| **CV4** Tarefas geradas e documentadas | Plano criado do entendimento aprovado, cada tarefa ligada aos requisitos dela e com a ficha detalhada de [DOCUMENTACAO_DAS_TAREFAS.md](DOCUMENTACAO_DAS_TAREFAS.md) | Todo requisito tem tarefa; ficha rasa é recusada com a lista do que falta |
| **CV5** Primeiro agente | Uma tarefa executada por um agente de verdade, com o resultado na conversa; o agente devolve a dúvida e para em vez de supor; o MultiProject responde se já souber, senão pergunta | O resultado da conversa é o mesmo da tela do programa; uma dúvida no artefato para o projeto e chega à conversa |
| **CV6** Os outros agentes e a fabricação preparada | Um por vez | O arquivo chega ao MultiCNC, e quem inicia é a pessoa |
