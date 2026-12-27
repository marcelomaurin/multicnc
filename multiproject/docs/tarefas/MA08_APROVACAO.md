# MA08: aprovação opcional

> Entregue em 27/12/2026: [entrega](entregas/MA08/ENTREGA.md).

**1. Contexto.** Fase Aprovar. Palavras do usuário: a aprovação é opcional; quem desenvolve pode não ser quem aprova; o projeto só começa depois que o aprovador aprovar; ele pode avisar que foi aprovado ou o aprovador entra no sistema. Esta tarefa faz tudo, menos a entrada direta do aprovador (MA12).

**2. Finalidade.** Ninguém produz sem autorização quando ela é exigida, e ninguém fica travado quando não é.

**3. Requisitos atendidos.** `../APROVACAO_DO_PROJETO.md`, inteiro.

**4. Entradas.** Versão confirmada (MA07).

**5. Especificação**

**No `.mproj`:** `approval` com os parâmetros da tabela de `../APROVACAO_DO_PROJETO.md`, os pedidos (versão, data, aprovadores) e as respostas: quem, quando, versão, decisão (`approved`, `rejected`, `changes`), motivo, **forma** (`reported` ou `direct`), quem informou e comprovante. Registro só cresce; nada é apagado.

**Uma função decide:** `PJApproval(P)` devolve dispensada, sem pedido, aguardando (quantos faltam), aprovada, recusada ou vencida pela versão. `DecisionLock` usa essa função.

**Interface: a pergunta**, logo depois da confirmação, como cartão:

```
┃ Este projeto precisa de aprovação antes de começar?
┃ Se precisar, nada é produzido até a pessoa aprovar.
┃ [Não precisa]   [Precisa, e eu digo quem]
```

- **Nenhuma opção vem marcada** nem tem destaque maior: é decisão da pessoa.
- **Não precisa:** "Certo. Registrei que você dispensou a aprovação. Começo a preparar as tarefas?" Só começa com o sim.
- **Precisa:** o analista pergunta quem e o contato. Os outros parâmetros aparecem numa linha com o valor padrão e **Mudar**: "Todos precisam aprovar. Mudança no projeto volta para aprovação." Não pergunta os sete um por um.

**Interface: o pedido.** O programa gera o Word da versão e um texto pronto para enviar, curto, com o que é, o que se pede e o que acontece depois. A pessoa copia ou salva e envia como quiser. O programa **não envia mensagem sozinho**. **Marcar como enviado** inicia a espera.

**Interface: a espera** (tela 2):

- Painel com cada aprovador, a situação e há quanto tempo. Rodapé: "Aguardando a aprovação de Carla Souza. A produção começa depois dela."
- **Informar que aprovou…** ou dizer na conversa: "a Carla aprovou".
- O analista confere antes de gravar: "Carla Souza aprovou a versão 3, hoje, por mensagem. Registro assim?" Com **Registrar**, **Corrigir** e **Anexar comprovante**. Pergunta só o que faltou.
- Se o nome não está na lista: "O Pedro não está entre os aprovadores deste projeto. **Incluir** ou **Era outra pessoa**".
- Se só uma parte aprovou: "Falta o Bruno."

**A etiqueta mostra a forma:** "Aprovada, informado por Marcelo" ou "Aprovada por Carla no sistema". Nunca só "Aprovada".

**Interface: recusa ou mudança.** O cartão mostra o motivo com as palavras do aprovador. O analista propõe o que mudar e a conversa volta a Entender só nos itens atingidos. A versão nova vai com o resumo do que mudou.

**Jornada: mudar de ideia.** "Não precisa mais de aprovação", com pedido aberto: o cartão explica que o pedido será cancelado e fica no histórico, e pede confirmação.

**Estados:** pergunta; dispensada; sem aprovador; aguardando nenhum, alguns ou todos menos um; passou do prazo ("Passaram 5 dias. **Lembrar** gera um texto novo"); aprovada; recusada; vencida porque o documento mudou; em projeto antigo.

**6. Interfaces.** Aprovar libera a MA09. Subir a revisão (MA10) vence a aprovação conforme o parâmetro.

**7. Procedimento.** Regra e testes; bloqueio; cartões; conversa entendendo "aprovou"; histórico.

**8. Decisões.** Padrões sugeridos ao usuário e ainda sujeitos a troca: toda mudança volta à aprovação; o desenvolvedor não aprova o próprio projeto. São padrões, não obrigações.

**9. Proibido.** Presumir aprovação por silêncio, prazo ou palpite da IA. Liberar por "acho que ela aprovou": o analista pergunta. Emitir documento com cara de assinatura.

**10. Riscos.** Nome parecido (duas Carlas): confirmar pelo contato. Aprovação da versão 2 chegando depois da 3: grava para a 2 e avisa que não vale para a 3.

**11. Resultado esperado.** `multiproject_approval.pas`, cartões, painel, testes e capturas de cada estado.

**12. Pronto quando**

- aguardando, são recusados: gerar por IA, gerar por regra, aceitar sugestão, avançar tarefa e chamar agente;
- "a Carla aprovou" libera em duas falas, com a forma `reported`;
- mudar uma medida vence a aprovação e diz isso;
- com a regra "um só", o primeiro libera; com "todos", só o último;
- o histórico sobrevive a salvar, abrir, desfazer e revisar;
- em projeto manual, nada disso aparece.

**13. Parar e perguntar.** Se os dois padrões da parte 8 não servirem.

**14. Referências.** [tela 2](telas/tela_2_documentacao_aprovacao.png).
