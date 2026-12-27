# MA04: entrega, parte 1 (Claude, 27/12/2026)

## Feito

- **Cartão de dúvida** na conversa, uma por vez, a mais antiga primeiro, com "E mais N depois desta." e a tarefa ligada (ou o aviso de que foi excluída).
- **Responder** abre o campo; antes de gravar, o cartão mostra "Vou registrar: ... Certo?" com **Registrar** e **Mudar o texto**. Quem aprova é o autor do projeto.
- Respondida, encolhe para uma linha com **Mudar**, que abre outra dúvida ligada à primeira. Nada é apagado.
- **Faixa no topo** com a dúvida mais antiga, sempre à vista.
- **Botão Responder no rodapé**, em qualquer etapa, enquanto o projeto está parado: leva ao cartão certo. As mensagens de bloqueio deixaram de mandar à etapa 1 ou 6, menos a da revisão, que é da MA10.
- **Viabilidade:** ao confirmar o entendimento, a IA avalia sozinha se a permissão de envio já foi dada. Viável, inviável com até 3 alternativas, ou perguntas, quando não dá para saber. Quem aceita é sempre a pessoa. Sem IA, **Eu avalio** grava o parecer dela.
- Parecer de um escopo que mudou deixa de aparecer.

Testes (Linux): `test_multiproject_ui` `PASS: 294`, `test_multiproject_i18n` `PASS: 437` com 1.105 textos, `test_multiproject_ask` `PASS: 119`, console 9 de 9 (estados com 178).

## Falta (parte 2)

- Consequência de cada saída e um botão por saída: precisa de opções gravadas no `TAIDecisionLog` (CHATGPT) e no contrato do analista. Hoje a pessoa digita a resposta.
- Tirar do assistido as janelas `multiproject_decisiondlg` e `multiproject_feasibilitydlg`; hoje continuam nas etapas 6 e 1, como segundo caminho.
- Clique na lista da etapa 6 levando ao ponto da conversa.
- O analista pedir evidência ("Você mediu ou é do catálogo?") e confirmar de qual cartão a pessoa fala.
- Decisão do usuário: a evidência deve ser obrigatória em algum tipo de dúvida?

Não testado: IA real, Windows.
