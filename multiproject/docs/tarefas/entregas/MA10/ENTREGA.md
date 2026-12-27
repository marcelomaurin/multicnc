# MA10: entrega (Claude, 27/12/2026)

## Feito

- **A revisão abre no centro.** Em cima, a dúvida e a resposta, sempre à vista. Embaixo, uma linha por atividade: valor antigo riscado, novo em negrito, com impacto, prazo e custo. Aceitar passa para a próxima; seta para cima volta.
- **Uma atividade por vez:** Aceitar, Mudar… ou Não concordo. As seguidas que não mudam podem ser conferidas juntas, com o motivo de cada uma na tela e o registro de cada uma no projeto.
- **Rascunho.** Nada muda até **Aprovar a revisão**. Um Ctrl+Z desfaz tudo. Término e custo saem do cronograma recalculado, e são os mesmos depois de aprovar.
- **O que pode mudar:** especificação, entrega, critério, duração, custo, recursos, dependências, descrição. Também atividade nova e atividade que sai.
- **Pronta e paga que precisa ser refeita:** o programa pergunta quem paga, "o projeto" ou "outra pessoa". Enter não escolhe por ninguém.
- **Não concordo** pede o motivo ao lado. Com IA, dá para refazer a proposta só daquela; sem IA, mudar ou deixar como está hoje.
- **A IA propõe todas num pedido só**, depois que a pessoa autoriza. O programa recusa resposta com atividade faltando, valor antigo errado, prazo que não se lê, ciclo ou opinião sobre quem paga.
- **Sem IA** tudo funciona escrevendo.
- **Dúvida nova no meio:** recomeça da primeira e mostra o que já estava decidido, para confirmar.
- **Com a revisão aberta, tarefa não muda por fora** (tabela, rede, quadro, equipe e página da tarefa).
- **Arquivo que perdeu a validade** é guardado com a revisão no nome e não volta a valer sozinho.
- **Se há aprovador**, o botão vira **Enviar para aprovação**, e a produção espera.

Testes (Linux): `test_multiproject_repact` 97 (novo), `test_multiproject_states` 192, `test_multiproject_ui` 509, `test_multiproject_ask` 192 com IA simulada, `test_multiproject_i18n` 1834 com 1.730 textos, `rules_ui` 34, `toolctx` 7, `refs` 41, `aiconfig` 136, console 16 de 16. CHATGPT: `test_aireviewcycle` 30. Compilados para Win64 e rodados no Wine: `ui`, `repact` e `states`, com os mesmos números.

O caso do servo (telas 4 e 5): 9 atividades, 3 atingidas, término de 15/01 para 16/01, custo de R$ 312 para R$ 321.

![Cartão na conversa](100_cartao.png)
![Quem paga para refazer](101_quem_paga.png)
![Mudar](102_mudar.png)
![As que não mudam](103_juntas.png)
![Tudo conferido](104_aprovar.png)

## Expectativas de teste mudadas

Em `test_multiproject_states`, três conferências olhavam o projeto logo depois de marcar o impacto. Agora olham o rascunho, porque a ficha manda aplicar só na aprovação. Em `test_multiproject_ui`, conferir e aprovar deixaram de ser janelas da etapa 6 e são feitos no painel.

## Diferente da ficha

- O texto do grupo mostra os motivos direto, sem "ver por quê" para abrir.
- As janelas antigas "Conferir tarefa" e "Aprovar revisão" saíram; os botões da etapa 6 abrem o painel.
- Sem proposta, a pessoa pode escrever "Não muda, porque…" em vez de esperar a IA.

## Limites

- **IA real não testada.** Só com a IA simulada.
- "Outra pessoa paga" tira do projeto o custo fixo novo da atividade. Horas e material a mais dos recursos continuam somando.
- Mudar recurso, calendário ou preço na etapa 4 continua possível durante a revisão, e o antes e depois acompanha.
- Uma dúvida nova sobe a letra outra vez: uma revisão B interrompida é seguida pela C.
- Os textos nos outros idiomas foram feitos por IA e não foram revistos por falantes.
- Não testado: o Windows da máquina do usuário.
