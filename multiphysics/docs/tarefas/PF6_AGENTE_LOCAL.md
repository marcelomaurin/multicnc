# PF6: agente dentro do MultiPhysics

**1. Contexto.** Segundo agente da suíte, depois do MultiCAD (MA11). Recebe uma ficha de validação, prepara, simula, confere e devolve, ou para e pergunta.

**2. Finalidade.** Tirar da pessoa a montagem do ensaio, sem tirar dela a decisão.

**3. Requisitos atendidos.** `multiphysics/docs/AGENTE_INTEGRACAO_MULTIPROJECT.md`.

**4. Entradas.** PF4; mensagens de `src/shared/multisuite_agentmsg.pas` (MA11).

**5. Especificação**

- **Lista de operações reais:** criar teste, importar montagem, escolher material, fixar, aplicar carga, malhar, definir motor, definir movimento, simular, ler resultado, salvar. Cada uma com parâmetros, unidade, faixa e desfazer. A mesma função que o botão usa.
- O agente monta um **plano** curto antes de executar.
- Operação que não existe responde "indisponível" e vira pergunta.
- Dado que falta vira pergunta ao MultiProject. Nunca um valor "razoável".
- No fim, confere a própria entrega contra a ficha: cada critério, atendido, não atendido ou não avaliado.

**Interface**

- Faixa no topo: "Fazendo a T-0006 para o MultiProject, passo 3 de 6: aplicando as cargas. **Parar** / **Ver a ficha**".
- O plano numa lista que se marca sozinha. Clicar num passo mostra o que foi posto nos campos.
- **O que o agente preencheu fica marcado** com um ponto azul ao lado do campo e, ao passar o mouse, a origem: "80 N, da ficha, critério 2".
- Editar um campo pausa o agente: "Você mudou a carga. **Continuar com o seu valor** / **Voltar ao da ficha**". O primeiro vira dúvida no MultiProject, porque muda o combinado.
- Pergunta em aberto: a faixa fica laranja, "Esperando a resposta: qual o atrito da guia?", e o resto do programa continua usável.
- Sem tarefa, nada disso aparece.

**Estados:** ocioso; planejando; executando; esperando resposta; pausado; indisponível; cálculo falhou; entregue; cancelado pelo MultiProject.

**6. Interfaces.** A IA escolhe a ordem e os parâmetros; o programa confere e executa. As contas são sempre do programa.

**7. Procedimento.** Lista de operações com teste; execução de um plano gravado, sem IA; IA escolhendo; faixa e marcas; mensagens.

**8. Decisões.** Mesma função para botão e agente: se a tela funciona, o agente funciona.

**9. Proibido.** Aprovar o próprio resultado. Mudar a ficha. Esconder critério não avaliado.

**10. Riscos.** Conta longa pedida sem querer: acima de 10 min estimados, pede confirmação à pessoa.

**11. Resultado esperado.** Lista, executor, faixa, testes e capturas nos dois programas.

**12. Pronto quando**

- uma viga simples pela lista dá o mesmo resultado que pela tela, número por número;
- operação inexistente e parâmetro fora da faixa são recusados com motivo;
- tirar um dado da ficha gera a pergunta certa e nenhum resultado;
- parar no meio deixa o ensaio num estado que abre e continua;
- todo valor posto pelo agente tem origem visível.

**13. Parar e perguntar.** Se uma ficha pedir física que o programa não faz.

**14. Referências.** `multiproject/docs/tarefas/MA11_PRIMEIRO_AGENTE.md`.
