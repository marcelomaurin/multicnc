# MA11: primeiro agente, MultiCAD

> Lado do MultiProject entregue em 27/12/2026: [entrega](entregas/MA11/ENTREGA.md). O lado do MultiCAD é a ficha [CAD6](../../../multicad/docs/tarefas/CAD6_AGENTE_DO_MULTIPROJECT.md).

**1. Contexto.** Até aqui o MultiProject conversa e documenta. Agora um programa executa uma ficha de verdade. O MultiCAD foi o exemplo dado pelo usuário e já tem criação de peça por IA, documento paramétrico e leitura da tarefa.

**2. Finalidade.** Provar o ciclo inteiro com um agente antes de levar aos outros dez.

**3. Requisitos atendidos.** `../CONVERSA_COMO_CENTRO.md`, fase 2; `multicad/docs/AGENTE_INTEGRACAO_MULTIPROJECT.md`; `../ARQUITETURA_AGENTES_ESPECIALIZADOS.md`, seções 3 e 5.

**4. Entradas.** Ficha liberada (MA09); `SuiteTaskBrief`, `multisuite_taskresult.pas`; `TCadDocument` do MultiCAD.

**5. Especificação**

**Mensagens entre os programas:** unidade nova e comum em `src/shared/multisuite_agentmsg.pas`, com arquivos na pasta da tarefa, como o `.result.json` de hoje. Gravação num arquivo temporário e troca de nome, para nunca ler pela metade.

| Mensagem | De | Conteúdo mínimo |
| --- | --- | --- |
| `task_request` | MultiProject | ficha, versão, revisão, identificador |
| `status` | agente | o que está fazendo, passo de quantos |
| `question` | agente | pergunta, parte da ficha, por que trava, opções com a consequência |
| `answer` | MultiProject | resposta, origem (registro ou desenvolvedor), ficha corrigida |
| `task_result` | agente | arquivos com SHA-256, medidas conferidas, o que ficou diferente |
| `cancel` | MultiProject | motivo |

Toda mensagem tem identificador, tarefa, revisão e versão do formato. Repetida não executa duas vezes. De revisão antiga é recusada.

**A pergunta do agente**

1. O MultiProject procura nos registros: requisito, decisão, ficha, documento, referência.
2. **Achou com certeza:** responde, cita a origem, completa a ficha e avisa na conversa numa linha.
3. **Não achou, ou achou duas coisas diferentes:** cartão para o desenvolvedor (MA04) e projeto parado. A resposta abre a revisão (MA10).
4. A IA pode procurar, mas a resposta automática exige um registro citado que o programa confere. Sem isso, pergunta.

**No MultiCAD:** operações reais por uma lista tipada (criar esboço, cota, extrusão, corte, furo, filete, material, salvar, exportar), com conferência dos parâmetros, num passo de desfazer cada. Operação que não existe responde "indisponível". No fim, ele mede a peça e compara com a ficha.

**Interface no MultiProject**

- Cartão ao começar: "O MultiCAD começou o antebraço (T-0003)." Atualiza no lugar, sem encher a conversa: "Passo 4 de 7: furos do servo".
- **Resposta automática:** linha discreta com etiqueta "MultiCAD, T-0003", a pergunta, a resposta e a origem. **Corrigir** transforma em dúvida.
- **Pergunta para a pessoa:** cartão laranja da tela 5.
- **Resultado:** cartão com a imagem da peça, a tabela "pedido e medido" e **Aceitar**, **Pedir ajuste…**, **Abrir no MultiCAD**. Medida fora aparece primeiro, em vermelho e por escrito.
- Vários trabalhos ao mesmo tempo: uma linha por tarefa num quadro "Trabalhando agora", e não falas misturadas.
- **Parar** sempre à vista. Diz o que se perde: "O MultiCAD está no passo 4. O que ele fez até agora fica guardado."

**Interface no MultiCAD**

- Faixa no topo: "Fazendo a T-0003 para o MultiProject, passo 4 de 7. **Parar** / **Ver a ficha**".
- A pessoa vê a peça nascer, operação por operação, na árvore. Pode assistir, mas editar pausa o agente, com aviso.
- Aberto sem tarefa, o MultiCAD não muda em nada.

**Estados:** programa fechado (oferece abrir); não instalado; versão antiga sem agente; trabalhando; esperando resposta; parado pela pessoa; caiu no meio ("O MultiCAD fechou no passo 4. **Continuar** ou **Recomeçar**"); terminou diferente da ficha; terminou certo.

**6. Interfaces.** Só o MultiCAD. As mensagens têm de servir aos outros sem mudança.

**7. Procedimento.** Mensagens com um agente de mentira em linha de comando; busca da resposta; MultiCAD com uma peça simples (placa com quatro furos); depois a peça do exemplo.

**8. Decisões.** Arquivos em vez de rede: já é assim na suíte, funciona sem instalar nada e pode ser lido num problema.

**9. Proibido.** Agente falar com agente sem passar pelo MultiProject. Agente mudar a ficha. Dizer que fez o que não fez. Mexer em máquina.

**10. Riscos.** Os dois programas gravando ao mesmo tempo; antivírus segurando arquivo no Windows (tentar de novo por alguns segundos); pasta de rede lenta; relógios diferentes (use número de ordem, e não hora).

**11. Resultado esperado.** `multisuite_agentmsg.pas`, busca com origem, agente do MultiCAD, agente de mentira para teste e capturas nos dois programas.

**12. Pronto quando**

- a placa de quatro furos é feita, medida e aceita sem tocar no MultiCAD;
- pergunta com resposta no projeto é respondida sozinha, com a origem certa;
- pergunta sem resposta para tudo e chega à pessoa em até 3 s;
- fechar o MultiCAD no meio é percebido e dá para continuar;
- mensagem de revisão antiga é recusada.

**13. Parar e perguntar.** Se uma operação necessária não existir no MultiCAD.

**14. Referências.** `multicad/docs/ARCHITECTURE.md`, `src/shared/multisuite_taskresult.pas`, [tela 5](telas/tela_5_producao.png).
