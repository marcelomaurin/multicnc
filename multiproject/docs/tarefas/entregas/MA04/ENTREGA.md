# MA04: entrega (Claude, 27/12/2026)

## Feito

- **Cartão de dúvida** na conversa, uma por vez, a mais antiga primeiro, com "E mais N depois desta." e a tarefa ligada (ou o aviso de que foi excluída).
- **Responder** abre o campo; antes de gravar, o cartão mostra "Vou registrar: ... Certo?" com **Registrar** e **Mudar o texto**. Quem aprova é o autor do projeto.
- Respondida, encolhe para uma linha com **Mudar**, que abre outra dúvida ligada à primeira. Nada é apagado.
- **Faixa no topo** com a dúvida mais antiga, sempre à vista.
- **Botão Responder no rodapé**, em qualquer etapa, enquanto o projeto está parado: leva ao cartão certo. As mensagens de bloqueio deixaram de mandar à etapa 1 ou 6, menos a da revisão, que é da MA10.
- **Viabilidade:** ao confirmar o entendimento, a IA avalia sozinha se a permissão de envio já foi dada. Viável, inviável com até 3 alternativas, ou perguntas, quando não dá para saber. Quem aceita é sempre a pessoa. Sem IA, **Eu avalio** grava o parecer dela.
- Parecer de um escopo que mudou deixa de aparecer.

- **Saídas com a consequência:** o analista propõe até 3 respostas por dúvida e o que cada uma muda; viram botões. Escolher propõe, não grava. Ficam no `TAIDecisionLog` (CHATGPT, campo `options`); registro sem saídas é gravado como antes.
- **As janelas saíram do assistido:** `multiproject_feasibilitydlg` foi apagada; a de dúvidas continua só no manual. Os botões das etapas 1 e 6 levam à conversa, e o duplo clique na lista da etapa 6 leva ao ponto dela.

Testes (Linux): `test_multiproject_ui` `PASS: 303`, `test_multiproject_ask` `PASS: 119`, `test_multiproject_i18n` `PASS: 404` com 1.080 textos (eram 437: saíram as três verificações da janela apagada, em cada idioma), console 9 de 9, CHATGPT `test_aidecisionlog` `PASS: 24`.

## Limites

- A evidência não tem campo próprio na conversa: o analista pergunta se foi medido ou é do catálogo, e a pessoa escreve na resposta. **Decisão do usuário:** ela deve ser obrigatória em algum tipo de dúvida?
- Só um cartão de dúvida aparece por vez, então resposta curta não se confunde entre dúvidas.
- O parecer que a IA rascunhou e a pessoa ainda não aceitou vale só na sessão aberta.
- IA real e Windows não testados.
