# Guia de interface e experiência de uso

Vale para todas as tarefas MA. Complementa [../LAYOUT.md](../LAYOUT.md); no modo assistido, onde houver diferença, vale este.

## 1. A experiência em uma frase

**A pessoa conversa e vê o projeto ficar pronto. Ela nunca precisa saber em qual tela mexer.**

## 2. Princípios, em ordem de importância

1. **A conversa conduz.** Todo passo do modo assistido pode ser feito respondendo na conversa. Nenhuma ação exige sair dela.
2. **Sempre dá para saber três coisas em dois segundos:** em que fase está, o que o programa está fazendo ou esperando, e o que a pessoa pode fazer agora.
3. **Uma pergunta de cada vez.** No máximo duas, e só se forem do mesmo assunto.
4. **Mostrar é melhor que descrever.** Imagem, tabela curta ou antes e depois, em vez de parágrafo.
5. **Nada acontece escondido.** O que o programa entendeu, registrou ou mudou aparece, com caminho para corrigir.
6. **Nada se perde.** Texto digitado, resposta, imagem e decisão sobrevivem a erro, a fechar e a desfazer.
7. **Bloqueio explica.** Diz o motivo, o que falta e tem o botão que leva até lá.
8. **A tela nunca trava.** Espera longa mostra o que está acontecendo e pode ser cancelada.
9. **O programa não finge.** Estimativa é chamada de estimativa, desenho ilustrativo é chamado de ilustrativo, e o que não sabe fazer ele diz.

## 3. O que está errado hoje e não pode voltar

Observado no programa em 27/12/2026:

| Problema | O que a pessoa sente | Corrigido em |
| --- | --- | --- |
| Botões cortados na lateral: "Gera...", "Recu...", "Decompor c..." | Não sabe o que o botão faz | MA00 |
| Textos sem acento misturados com textos com acento | Parece inacabado | MA00 |
| A chamada à IA roda na mesma linha da tela (`Screen.Cursor := crHourGlass`) | O programa congela até 2 minutos | MA01 |
| Conversa numa janela que trava o projeto | Não consegue consultar o que está discutindo | MA02 |
| Dúvida, viabilidade e revisão em formulários, em etapas diferentes | Vira burocracia | MA04, MA10 |
| "Viabilidade" e "Analista" no fim de um painel que rola | Ninguém acha | MA02 |
| Mensagem no rodapé que manda "ir à etapa 6" | A pessoa vira despachante do programa | MA04 |

## 4. A janela no modo assistido

![Fase Entender](telas/tela_1_entender.png)

| Área | Medida (100%) | Conteúdo |
| --- | --- | --- |
| Cabeçalho | 72 px | Nome do projeto, revisão, modo, situação (`TSuiteHeader`, já existe) |
| **Barra de fases** | 46 px | Entender, Documentar, Aprovar, Produzir, Pronto. Só no assistido |
| Lateral | 214 px | **Conversa** em primeiro lugar, depois as sete etapas, depois os arquivos |
| Centro | o resto, mínimo 470 px | Conversa, documento, ficha, revisão ou a vista escolhida |
| Painel direito | 336 px | O apoio da fase: o que já sabemos, aprovação, ficha, antes e depois. Quando o centro é outra coisa, a **conversa** vem para cá |
| Rodapé | 66 px | Uma frase: o que está acontecendo ou o que está sendo esperado, com um ponto de cor |

**No modo manual** não aparecem a barra de fases nem o botão Conversa. No lugar dele fica **Criar com a IA**, que começa um projeto assistido com um clique: em 27/12/2026 o usuário procurou essa entrada e não achou. O resto da janela é o de hoje.

**Janela estreita** (menos de 1200 px): o painel direito vira uma aba que abre por cima do centro e fecha com Esc. A conversa nunca fica com menos de 336 px de largura.

### Barra de fases

- Círculo com número e nome. Feita: verde com ✓. Atual: azul, nome em negrito. Futura: contorno cinza, texto apagado.
- Clicar numa fase feita mostra o resultado dela (o entendimento, a documentação, a aprovação). Clicar numa futura mostra, numa caixa pequena, o que falta para chegar lá. Nunca pula fase.
- Se a aprovação foi dispensada, a fase 3 aparece com um traço e, ao passar o mouse, "Aprovação dispensada por Marcelo em 27/12".
- Se uma dúvida parou a produção, a fase continua em Produzir, com o círculo laranja. Não volta de fase: a pessoa não pode achar que perdeu o trabalho.

## 5. A conversa

| Elemento | Como é |
| --- | --- |
| Fala da pessoa | à direita, fundo `clSuitePrimary`, texto branco |
| Fala do analista | à esquerda, fundo branco com borda; largura máxima de 620 px |
| Trecho importante | a pergunta em negrito, para achar sem ler tudo |
| Aviso de agente | etiqueta com o programa e a tarefa: "MultiCAD, T-0003" |
| **Cartão** | caixa com conteúdo e botões, dentro da conversa. Escolha, imagem, antes e depois, aprovação |
| Cartão já respondido | encolhe para uma linha com a resposta e "Mudar". Continua no lugar dele |
| Registro automático | linha pequena e cinza: "Anotado: alcance 200 mm. Corrigir" |
| Esperando a IA | três pontos e uma frase verdadeira ("Lendo a sua resposta"), com o tempo depois de 5 s e **Cancelar** |
| Falha | cartão com borda vermelha, a causa em palavras simples, **Tentar de novo** e o texto da pessoa de volta no campo |

