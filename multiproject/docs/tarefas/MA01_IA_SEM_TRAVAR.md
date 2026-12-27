# MA01: a IA responde sem travar a tela

**1. Contexto.** Toda conversa depende da IA. Hoje `TAIUnifiedLLM.Ask` roda na mesma linha de execução da janela: enquanto a resposta não chega, o programa não redesenha, não rola e não cancela. O tempo limite padrão é de 120 s, e `PJAskChecked` pode pedir até 3 vezes.

**2. Finalidade.** Fluência. Se a janela congela a cada fala, não é conversa. Um programa "Não respondendo" no Windows faz a pessoa fechá-lo e perder o que escreveu.

**3. Requisitos atendidos.** Princípios 2, 6 e 8 do guia.

**4. Entradas.** `TAIUnifiedLLM` (tem `Cancel` e `OnStreamData`), `PJAskChecked` e os quatro usos em `multiproject_main.pas`: `AnalystSend`, `AskFeasibility`, `GenerateAIClick`, `AssistantAIClick`.

**5. Especificação**

Componente genérico na CHATGPT, `pacote/AI Project Core/aibackgroundask.pas`, **sem LCL**:

```
TAIBackgroundAsk
  Start(AWork)          uma tarefa por vez; recusa a segunda com motivo
  Cancel                pede para parar; o resultado que chegar depois é descartado
  Busy, ElapsedMs
  OnDone(Ok, Answer, Reason, Tries)   sempre na linha principal
  OnProgress(Text)                    idem
```

- O trabalho recebe **cópia** de tudo que usa (pedido, configuração). Nunca lê `TPJProject` nem controle de tela na outra linha.
- Conferência da resposta e nova tentativa rodam em segundo plano, com função pura.
- A resposta pertence a um pedido numerado. Se o projeto foi trocado, ou o pedido cancelado, ela é descartada.
- Fechar o programa cancela e espera no máximo 2 s.

**Interface**

| Momento | O que aparece |
| --- | --- |
| 0 a 1 s | a fala da pessoa entra na conversa na hora; três pontos no lugar da resposta |
| 1 a 5 s | uma frase verdadeira: "Lendo a sua resposta" |
| depois de 5 s | a frase, o tempo ("12 s") e **Cancelar** |
| 2ª tentativa | "A resposta veio incompleta. Pedindo de novo." |
| depois de 45 s | "Está demorando mais que o normal. Você pode continuar olhando o projeto." |
| cancelado | os pontos somem, o texto volta ao campo, linha cinza "Envio cancelado" |
| erro | cartão de falha do guia, seção 5 |

Enquanto espera, a pessoa pode rolar, trocar de vista, ler e **digitar a próxima mensagem**; só o envio fica apagado, com a dica "Aguardando a resposta". O que muda o projeto por IA fica apagado; editar à mão continua livre.

Mensagens de erro, pela causa:

| Causa | Texto | Botões |
| --- | --- | --- |
| Sem configuração | "Nenhuma IA configurada ainda." | Configurar |
| Sem rede ou endereço errado | "Não consegui falar com a IA em {endereço}." | Tentar de novo, Conferir a configuração |
| Chave recusada (401, 403) | "A chave da IA foi recusada." | Conferir a chave |
| Limite (429) | "A IA pediu para esperar um pouco." | Tentar de novo |
| Tempo esgotado | "A IA não respondeu em {n} segundos." | Tentar de novo |
| Fora do contrato 3 vezes | "A IA respondeu, mas não de um jeito que eu consiga usar." | Tentar de novo, Ver detalhes |

Todas terminam com "Sua mensagem está guardada." O detalhe técnico fica em Ver detalhes, sem a chave.

**6. Interfaces.** `cthreads` já está no `.lpr`; coloque também nos testes de console no Linux. No console, `OnDone` precisa de `CheckSynchronize`.

**7. Procedimento**

1. Escrever o componente e o teste com um trabalho de mentira (espera, erro, exceção).
2. Conferir no código se `Cancel` do provedor pode ser chamado de outra linha e interrompe a leitura. Se não interromper, o cancelamento abandona o pedido e descarta o resultado; nunca mate a linha à força.
3. Trocar `AnalystSend` primeiro e testar bem. Depois os outros três.
4. Tirar todo `Screen.Cursor := crHourGlass` ligado à IA.

**8. Decisões.** Sem texto aparecendo aos poucos nesta tarefa: a resposta é um JSON conferido antes de mostrar. Descartado `Application.ProcessMessages` durante a espera, que permite reentrada e corrompe o estado.

**9. Proibido.** Tocar em controle fora da linha principal. Aplicar resposta em projeto diferente do que perguntou. Gravar a chave em registro.

**10. Riscos.** Trocar de projeto durante a espera; clicar Enviar duas vezes; fechar a janela no meio; exceção perdida na outra linha (tem de chegar em `OnDone` como falha).

**11. Resultado esperado.** `aibackgroundask.pas` e teste na CHATGPT; MultiProject sem congelamento.

**12. Pronto quando**

- com um servidor simulado que demora 10 s, a janela redesenha e rola, medido por um temporizador que não atrasa mais de 200 ms;
- Cancelar libera o campo em até 0,5 s e o texto volta inteiro;
- resposta atrasada de um projeto fechado não aparece no seguinte;
- cada linha da tabela de erros foi provocada e fotografada;
- fechar durante a espera encerra o processo.

**13. Parar e perguntar.** Se algum provedor não puder rodar fora da linha principal.

**14. Referências.** `third_party/chatgpt/AIUnified/`, `TCHATGPTWorker` em `pacote/AI/chatgpt.pas` (exemplo do próprio usuário), `tests/fake_llm_server.py`.
