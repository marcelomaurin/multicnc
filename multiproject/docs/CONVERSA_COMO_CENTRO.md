# MultiProject: a conversa é o centro

**Estado:** objetivo principal do modo assistido, definido pelo usuário em 27/12/2026. Só a primeira conversa, sobre o objetivo, está pronta; o resto está por fazer.

## O que o usuário quer

Conversar com o MultiProject e, na conversa, usar os agentes para resolver problemas, gerar ideias, ter percepções novas e corrigir, **até ter o produto pronto**. O que importa é a fluência: pensar junto, e não preencher telas.

A inspiração é a cena de um engenheiro que resolve um problema conversando com o computador e simulando cada hipótese. É só referência: o programa é prático, sem personagem, nome ou enredo de ficção.

## Papel do MultiProject

Ele é o parceiro de engenharia do usuário. Conhece o projeto inteiro (objetivo, tarefas, peças, decisões, revisões e resultados), sustenta a conversa do começo ao fim e chama os outros programas quando precisa. O MultiPhysics é onde as hipóteses são testadas antes de ir para a máquina.

## O ciclo da conversa

1. A pessoa conta o problema ou a ideia, do jeito que vier.
2. O MultiProject responde com o que entendeu, uma hipótese ou alternativas, e a razão.
3. Quando dá para testar, ele propõe o teste e o executa no programa certo.
4. O resultado volta **para a conversa**, explicado: o que passou, o que falhou, onde e por quê.
5. Os dois corrigem e repetem, até resolver.
6. O que foi decidido fica registrado no projeto, com o motivo.

## Exemplo

> **Pessoa:** O braço não está conseguindo levantar a peça.
> **MultiProject:** Pode ser falta de torque no ombro. Com o braço esticado é o pior caso. Me falta o peso da peça. Você tem?
> **Pessoa:** 80 gramas.
> **MultiProject:** Simulei o movimento. O ombro passa do limite com o braço esticado; com o cotovelo dobrado, não passa. Duas saídas: mudar o trajeto ou encurtar o braço. A primeira não custa nada. Quer que eu simule o trajeto novo?

Os valores e o resultado do exemplo são ilustrativos. No programa, todo número vem de um cálculo feito ou de um dado informado.

## O que muda em relação ao que existe

- As telas deixam de ser o caminho e passam a servir para ver e conferir.
- Dúvidas, viabilidade, revisão e tarefas continuam valendo, mas surgem **dentro da conversa**: o MultiProject percebe a dúvida, pergunta, registra a resposta e segue, sem mandar a pessoa a outra etapa.
- A conversa fica aberta ao lado do projeto, e não numa janela que trava o resto.
- A pessoa pode interromper, mudar de assunto e voltar; o que ficou em aberto não se perde.

## Regras

- **O que muda o projeto depende do sim da pessoa**, e esse sim pode ser dado na própria conversa. Consultar e simular numa cópia não precisa de aprovação.
- **Máquina, laser e impressora só se movem com ação explícita** no programa da máquina. Nunca por mensagem da conversa.
- **Nada é inventado.** Se um programa não sabe fazer o que foi pedido, o MultiProject diz. Resultado estimado é chamado de estimativa.
- **Erro aparece na conversa**, com o que falhou e uma saída.
- O modo manual continua como está.
- Onde outro documento descrever a mesma etapa como formulário, este vale para a experiência; as regras de registro e bloqueio continuam.

## Etapas

| Etapa | O que entregar | Pronto quando |
| --- | --- | --- |
| **CV1** Conversa sobre o projeto todo | Painel ao lado do projeto; o MultiProject enxerga tarefas, decisões, revisões e resultados; ações propostas (criar tarefa, registrar resposta, mudar medida) aceitas na conversa | Um problema é discutido, decidido e registrado sem sair da conversa, e tudo se desfaz com Ctrl+Z |
| **CV2** Primeira simulação de verdade | Um tipo de teste do MultiPhysics chamado pela conversa, numa cópia, com o resultado explicado e ligado à tarefa | O número da conversa é o mesmo da tela do MultiPhysics; dado que falta vira pergunta |
| **CV3** Hipóteses comparadas | Duas ou mais alternativas simuladas e comparadas | A pessoa escolhe uma e a decisão fica registrada com os resultados |
| **CV4** Peças e montagem | MultiCAD e MultiAssembly chamados pela conversa | Uma medida muda na conversa, a peça é refeita e a simulação repetida |
| **CV5** Fabricação preparada | G-code gerado e conferido pelos programas de fabricação | O arquivo chega ao MultiCNC, e quem inicia é a pessoa |

## A decidir com o usuário

- Qual teste do MultiPhysics entra primeiro na CV2.
- Se a conversa também será por voz.
