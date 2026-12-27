# MA02: a conversa dentro da janela

**1. Contexto.** A conversa atual abre numa janela por cima (`TPJAnalystDialog`), com dois campos de texto simples. Ela vai virar a parte central do programa. MA03 a MA11 colocam conteúdo nesta base: cartões, perguntas, resultados.

**2. Finalidade.** Tornar verdade a frase "a conversa é o centro". É a tarefa que a pessoa mais vai sentir. Se sair desconfortável, o resto não salva.

**3. Requisitos atendidos.** Guia de interface, seções 4, 5, 10 e 11.

**4. Entradas.** MA01 pronta; `TAIChatTranscript` (falas com papel, texto e hora); `multiproject_analyst.pas`.

![Conversa no centro](telas/tela_1_entender.png)

![Conversa ao lado do projeto](telas/tela_5_producao.png)

**5. Especificação**

**a) Componente genérico `TAIChatView`**, na CHATGPT, `pacote/AI Project/aichatview.pas`, desenhado no Canvas como `TAIGanttView`:

- itens: fala da pessoa, fala do assistente, linha de registro, cartão, espera e falha;
- cartão: título, texto, até 6 imagens, tabela pequena, até 4 botões, cor de destaque, estado aberto ou respondido;
- texto com negrito (`**assim**`), quebra automática e seleção para copiar;
- eventos: botão do cartão, "Mudar", imagem clicada, link clicado;
- só desenha o que está visível: 2.000 falas rolam sem atraso.

**b) `TAIStepBar`**, também genérico: a barra de fases.

**c) Na janela**

- Botão **Conversa** no topo da lateral, com um ponto laranja quando espera a pessoa.
- **Centro:** ao clicar em Conversa. **Lado:** ao abrir qualquer etapa ou vista, a conversa vai para o painel direito, que ganha duas abas, **Conversa** e **Propriedades**. O botão ⤢ leva de volta ao centro.
- A mesma conversa nos dois lugares: rolagem, rascunho e espera são os mesmos.
- Projeto assistido abre na Conversa. Projeto manual abre como hoje.
- Largura lembrada por computador, fora do `.mproj`.

**Jornada: primeiro uso**

1. A pessoa clica em Novo e escolhe Assistido.
2. A Conversa abre no centro, com o campo em foco e a primeira fala: "Conte o que você quer construir, do jeito que vier. Eu vou perguntando o que faltar, e nada será produzido antes de você confirmar."
3. Três exemplos clicáveis, que preenchem o campo sem enviar: "Um suporte para…", "Uma máquina que…", "Quero consertar…".
4. Ela escreve e envia.

**Jornada: voltar no outro dia**

1. Abre o projeto. A conversa está no fim, com uma linha separando os dias.
2. A primeira linha nova resume, sem chamar a IA: "Paramos no peso da peça. Faltam 7 itens."
3. A pergunta pendente está destacada.

**Estados**

| Estado | O que aparece |
| --- | --- |
| Vazio | saudação e os três exemplos |
| IA não configurada | a conversa abre; cartão "Para conversar, escolha uma IA" com **Configurar** e uma linha dizendo o que é enviado |
| Primeiro envio | cartão pedindo a permissão de envio, uma vez por projeto, no lugar da janela de hoje |
| Projeto com conversa antiga | falas gravadas pela versão atual aparecem normalmente |
| Muito longa | botão "Mostrar mensagens anteriores" no topo |
| Só leitura (aprovador) | sem campo de texto, com o motivo |

**6. Interfaces.** `FillGantt` e as outras vistas continuam. `ShowStep` e `ShowView` passam a decidir onde a conversa fica. `RefreshAll` não pode mexer na rolagem nem no rascunho.

**7. Procedimento**

1. `TAIChatView` e `TAIStepBar` com um programa de exemplo e teste, fora do MultiProject.
2. Criar `src/app/multiproject_chat.pas` com a ponte entre projeto e componente. **Não** engorde `multiproject_main.pas`.
3. Trocar a janela pela área e apagar `multiproject_analystdlg.pas` quando os testes dela tiverem equivalente.
4. Barra de fases ligada a uma função só, `PJPhase(P)`, no núcleo.

`PJPhase`: Entender, enquanto o levantamento não foi fechado; Documentar, até a confirmação; Aprovar, enquanto espera; Produzir; Pronto, com todas as tarefas concluídas. Antes da MA03, a MA07 e a MA08, as fases que ainda não existem nunca são dadas como feitas.

**8. Decisões.** Componente próprio, e não `TIpHtmlPanel` ou navegador embutido: segue o padrão das vistas do usuário, roda em Windows e Linux e não traz dependência. A conversa tem dois lugares, e não janela solta, para nunca ficar escondida atrás.

**9. Proibido.** Janela que trava. Rolar sozinho enquanto a pessoa lê. Botão que só funciona com o mouse. Mudar algo no modo manual.

**10. Riscos.** Altura de texto muda com a escala do Windows: recalcular ao mudar DPI e largura. Emoji e acento na medição: medir com a fonte real. Copiar texto selecionado entre duas falas.

**11. Resultado esperado.** Dois componentes na CHATGPT com teste e exemplo; `multiproject_chat.pas`; capturas dos seis estados, nos dois lugares, em 1024, 1360 e 150%.

**12. Pronto quando**

- a jornada de primeiro uso é feita sem mouse;
- dá para rolar o Gantt e ler a conversa ao mesmo tempo;
- trocar de etapa cinco vezes mantém o rascunho e a rolagem;
- 2.000 falas: abrir em menos de 1 s, rolar sem falha visível;
- o projeto manual fica idêntico às capturas da MA00.

**13. Parar e perguntar.** Se, a 1024 x 768, a conversa ao lado deixar o Gantt inutilizável.

**14. Referências.** `third_party/chatgpt/AIProject/aiganttview.pas` como modelo de componente, `../LAYOUT.md`.
