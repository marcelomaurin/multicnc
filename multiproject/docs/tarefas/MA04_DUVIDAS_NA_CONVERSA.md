# MA04: dúvidas e viabilidade dentro da conversa

> **Parte 1 enviada em 27/12/2026;** o que falta está na [entrega](entregas/MA04/ENTREGA.md).

**1. Contexto.** O registro de dúvidas (`TAIDecisionLog`), o parecer de viabilidade (`TAIFeasibilityLog`) e o bloqueio funcionam, mas em janelas separadas, nas etapas 1 e 6. Aqui elas viram cartões da conversa.

**2. Finalidade.** A pessoa responde onde está, em vez de procurar a etapa certa.

**3. Requisitos atendidos.** Guia, princípios 1 e 7; `../VIABILIDADE_PRATICA_TRIAGEM_PROJETO.md`; `../PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md`.

**4. Entradas.** MA02 (cartões), MA03 (levantamento), `AddDecision`, `ResolveDecision`, `AddFeasibility`.

**5. Especificação e interface**

**Cartão de dúvida**

```
┃ Pergunta em aberto, sobre a T-0003                         D-0005
┃ Usamos o servo comprado e alargamos as peças, ou trocamos o servo?
┃ Alargar refaz 1 peça. Trocar atrasa até chegar o novo.
┃ [Alargar as peças]  [Trocar o servo]  [Quero falar sobre isso]
```

- Borda laranja enquanto aberta. A pergunta em negrito, a consequência de cada saída logo abaixo.
- Escolher um botão **propõe** a resposta: "Vou registrar: usar o servo comprado e alargar as peças. Certo?" com **Registrar** e **Mudar o texto**. Só então grava.
- **Quem aprovou** é o próprio desenvolvedor, preenchido com o nome do projeto. Se for outra pessoa, ele diz na conversa.
- Resposta digitada também vale. O analista pede evidência só quando ela mudar a decisão ("Você mediu ou é do catálogo?").
- Respondido: encolhe para "✓ D-0005: usar o servo comprado. Ver / Mudar". **Mudar** registra uma dúvida nova ligada à anterior; a resposta antiga nunca é apagada.
- Várias abertas: uma por vez, a que mais trava primeiro, e o aviso "e mais 2 depois desta".

**Nova dúvida, vinda da pessoa.** Ela escreve "não sei se o PETG aguenta". O analista reconhece, pergunta "Quer deixar isso como dúvida em aberto? O projeto fica parado até resolver", e registra com o sim. No manual, a etapa 6 continua como hoje.

**Viabilidade.** O analista avalia quando o levantamento fecha, sem a pessoa pedir.

| Parecer | O que aparece |
| --- | --- |
| Viável | cartão verde: "Dá para fazer." Razões em até 3 linhas, limites e **Aceitar este escopo** |
| Inviável | cartão com o que impede, em linguagem direta, e 1 a 3 alternativas com o que cada uma muda. Sem tom de reprovação. "Nenhuma serve" abre a conversa |
| Indeterminado | não aparece como parecer: vira as perguntas que faltam |

O parecer rascunhado pela IA diz "Avaliação da IA. Confira antes de aceitar". Quem aceita é sempre a pessoa.

**Bloqueio.** Em qualquer lugar do programa, a mensagem deixa de mandar a uma etapa e ganha o botão **Responder**, que leva a conversa até o cartão.

**Estados:** nenhuma dúvida; uma; várias; dúvida de tarefa que foi excluída; parecer que perdeu a validade porque o escopo mudou ("Você mudou o alcance. Vou avaliar de novo.").

**6. Interfaces.** As janelas `multiproject_decisiondlg.pas` e `multiproject_feasibilitydlg.pas` saem do assistido. No manual, dúvidas continuam na etapa 6. A lista da etapa 6 continua para consulta, com clique que leva ao ponto da conversa.

**7. Procedimento.** Cartões ligados ao **ID** da dúvida ou do parecer, e não ao texto: o cartão é desenhado pelo estado atual do registro. Assim desfazer e abrir arquivo mostram sempre o certo.

**8. Decisões.** Confirmar o texto antes de gravar, porque a resposta da dúvida é permanente.

**9. Proibido.** Registrar dúvida ou aceite sem o sim da pessoa. Apagar resposta. Esconder dúvida aberta por rolagem: a mais antiga fica fixa numa faixa fina no topo da conversa.

**10. Riscos.** Interpretar "tá" como resposta a outra pergunta: com mais de um cartão aberto, confirme de qual se trata.

**11. Resultado esperado.** Cartões, testes de tela e capturas de cada estado.

**12. Pronto quando**

- uma dúvida é criada, respondida e liberada sem sair da conversa e sem mouse;
- desfazer depois de responder reabre o cartão;
- cada mensagem de bloqueio tem um botão que leva ao cartão certo;
- os 132 testes de estados continuam passando.

**13. Parar e perguntar.** Se a evidência deve ser obrigatória em algum tipo de dúvida.

**14. Referências.** [tela 5](telas/tela_5_producao.png), `third_party/chatgpt/AIProjectCore/aidecisionlog.pas`.
