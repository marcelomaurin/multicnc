# MA03: entrega (Claude, 27/12/2026)

## O que mudou

- **CHATGPT, `aisurvey.pas` / `TAISurvey`:** itens, a fala que sustenta cada resposta e requisitos numerados. Confirmar exige tudo resolvido; mudar reabre; ID de requisito nunca volta.
- **`src/core/multiproject_survey.pas`:** os 22 assuntos da ficha, em cinco grupos. Os 14 de sempre só saem com a fala da pessoa. Nas 8 especificações, o analista pode dizer que não se aplica, com o motivo, e isso aparece no resumo.
- **Contrato `MultiProject.AIAnalyst` v2.** Resposta com trecho que não está em nenhuma fala da pessoa é recusada inteira, com o motivo. O v1 continua lido.
- **Bloqueio:** `DecisionLock` inclui o levantamento e diz o nome do assunto que falta. Projeto manual não muda, nem o arquivo dele.
- **Na conversa:** "Anotado: ... Corrigir", troca de resposta que pergunta antes, valor sugerido que só vale com o aceite, três saídas para quem não sabe, resumo com **Está certo** e **Quero corrigir**.
- **Painel "O que já sabemos"** à direita, com a conversa no centro: contagem, ponto de cor, resposta em uma linha e o recém-anotado aceso por 2 s. Clicar abre o assunto, com **Mudar** e **De onde veio**, ou **Perguntar ao analista** e **Escrever a resposta**.
- **Sem IA também anda:** a pessoa escreve cada resposta pelo painel.
- "Está certo" escreve objetivo, descrição, escopo e critérios. O título que a pessoa já tinha escrito fica.

## Pronto quando

| Pedido | Medido |
| --- | --- |
| Os caminhos de geração recusam com o motivo e o nome do item | regras e avanço de tarefa testados com o nome do item; IA, aceite e ferramenta usam o mesmo `DecisionLock` |
| Trecho que não está na conversa é recusado | passa, sem mudar o projeto |
| Corrigir atualiza item, requisito e linha num desfazer | passa |
| Jornada completa com IA simulada, até "Está certo" | passa, no núcleo e na tela |
| Mudar depois de fechado reabre e avisa | passa |

## Testes (Linux)

CHATGPT `test_aisurvey` `PASS: 29`; `test_multiproject_states` `PASS: 178` (eram 132); `test_multiproject_ui` `PASS: 274`, também a 150%; `test_multiproject_ask` `PASS: 119`; `test_multiproject_i18n` sem falhas, 1.078 textos em 11 idiomas. Demais com os mesmos números.

## Limites e decisões

- IA real e Windows não testados. A qualidade das perguntas depende do modelo escolhido.
- Projeto assistido antigo fica parado até a pessoa confirmar o entendimento; o analista pode aproveitar o objetivo já escrito como fala dela.
- Troca e valor sugerido que esperam o sim valem só na sessão aberta; o assunto continua sem resposta e o analista pergunta de novo.
- Dúvida para o usuário, da seção 13: algum dos 22 assuntos parece inútil para a maioria dos seus projetos?
