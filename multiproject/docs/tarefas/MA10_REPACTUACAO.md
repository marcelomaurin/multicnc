# MA10: repactuação na revisão

> Entregue em 27/12/2026: [entrega](entregas/MA10/ENTREGA.md).

**1. Contexto.** Dúvida no meio da produção: parar, responder, conferir o impacto atividade por atividade, **repactuar**, revisionar e continuar. A conferência já existe (`multiproject_review.pas`): ordem das dependências, três impactos, aprovação e cópia da versão anterior. Falta mudar especificação, prazo, custo e recurso ali dentro.

**2. Finalidade.** Que a revisão termine com um combinado novo completo, e não com uma lista de coisas marcadas para refazer.

**3. Requisitos atendidos.** `../CONVERSA_COMO_CENTRO.md`, "Quando a dúvida aparece no meio da produção".

**4. Entradas.** `TAIReviewLog`, fichas (MA09), cronograma e custos.

![Revisão](telas/tela_4_revisao.png)

**5. Especificação**

**Proposta por atividade:** impacto, motivo, e a mudança campo a campo com antes e depois: especificação, entregas, duração, custo, recurso, dependências. Pode propor atividade nova ou retirar uma.

- As mudanças ficam **num rascunho da revisão**. O projeto só muda ao aprovar a revisão inteira, num passo de desfazer.
- Prazo e custo totais vêm do cronograma recalculado sobre o rascunho, nunca de conta da IA.
- O analista prepara as propostas; a pessoa decide cada uma.
- `items[]` da revisão ganha `changes` e `decision` (`accepted`, `edited`, `refused`).

**Mudança na regra atual:** hoje `PJReviewCheck` aplica o efeito na hora. Passe a aplicar na aprovação, mantendo os testes existentes ou explicando cada expectativa mudada.

**Interface**

- Topo: a dúvida e a resposta, sempre visíveis. É o porquê de tudo.
- **Tabela com uma linha por atividade.** A atual aberta, com a proposta e **Aceitar**, **Mudar…**, **Não concordo**. As feitas, em uma linha. As próximas, apagadas.
- Valor antigo riscado e novo em negrito, lado a lado. Nunca só a cor.
- Aceitar passa para a próxima sozinho. Seta para cima volta.
- **As que não mudam:** o analista agrupa, "4 atividades não mudam: ver por quê", com **Conferi as 4**. Cada uma continua com o próprio registro e o próprio motivo. Elas precisam ser consecutivas na ordem.
- **Não concordo** abre a conversa ao lado, já com o assunto.
- Direita: antes e depois do projeto (término, custo, o que refaz), atualizado a cada aceite, com "Parcial" até o fim.
- Fim: resumo e **Aprovar a revisão B**. Se o projeto exige aprovador e o parâmetro pede, vira **Enviar para aprovação**.

**Jornada:** responder a dúvida → "Isso atinge 3 de 9 atividades. Vamos conferir?" → três decisões → resumo → aprovar → "Continuo de onde parei: o antebraço."

**Estados:** preparando propostas; em andamento; pausada; dúvida nova no meio (recomeça; mostra o que já estava decidido e propõe de novo o que não mudou); terminada; aguardando o aprovador; nada muda em nenhuma (ainda assim passa por todas, e diz isso).

**6. Interfaces.** Ficha atingida é reescrita inteira. Artefato que perde a validade fica guardado, marcado com a revisão.

**7. Procedimento.** Rascunho e cálculo; mudança da regra; tela; propostas da IA; agrupamento.

**8. Decisões.** Passar por todas é regra do usuário. O agrupamento tira o cansaço sem tirar a conferência.

**9. Proibido.** Aceitar tudo num clique. Mostrar só o que piora. Mudar tarefa fora da revisão enquanto ela está aberta.

**10. Riscos.** Cadeia longa de mudanças que muda a duração de tarefa já terminada: o que já aconteceu não muda de data; o retrabalho é tempo novo.

**11. Resultado esperado.** Rascunho, tela, testes e capturas.

**12. Pronto quando**

- o caso do servo (telas 4 e 5) sai com as medidas, os prazos e os custos certos;
- fechar no meio e reabrir continua do mesmo ponto;
- recusar uma proposta mantém o valor antigo e registra o motivo;
- aprovar aplica tudo e um Ctrl+Z desfaz tudo;
- o término mostrado é o mesmo do cronograma depois de aprovar.

**13. Parar e perguntar.** Se uma atividade concluída e paga precisar ser refeita: quem assume o custo é decisão da pessoa.

**14. Referências.** `src/core/multiproject_review.pas`, `src/core/multiproject_schedule.pas`.
