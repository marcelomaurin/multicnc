# MA01: entrega (Claude, 27/12/2026)

## O que mudou

- **CHATGPT, `aibackgroundask.pas` / `TAIBackgroundAsk`** (sem LCL): um pedido por vez, andamento, cancelar na hora, resposta atrasada descartada, exceção entregue como falha.
- **`src/app/multiproject_ask.pas`** (nova): `TPJAskSpec` (cópia de tudo que a pergunta usa), `TPJAskWork` (pergunta, confere e pede de novo até 3 vezes), `TPJAskPanel` (a faixa de espera, falha ou resposta pronta) e `TPJAsker` (junta tudo).
- **Os quatro usos da IA** e o botão **Testar** da configuração saíram da linha da janela. Não há mais ampulheta ligada à IA.
- **Quem está digitando não perde o texto:** se as tarefas chegam com a página da tarefa aberta, a faixa diz "As tarefas propostas pela IA chegaram." e espera o clique. O rascunho da viabilidade faz o mesmo. A janela de orientação nunca abre sozinha.
- **Conversa:** a fala entra na hora. A mensagem escrita durante a espera fica, e uma falha ou um cancelamento devolve o texto ao campo.
- **Sem IA configurada:** a faixa explica e oferece Configurar. O resto do programa continua funcionando à mão, e o projeto assistido também anda: a pessoa escreve o objetivo e o parecer.
- **CHATGPT, `aillmproviders.pas`:** quando o servidor recusa, o erro começa com o código (`HTTP 401: ...`). Sem isso não dava para separar chave, limite e servidor. O MultiArm também usa essa unidade: muda só o texto do erro.

## Pronto quando

| Pedido | Medido |
| --- | --- |
| IA demora 10 s, sem atraso acima de 200 ms | maior parada: 99 e 186 ms em duas medições, trocando vistas e etapas |
| Cancelar em até 0,5 s, com o texto de volta | passa |
| Resposta atrasada não aparece no projeto seguinte | passa |
| Cada linha da tabela de erros provocada e fotografada | 7 falhas, com captura |
| Fechar durante a espera encerra o processo | passa, em menos de 3 s |

## Testes (Linux, FPC 3.2.2, Lazarus 3.0)

- CHATGPT `test_aibackgroundask`: `PASS: 21 checks`, sem memória vazada, também com oito cópias rodando juntas.
- `test_multiproject_ask` (novo, contra `fake_llm_server.py`): `PASS: 110 checks`.
- `test_multiproject_i18n`: `PASS: 357 checks`. A faixa cabe em cada falha, nos 11 idiomas.
- Os demais com os mesmos números de antes. `PASS` em todos.

## Não testado, e limites

- Windows e IA real.
- **Cancelar abandona o pedido, não interrompe a rede.** A biblioteca HTTP do Free Pascal não solta uma leitura parada; a linha termina sozinha no tempo limite, sem entregar nada. A linha nunca é morta à força. O provedor pode cobrar por um pedido cancelado.
- Quando a rede falha, a biblioteca tenta mais uma vez. Com o tempo limite padrão de 120 s, a espera total pode chegar a 4 minutos; a faixa avisa aos 45 s e o Cancelar está ali.
- A conversa ainda é uma janela por cima, então o projeto não pode ser mexido enquanto ela está aberta. Isso muda na MA02.
- Um erro 500 não estava na tabela: ganhou "A IA devolveu um erro.".
