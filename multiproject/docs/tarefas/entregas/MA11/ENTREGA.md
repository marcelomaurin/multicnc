# MA11: entrega do lado do MultiProject (Claude, 27/12/2026)

**O ciclo está pronto no MultiProject. O MultiCAD ainda não faz a peça sozinho:** essa parte é da ficha [CAD6](../../../../../multicad/docs/tarefas/CAD6_AGENTE_DO_MULTIPROJECT.md), da IA que cuida dele. O critério "a placa é feita, medida e aceita sem tocar no MultiCAD" só fecha com ela.

## Feito

- **Mensagens entre os programas** (`src/shared/multisuite_agentmsg.pas`), por arquivos na pasta da peça. Repetida não executa duas vezes, de revisão antiga é recusada. Regras em [MENSAGENS_ENTRE_PROGRAMAS.md](../../../../../docs/MENSAGENS_ENTRE_PROGRAMAS.md). Servem aos outros programas sem mudança.
- **Pedir ao MultiCAD** aparece na conversa quando a ficha está liberada. Se o MultiCAD instalado ainda não tem o agente, a conversa diz isso e oferece abrir.
- **Um cartão por trabalho**, que muda no lugar: "Passo 4 de 7". Dois ou mais viram o quadro "Trabalhando agora".
- **Pergunta com resposta no projeto:** respondida sozinha, com a origem, e a ficha é completada. **Corrigir** transforma em dúvida.
- **Pergunta sem resposta, ou com duas respostas diferentes:** o projeto para, a pergunta chega no cartão laranja, e a resposta passa pela revisão antes de voltar ao programa.
- **Resultado:** imagem, tabela de pedido e medido, **Aceitar**, **Pedir ajuste…**, **Abrir no MultiCAD**. O que está fora aparece primeiro, por escrito. Aceitar diferente do pedido exige um motivo, que fica no projeto.
- **Arquivo mudado depois de pronto** não pode ser aceito.
- **Parar** diz antes o que fica guardado. Programa fechado no meio: **Continuar** ou **Recomeçar**.
- Aceitar passa só os critérios que uma medida comprova. O que depende da peça na mão, como "os parafusos entram", continua pendente.

Testes no Linux: `agentmsg` 68 e `agents` 96 (novos), `ui` 537, `i18n` 1834 com 1.801 textos, `ask` 192, `aiconfig` 136, `rules_ui` 34, `toolctx` 7, `refs` 41, console 19 de 19. Para Win64, no Wine: `ui` 537, `agentmsg` 68 e `agents` 96. No Linux, também um ensaio com o agente de mentira como **outro programa**, aberto pelo MultiProject: `test_multiproject_ui --agente-real`.

![Pedir](120_pedir.png)
![Andamento](121_andamento.png)
![Resposta que já estava no projeto](122_resposta_do_projeto.png)
![Pergunta para a pessoa](123_pergunta.png)
![Pronta](124_pronta.png)
![Fora do pedido](125_fora_do_pedido.png)
![Vários ao mesmo tempo](126_varios.png)

A imagem da placa nas capturas foi desenhada pelo teste.

## Diferente da ficha

- A IA não procura respostas nos registros. A busca é só por regra: nome da medida, tarefa e valor. Na dúvida, pergunta.
- O cartão de começo já oferece **Fazer eu mesmo**, que abre o MultiCAD como sempre.

## Limites

- As medidas do agente de mentira são copiadas da ficha. Só o MultiCAD real vai medir.
- "Salvar como" em outra pasta com um trabalho andando perde a ligação com ele; a peça fica na pasta antiga.
- Sem sinal por 15 s, o programa é dado como fechado. Se voltar, o cartão volta sozinho.
- Os textos nos outros idiomas foram feitos por IA e não foram revistos por falantes.
- Não testado: o Windows da máquina do usuário, pasta de rede e antivírus.
