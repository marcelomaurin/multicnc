# FW6: analisar a comunicação serial da placa

**1. Contexto.** Observação do usuário em 27/12/2026: vai ser preciso analisar a comunicação serial da placa. Um programa pode compilar, gravar e ainda assim conversar errado com o computador.

**2. Finalidade.** Ver o que a placa e o computador dizem um ao outro, com hora, e saber se está de acordo com o combinado.

**3. Requisitos atendidos.** Pedido de 27/12/2026; regra das portas, no `AGENTS.md`.

**4. Entradas.** FW2 e FW4; `ssc/` (tarefa S1), que é o programa serial do usuário; a serial simulada do MultiPhysics; o exemplo `projects/samples/arduino/02_dimmer_serial`.

**5. Especificação**

**O combinado,** em `<projeto>.serial.json`, saído da ficha ou escrito na tela: velocidade, formato, fim de linha, codificação e uma lista de mensagens. Cada uma tem quem envia, modelo com campos (`T={temp:real} C`), faixa, resposta esperada, prazo e o que a placa faz com mensagem errada.

**A captura:** cada pedaço com sentido, instante em milissegundos e bytes originais. Nada é perdido por ser estranho: byte inválido aparece em hexadecimal.

**A conferência,** por regra e sem IA:

| Verifica | Exemplo do aviso |
| --- | --- |
| Texto ilegível | "Parece velocidade errada. A placa usa 9600 e a captura, 115200" |
| Fim de linha | "Este firmware espera só LF, e está indo CRLF" |
| Resposta ausente ou lenta | "`P` ficou sem resposta por 1 s" |
| Mensagem desconhecida | "`X9` não está no combinado" |
| Valor fora da faixa | "Tensão de 7,2 V; o máximo é 5" |
| Reinício no meio | "A placa reiniciou aos 12,4 s: a mensagem de partida apareceu de novo" |
| Ocupação da linha | "88% da capacidade a 9600. Pode atrasar" |

**Três origens, a mesma tela:** emulação no MultiPhysics, com o firmware de verdade (primeira a fazer, sem risco; ver a [PF7](../../../multiphysics/docs/tarefas/PF7_COMUNICACAO_EMULADA.md)), placa real pelo SSC, e arquivo gravado antes.

**O resultado serve para validar** (decisão do usuário em 27/12/2026). A conferência grava `<projeto>.serial-result.json`: roteiro, SHA-256 da imagem do firmware, origem (emulação ou placa real), mensagens, problemas e cada critério da ficha com "passou", "não passou" ou "não verificado".

- Emulação e placa real são **duas provas diferentes**, e a tela mostra as duas: "Emulação: passou. Placa: ainda não testada".
- Critério marcado na ficha como "conferir na placa" só fica cumprido com a placa real.
- O firmware mudou: o resultado antigo fica vencido, e não some.
- O MultiProject usa esse arquivo como evidência, com a conversa anexada. Não passou: abre uma dúvida.

**Roteiro de teste:** enviar, esperar, conferir. Roda na simulação sozinho; na placa real, só com clique e com cada envio à vista.

**Interface**

- Linha do tempo em conversa: computador à direita, placa à esquerda, hora ao lado, avisos junto da mensagem.
- Alternar entre texto, hexadecimal e **campos** (tabela com nome, valor e situação).
- Topo: "42 mensagens, 1 problema". Clicar leva ao problema.
- Campo numérico vira gráfico no tempo com um clique.
- **Ver no código:** da mensagem ao ponto do programa que a escreve.
- **Montar o combinado a partir desta conversa:** propõe os modelos, e a pessoa confirma cada um.

**Estados:** sem combinado (captura funciona, sem conferência); parado; capturando; pausado, com a captura seguindo; muita coisa (mostra as últimas e guarda todas); porta ocupada, com o nome do programa; cabo solto; arquivo; roteiro rodando; roteiro falhou.

**6. Interfaces.** O leitor do combinado é genérico, sem tela, candidato à biblioteca CHATGPT: **pedir autorização antes**.

**7. Procedimento.** Formato e conferência com teste; captura da simulação; tela; roteiro; placa real pelo SSC, por último.

**8. Decisões.** A IA pode explicar um problema, mas quem acusa é a regra. Quem abre a porta é o SSC, e não dois programas.

**9. Proibido.** Abrir porta ou enviar byte sem clique. Enviar comando desconhecido "para ver o que acontece". Mandar a captura para a IA sem mostrar o que vai.

**10. Riscos.** Abrir a porta reinicia o Arduino. Um comando pode mover equipamento: no roteiro para placa real, mostrar o aviso da FW4. A hora do computador tem alguns milissegundos de erro, e a tela diz isso.

**11. Resultado esperado.** Formato, conferência, tela, roteiro do dimmer e testes.

**12. Pronto quando**

- na simulação, o dimmer aceita `L`, `D`, `0` a `9` e `P`, e o roteiro passa;
- trocar a velocidade para 115200 gera o aviso certo;
- mensagem cortada em pedaços de 1 byte dá o mesmo resultado que inteira;
- uma captura de 100 mil mensagens rola sem travar;
- um resultado gravado com outra imagem aparece como vencido;
- nenhum teste abre porta de verdade.

**13. Parar e perguntar.** Protocolo binário ou de rede industrial: fica para outra ficha.

**14. Referências.** `multiarm/docs/PADRAO_COMANDOS.md`, `projects/samples/arduino/02_dimmer_serial/README.md`.
