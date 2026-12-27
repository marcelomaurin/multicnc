# MultiProject: como documentar cada tarefa

**Estado:** regra definida pelo usuário em 27/12/2026; o programa ainda não a cumpre (ver "Situação de hoje"). Vale no modo assistido, na fase de produção de [CONVERSA_COMO_CENTRO.md](CONVERSA_COMO_CENTRO.md). No modo manual, serve de sugestão.

## A regra

**A documentação da tarefa é extremamente detalhada.** Instrução pouco desenvolvida gera trabalho raso: o agente completa o que falta com palpite, ou entrega o mínimo.

A medida é esta: **quem nunca viu a conversa consegue executar a tarefa certa, e outra pessoa consegue conferir, só lendo a ficha.** Se for preciso perguntar algo que já se sabia, a ficha está incompleta.

Detalhe não é texto comprido. É dizer o valor, a unidade, o motivo, o limite e o que fazer quando der errado. Repetir o óbvio ou encher de frases genéricas é o mesmo erro com mais palavras.

## O que toda ficha tem

| # | Parte | O que escrever |
| --- | --- | --- |
| 1 | **Contexto** | O que é o produto, onde esta tarefa entra nele, o que vem antes e o que depende dela |
| 2 | **Finalidade** | Para que serve o resultado e o que acontece com o produto se ele sair errado |
| 3 | **Requisitos atendidos** | Os IDs e o texto dos requisitos aprovados que esta tarefa cumpre |
| 4 | **Entradas** | Cada arquivo, medida ou decisão recebida, de qual tarefa veio e em qual versão |
| 5 | **Especificação** | Todos os valores, com unidade, tolerância e origem (requisito, cálculo, catálogo ou decisão) |
| 6 | **Interfaces** | O que encaixa, liga ou conversa com outra parte: medidas, folgas, furos, conectores, sinais |
| 7 | **Procedimento** | Os passos na ordem, com as operações da ferramenta e o motivo das escolhas que não são óbvias |
| 8 | **Decisões e alternativas** | O que já foi decidido e por quê, e o que foi descartado, para não voltar atrás sem querer |
| 9 | **Restrições e proibições** | O que não pode ser feito, mudado ou suposto |
| 10 | **Riscos e erros comuns** | O que costuma dar errado nesta tarefa, como perceber e como evitar |
| 11 | **Resultado esperado** | Cada arquivo, com nome, formato, pasta e o que precisa conter |
| 12 | **Critérios de aceite** | Mensuráveis: o valor, a tolerância, como medir e com o quê |
| 13 | **Quando parar e perguntar** | As situações em que o agente devolve a dúvida ao analista em vez de escolher |
| 14 | **Referências** | Imagens, desenhos, catálogos e trechos da conversa que valem para a tarefa, com a origem |

Parte que não se aplica fica escrita como "não se aplica", com o motivo. Nunca em branco.

## O que não pode faltar em cada tipo

| Tipo | Além das partes comuns |
| --- | --- |
| Peça (MultiCAD) | forma descrita face a face, espessuras, furos e roscas com posição, raios, tolerâncias, material, processo de fabricação, orientação de impressão ou fixação, massa máxima |
| Placa (MakePCB) | alimentação, corrente por trilha, lista de componentes com valor e encapsulamento, pinagem com a fonte, conectores, tamanho e furos da placa, isolação, calor |
| Montagem (MultiAssembly) | ordem de montagem, vínculos entre peças, folgas, parafusos e torque, movimento permitido, acesso da ferramenta |
| Validação (MultiPhysics) | o que se quer provar, cenário, cargas ao longo do tempo, condições, material, limites por grandeza, precisão pedida e o que a simulação não cobre |
| Impressão 3D | impressora, bico, material, temperaturas, camadas, preenchimento, suportes, orientação e o motivo dela |
| Router, laser e torno | máquina, material e espessura, fixação, zero, ferramenta, avanço, rotação ou potência, passes, ordem dos cortes, cuidados de segurança |
| Fabricação de placa | camadas, furos por broca, isolação, alinhamento entre as faces, teste elétrico depois |
| Compra | especificação exata, quantidade, equivalentes aceitos, prazo e o que conferir ao receber |

