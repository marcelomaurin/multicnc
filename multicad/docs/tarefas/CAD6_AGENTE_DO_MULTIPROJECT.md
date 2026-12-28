# CAD6: o MultiCAD faz a peça pedida pelo MultiProject

> **Entregue em 28/12/2026**, sem ensaio com IA real. O que ficou diferente desta ficha: [ENTREGA.md](entregas/CAD6/ENTREGA.md).

**1. Contexto.** O lado do MultiProject está pronto (MA11, [entrega](../../../multiproject/docs/tarefas/entregas/MA11/ENTREGA.md)): ele pede, acompanha, responde, confere e aceita. Foi testado com um programa de mentira. Falta o MultiCAD responder. Enquanto isso, o MultiProject diz "O MultiCAD instalado ainda não trabalha sozinho" e oferece só abrir.

**2. Finalidade.** Provar o ciclo inteiro com uma peça de verdade, medida de verdade.

**3. Requisitos atendidos.** [MA11](../../../multiproject/docs/tarefas/MA11_PRIMEIRO_AGENTE.md), partes "No MultiCAD" e "Interface no MultiCAD"; `../AGENTE_INTEGRACAO_MULTIPROJECT.md`.

**4. Entradas.** `docs/MENSAGENS_ENTRE_PROGRAMAS.md` (**leia inteiro**); `src/shared/multisuite_agentmsg.pas`; `multiproject/tests/multiproject_fake_agent.pas`, agente completo em 170 linhas; `multicad_modelscript.pas`, que já cria operações normais da árvore com nome, declaração e ajuda; `multicad_measure.pas`; `SuiteTaskBrief`; a IA já configurada no MultiCAD.

**5. Especificação**

**Operações.** Unidade nova `src/features/multicad_agentops.pas`, sem tela: uma lista tipada em JSON, com o nome da operação e os parâmetros. Reaproveite as rotinas do `multicad_modelscript`; não escreva outra geometria.

| Operação | Parâmetros conferidos antes de executar |
| --- | --- |
| criar esboço | plano ou face que existe |
| retângulo, círculo, linha, arco | números finitos, tamanho maior que zero, contorno fechado no fim |
| cota | entidade que existe, valor maior que zero |
| extrusão e corte | esboço fechado, profundidade maior que zero |
| furo | face, posição dentro dela, diâmetro maior que zero, passante ou fundo |
| filete e chanfro | arestas que existem, raio que cabe |
| material | nome que está na tabela |
| salvar, exportar | só dentro da pasta do artefato |

- Cada operação é **um passo de desfazer** e aparece na árvore com o nome da ficha.
- Parâmetro inválido: não executa e diz qual e por quê.
- Operação fora da lista: responde "indisponível". Nunca troca por outra parecida em silêncio.

**Do pedido à peça**

1. Ao abrir com `--task`, criar a caixa e ler com `Next`. Sem pedido, abrir como hoje.
2. A IA recebe a ficha e a lista de operações, e devolve a lista preenchida. O programa confere tudo antes da primeira operação. Vale a permissão de envio que o MultiCAD já pede.
3. Medida que não está na ficha vira `question`, com `subject`, e o agente para. A IA não pode preencher por conta própria: todo número da lista cita a linha da ficha de onde veio, ou diz a conta. Sem isso, o programa recusa a lista.
4. Uma operação por vez, com `status` e `Beat`.
5. No fim, reconstruir, **medir a peça pronta**, salvar, exportar uma imagem PNG e mandar `task_result`. Medida que o programa não sabe tirar fica de fora da lista, e o MultiProject escreve "não medido". Nunca copiar o valor pedido.
6. Pedido com `adjust`: a pessoa quer uma mudança; parta da peça atual.
7. Reaberto no meio: o que já foi feito está nas suas mensagens (`Mine`) e no `.mcad`. Continue do passo seguinte.

**Interface**

- Faixa no topo: "Fazendo a T-0003 para o MultiProject, passo 4 de 7." com **Parar** e **Ver a ficha**. Textos nos 11 idiomas.
- A peça nasce na vista e na árvore, operação por operação.
- A pessoa editou: o agente pausa, e a faixa vira "Pausado, porque você mudou a peça." com **Continuar daqui** e **Assumir a peça**.
- Esperando resposta: "Esperando uma resposta no MultiProject", com a pergunta escrita.
- Fechar com trabalho andando: salva, manda `Beat(True)` e fecha, sem pergunta a mais.
- Sem tarefa, nada muda: nem faixa, nem espaço reservado.

**Estados:** sem pedido; preparando a lista; trabalhando; esperando resposta; pausado por edição; parado pela pessoa, aqui ou no MultiProject (`cancel`); sem IA configurada (`status` "Falta configurar a IA no MultiCAD" e botão **Configurar** na faixa); operação falhou (mostra qual, manda `question` com as saídas); terminado.

**6. Interfaces.** Só as mensagens. O formato não muda sem combinar no `AGENTS.md` (D7). O MultiProject reconhece o agente ao encontrar a unidade dentro do executável, então **só inclua `multisuite_agentmsg` no programa quando o ciclo funcionar**.

**7. Procedimento.** Operações com teste de console; caixa e estados com um pedido gravado à mão; faixa; IA simulada; placa com quatro furos (a ficha está em `multiproject/tests/multiproject_agent_sample.pas`); IA real, se houver.

**8. Decisões.** Lista tipada, e não um script livre da IA: cada passo pode ser conferido, mostrado e desfeito.

**9. Proibido.** Mudar a ficha. Dizer que fez ou mediu o que não fez. Falar com outro programa que não seja o MultiProject. Mandar peça para máquina. Mudar `src/shared/` sem aviso.

**10. Riscos.** Reconstrução longa sem `Beat` parece queda: o limite é 15 s. Antivírus segurando arquivo no Windows: a caixa já tenta de novo. Aresta que muda de nome depois de uma operação: use a referência da árvore, e não um índice decorado.

**11. Resultado esperado.** `multicad_agentops.pas`, teste de console, faixa, capturas de cada estado.

**12. Pronto quando**

- a placa de 100 x 60 x 5 com quatro furos de 4 é feita, medida e aceita no MultiProject sem tocar no MultiCAD;
- mudar a ficha para 70 de largura muda a largura **medida**;
- raio que não está em lugar nenhum vira pergunta em até 3 s e nada mais é desenhado;
- fechar no passo 4 e continuar termina com as mesmas operações, sem repetir nenhuma;
- cada operação desfaz com um Ctrl+Z;
- aberto sem tarefa, `test_multicad_ui` passa igual.

**13. Parar e perguntar.** Se uma operação necessária não existir no MultiCAD, ou se a peça do exemplo precisar de uma. Pergunte no `AGENTS.md`.

**14. Referências.** [Tela 5](../../../multiproject/docs/tarefas/telas/tela_5_producao.png); capturas da MA11.
