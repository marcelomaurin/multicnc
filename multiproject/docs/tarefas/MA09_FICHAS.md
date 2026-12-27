# MA09: tarefas com fichas detalhadas

> Entregue em 27/12/2026: [entrega](entregas/MA09/ENTREGA.md).

**1. Contexto.** Começo da fase Produzir. Hoje `PJAIPlanPrompt` pede todas as tarefas numa resposta só, com "descricao" e "criterio" de modelo. O usuário foi claro: **documentação pouco desenvolvida gera trabalho raso; seja extremamente detalhista.**

**2. Finalidade.** Que um agente faça a tarefa certa só lendo a ficha.

**3. Requisitos atendidos.** `../DOCUMENTACAO_DAS_TAREFAS.md`, inteiro. Leia antes: as 14 partes e o que não pode faltar por tipo estão lá e não se repetem aqui.

**4. Entradas.** Documentação confirmada e, se exigida, aprovada.

![Ficha](telas/tela_3_ficha.png)

**5. Especificação**

**Três passos separados**

1. **Lista:** a IA propõe só nomes, tipo, processo, dependências e os requisitos de cada tarefa. O programa confere que todo requisito tem tarefa e que não há ciclo.
2. **Ficha:** uma tarefa por pedido, com o documento, os requisitos dela, as referências e as fichas vizinhas já prontas. Ordem das dependências.
3. **Conferência:** a automática e uma segunda leitura da IA, com outro pedido: "Você vai executar isto. O que ainda precisaria perguntar?" As perguntas voltam para o passo 2.

**No `.mproj`:** `sheet` em cada tarefa, com as 14 partes. Cada valor tem `value`, `unit`, `tolerance`, `source`. As partes que já têm campo (`tech_spec`, `func_spec`) continuam nele; `sheet` aponta para eles, sem duplicar.

**Conferência automática:** partes vazias; valor sem unidade ou origem; requisito inexistente; critério sem número nem jeito de medir; palavras vagas; entrada que não existe; medida diferente da ficha vizinha. A lista de palavras vagas fica num arquivo, e cada caso aceito com motivo não volta a reclamar.

**`.task.json` v2:** a ficha inteira mais o contexto do produto. O leitor atual das ferramentas exige v1 em alguns pontos: grave os campos novos **junto** dos atuais e mantenha `schema_version: 1` até as ferramentas serem ajustadas. Confira os leitores em `src/shared/multisuite_task*.pas` antes de decidir.

**Interface**

**Lista de tarefas proposta:** cartão com a contagem e as etapas, e **Ver a lista**. Na vista de tarefas, cada uma mostra a ferramenta, os requisitos e a situação da ficha. A pessoa pode juntar, dividir ou tirar pela conversa antes de as fichas começarem.

**Escrita:** rodapé "Escrevendo a ficha do antebraço, 3 de 9" e **Pausar**. As prontas já podem ser lidas. A pessoa segue usando o programa.

**Ficha** (tela 3):

- Centro: a ficha como documento de leitura, com tabelas de medidas. Nada de 14 campos vazios.
- Direita: as 14 partes com ponto de cor. Clicar rola até ela.
- **O que falta aparece no lugar exato,** com a palavra vaga sublinhada e uma sugestão pronta: **Usar a sugestão** ou **Responder na conversa**.
- **Liberar para o agente** acende só com tudo certo. A dica diz o que falta.
- **Liberar todas as prontas,** na lista, para não obrigar a abrir uma por uma.

A pessoa **não precisa ler todas as fichas.** O cartão final resume: "9 fichas prontas. Três decisões minhas para você conferir:", só com o que foi escolha do analista.

**Estados:** lista proposta; escrevendo; pausada; pronta; falta algo; falhou; liberada; desatualizada pela revisão; tarefa criada à mão, sem ficha ("**Escrever a ficha**").

**6. Interfaces.** Ficha que muda algo aprovado não é gravada: vira dúvida. Tarefas criadas por regra (fabricação depois da peça) também recebem ficha.

**7. Procedimento.** Modelo e conferência com fichas escritas à mão; depois a lista; depois a escrita; por último a segunda leitura e o `.task.json`.

**8. Decisões.** Uma por vez custa mais tempo e uso de IA; é proposital. O cartão inicial diz quantas serão.

**9. Proibido.** Ficha copiada da vizinha com o nome trocado. Preencher parte com "não se aplica" sem motivo. Aceitar por tamanho de texto.

**10. Riscos.** Conferência chata demais: ela aponta no máximo os três pontos mais importantes por ficha de cada vez. Modelo pequeno que não dá conta: dizer "Esta IA não está conseguindo detalhar" e sugerir trocar.

**11. Resultado esperado.** Três passos, tela, `.task.json`, ficha em Word e as fichas do exemplo do motor DC refeitas nesse padrão.

**12. Pronto quando**

- a ficha rasa de `../DOCUMENTACAO_DAS_TAREFAS.md` é recusada com a lista do que falta, e a detalhada passa;
- toda tarefa cita requisito e todo requisito tem tarefa;
- duas fichas vizinhas com medida diferente são apontadas;
- pausar e continuar no dia seguinte retoma da ficha certa;
- as ferramentas atuais abrem a tarefa sem mudança.

**13. Parar e perguntar.** Se a segunda leitura e a pessoa discordarem sobre uma ficha.

**14. Referências.** `src/integration/multiproject_ai_contract.pas`, `src/integration/multiproject_taskctx.pas`.
