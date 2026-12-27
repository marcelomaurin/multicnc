# MA06: entrega (Claude, 27/12/2026)

## Feito

- **Registro `conflicts` no `.mproj`** (`TAIConflictLog`, CHATGPT): `CF-01`, os lados com o texto de quando foi achado, a conta ou o motivo, estado, saída escolhida e quem decidiu. Só é gravado quando há algum; projeto antigo abre igual.
- **Contas do programa, sem IA** (`multiproject_conflicts.pas`, `aiquantity.pas`): mesma grandeza com valores incompatíveis, o que não cabe dentro, soma que passa do limite, unidade de outro tipo, peça maior que a máquina, prazo vencido e quantidade que não cabe no prazo do calendário. Tudo na mesma base: 300 mm e 30 cm são iguais.
- **Na dúvida, pergunta.** Largura do gabinete contra um conjunto sem dizer o lado, furos de medidas diferentes, máquina e tempo viram "Isto é um problema?", e não travam.
- **Cartão na conversa,** um por vez, o que trava primeiro: os dois lados com a origem, a conta inteira ("300 mm de espaço, menos 380 mm do que vai dentro: faltam 80 mm"), cada saída com o que ela muda, **Quero pensar em outra saída** e **Não é problema, porque…**.
- **Resolver** muda o requisito escolhido e a resposta de onde ele saiu, num passo de desfazer. **Descartar** pede o motivo e só volta se os itens mudarem.
- **Confere sozinho** quando uma resposta, um requisito ou uma referência muda, e no fechamento. Durante o levantamento o cartão espera a pausa, a não ser que mexa com a pergunta da vez.
- **Leitura da IA** (contrato `MultiProject.AICongruence` v1): uma vez por conjunto, com tudo respondido e a permissão já dada. Cita os IDs; um ID que não existe recusa a resposta. Só pergunta: trava apenas com **É um problema**. Se falhar, uma linha avisa e o projeto segue.
- O que trava entra em `DecisionLock` e impede **Está certo**. Sem nada: "Conferi 26 itens entre si: nada em conflito".
- Projeto manual não muda.

Testes (Linux): `test_multiproject_conflicts` `PASS: 88` (novo, no console), `test_multiproject_ui` 349, `test_multiproject_i18n` 415 com 1.186 textos, `test_multiproject_ask` 145 com IA simulada, `test_multiproject_refs` 41, `test_multiproject_aiconfig` 136, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, console 10 de 10. CHATGPT: `test_aiconflictlog` 138, `test_aisurvey` 29.

![Contradição](70_conta.png)
![Suspeita da IA](73_suspeita_da_ia.png)

## Limites

- As contas leem número com unidade em texto **em português**. Em outro idioma, ou sem unidade, quem percebe é a leitura da IA.
- Imagem não entra em conta. Endereço entra só depois de confirmado, com o que a pessoa escreveu; ele não é mudado por aqui.
- Uma contradição sem saída pronta (sugerida pela IA, prazo) oferece **Corrigir a resposta**.
- O motivo fica gravado no idioma em que foi achado.
- Nenhuma regra usa norma técnica.
- Não testado: IA real, Windows e uma pessoa usando.