## Raso e detalhado

**Raso, não aceito:**

> Modelar a carcaça do motor. Material PETG. Deve ser resistente.

**Detalhado (trecho; valores ilustrativos):**

> **Contexto.** A carcaça segura os dois ímãs e o mancal traseiro do motor DC didático de 12 V. A tampa (T-0004) e o eixo (T-0003) encaixam nela; a montagem (T-0006) depende das três.
>
> **Especificação.** Diâmetro externo 60 mm, com ±0,3 mm (cabe no suporte de aula, requisito RQ-04). Parede de 3 mm, para não deformar com a força dos ímãs. Alojamento do rolamento 608: furo de 22 mm, com folga de 0,10 a 0,15 mm, porque o PETG impresso fecha o furo.
>
> **Procedimento.** Desenhar por revolução, para mudar o diâmetro numa medida só. Fazer os rebaixos dos ímãs depois do corpo, com as medidas nomeadas.
>
> **Aceite.** O rolamento entra com a mão e não cai quando a peça é virada. Paquímetro no diâmetro externo, em três pontos.
>
> **Parar e perguntar.** Se o ímã comprado tiver medida diferente de 25 x 10 x 5 mm.

## Como o analista escreve

1. Parte do entendimento aprovado e dos requisitos, nunca de um título.
2. Escreve **uma tarefa por vez**, com a ficha inteira, em vez de todas de uma vez em poucas linhas.
3. Relê como se fosse o agente que vai executar e procura o que ainda precisaria perguntar.
4. Confere com as tarefas vizinhas: a saída de uma é a entrada da outra, com as mesmas medidas e versões.
5. O que não sabe vira dúvida. Ficha com dúvida não é entregue a ninguém.

Tarefa difícil de detalhar costuma ser grande demais: dividir em subtarefas, cada uma com a própria ficha.

## Conferência antes de entregar ao agente

A tarefa só é liberada quando:

- as 14 partes estão preenchidas ou marcadas como "não se aplica" com motivo;
- todo valor numérico tem unidade e origem;
- cada requisito citado existe e está aprovado;
- cada critério de aceite pode ser medido;
- não há palavra vaga sem número: "resistente", "leve", "rápido", "adequado", "se necessário", "etc.";
- as entradas existem e estão na versão certa.

O programa confere o que é possível conferir sozinho e diz o que falta. O conteúdo é conferido por outra leitura da IA, diferente da que escreveu, e a pessoa aprova.

Tamanho do texto não é critério: uma ficha longa e vaga é recusada.

## Quando algo muda

Na repactuação, a ficha inteira é reescrita para a revisão nova, e não remendada com uma observação no fim. A anterior fica guardada. O resultado devolvido pelo agente entra na ficha: o que foi feito, o que foi medido e o que ficou diferente do previsto.

## Situação de hoje (lido no código)

- O pedido à IA (`PJAIPlanPrompt`) cria todas as tarefas numa resposta só e dá como modelo "descricao" e "criterio", sem exigir detalhe. É a origem do trabalho raso.
- O arquivo entregue às ferramentas (`PJTaskContext`, `.task.json`) leva nome, descrições, especificação, critérios e referências. Não leva o contexto do produto, os requisitos, as interfaces, o procedimento, as proibições nem quando parar e perguntar.
- A tarefa já tem onde guardar descrição longa, especificação com valor e unidade e critérios com evidência. As demais partes precisam de campo próprio.

## O que entregar (etapa CV4)

1. Campos para as 14 partes, gravados no `.mproj`; projeto antigo continua abrindo.
2. Escrita de uma tarefa por vez, com o entendimento aprovado e as tarefas vizinhas no pedido.
3. Conferência automática e segunda leitura, com a lista do que falta.
4. Ficha completa no `.task.json`, em versão nova do formato, sem quebrar as ferramentas que leem a atual.
5. Ficha legível em documento, para uma pessoa ler e aprovar.

**Pronto quando:** uma tarefa rasa é recusada com a lista do que falta, e um agente executa a tarefa detalhada sem perguntar nada que já se soubesse.