**Rolagem:** a conversa desce sozinha só se a pessoa já estava no fim. Se ela estiver lendo mais acima, aparece "Nova mensagem ↓". O início de cada resposta do analista fica visível, e não o fim.

**Campo de texto:** Enter envia, Shift+Enter pula linha, cresce até 6 linhas. O rascunho é guardado ao trocar de tela. Foco no campo ao abrir a conversa e depois de cada resposta.

**Atalhos de resposta:** acima do campo, até quatro botões que dependem da pergunta. Sempre que houver pergunta, um deles é **Não sei**.

**Escrever sempre vale.** Todo cartão com botões também aceita a resposta digitada ("o segundo", "pode ser", "não, prefiro o outro"). Se a interpretação não for certa, o analista confirma antes de registrar.

## 6. Como o analista fala

- Português simples, frases curtas, tratando por "você". Termo técnico só com a explicação junto na primeira vez.
- Começa pelo que entendeu, depois pergunta. A pergunta vem por último.
- Explica por que pergunta, quando não é óbvio: "Pergunto o peso porque ele decide o motor".
- Quando a pessoa não sabe, oferece: um jeito fácil de medir, um valor de referência marcado como estimativa, ou deixar para o fim.
- Não elogia, não enrola, não pede desculpa a cada passo, não usa ponto de exclamação para animar.
- Não fala de si como programa: nada de "contrato JSON", "tokens", "modelo" ou "prompt".

| Em vez de | Escrever |
| --- | --- |
| "Operação inválida: DecisionLock ativo." | "O projeto está parado por uma pergunta sem resposta: qual servo usar? **Responder**" |
| "Deseja realmente prosseguir?" | "Cancelar o pedido de aprovação? Carla ainda não respondeu. **Cancelar o pedido** / **Manter**" |
| "Falha do provedor de IA: 401" | "A chave da IA foi recusada. Sua mensagem está guardada. **Conferir a chave** / **Tentar de novo**" |
| "Processando..." | "Escrevendo a ficha do antebraço, 3 de 9" |
| "Sucesso!" | "Documentação versão 3 gerada." |
| "Preencha todos os campos." | "Falta dizer quem aprova." |

Botão diz a ação que faz ("Usar a sugestão"), nunca "OK", "Sim" ou "Confirmar" sozinho. Título e botão só com a primeira letra maiúscula.

## 7. Estados que toda tela precisa ter

Cada ficha lista os seus. No mínimo: **vazio** (com o que fazer para começar), **carregando**, **normal**, **muito conteúdo**, **erro**, **bloqueado** (com o motivo e o caminho), **pronto** e **só leitura**.

## 8. Aparência

- Só os controles e cores da suíte: `TSuiteButton`, `TSuiteHeader`, `TSuiteBadge`, `TSuiteSectionTitle`, `clSuite*`, ícones `sik*` (`multisuite/src/core`). Nada de `TButton` cru em tela nova.
- Um só botão cheio (`sbsSolid`) por área: a ação principal. As outras são contorno ou suave. Vermelho só para ação que apaga.
- Espaços de 8 em 8: 8 dentro do grupo, 16 entre grupos, 24 na borda.
- Texto de 10 pt; título de área 12 pt negrito; auxiliar em `clSuiteMuted`. Nunca menor que 9 pt.
- **Cor nunca é a única informação.** Sempre junto de ícone ou palavra. Verde: resolvido. Laranja: espera a pessoa. Vermelho: falhou ou precisa refazer. Azul: em andamento. Cinza: ainda não começou.
- Animação só nos três pontos da espera. Nada pisca.

## 9. Acesso

- Tudo alcançável pelo teclado, na ordem de leitura. O foco é visível.
- Contraste mínimo de 4,5 para 1 no texto.
- Área de clique de no mínimo 34 px de altura.
- Escala do Windows de 100% a 200% sem texto cortado. Largura de botão calculada pelo texto, e não fixa.
- Os textos passam pela tradução da suíte (`SuiteTr`). O MultiProject ainda não tem tabela de idiomas: escreva os textos em constantes, num arquivo só por tela, para a tabela vir depois.

## 10. Teclado

| Tecla | Faz |
| --- | --- |
| Ctrl+J | Vai para a conversa, de qualquer lugar |
| Enter / Shift+Enter | Envia / pula linha |
| Esc | Fecha o painel aberto por cima; cancela a espera da IA. Nunca apaga texto |
| Ctrl+Z / Ctrl+Y | Desfaz e refaz, também o que foi feito pela conversa |
| 1 a 4, com o foco num cartão | Escolhe a opção |
| F6 | Alterna entre centro, painel direito e lateral |

Os atalhos atuais (Ctrl+N, O, S, Insert, F5, F9 e os outros) continuam.

## 11. Janelas por cima

Só para duas coisas: escolher arquivo e confirmar o que não tem desfazer. O resto é cartão ou painel. Janela aberta por cima não pode ser a única forma de ver uma informação.

## 12. Conferência final de cada tela

- [ ] Alguém que nunca viu o programa sabe o que fazer olhando 5 segundos?
- [ ] Existe um só botão principal?
- [ ] O que acontece se a IA cair agora? O texto digitado continua lá?
- [ ] Dá para fazer tudo sem o mouse?
- [ ] Algum texto está cortado a 150%?
- [ ] O bloqueio diz o motivo e leva até a solução?
- [ ] Ctrl+Z desfaz o que a pessoa acabou de fazer, num passo só?
- [ ] O modo manual continua igual?
