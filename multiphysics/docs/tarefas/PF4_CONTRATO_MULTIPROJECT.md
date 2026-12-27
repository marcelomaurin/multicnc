# PF4: pedido e resposta do MultiProject

**1. Contexto.** Na fase de produção, o MultiProject pede uma simulação e precisa receber um resultado em que possa confiar para liberar a fabricação. O contrato está proposto em `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md`.

**2. Finalidade.** Que ninguém libere uma peça com a simulação de outra versão dela.

**3. Requisitos atendidos.** Seções 4, 5, 7 e 9 daquele documento.

**4. Entradas.** PF3; `.task.json`; **decisão do usuário** sobre onde fica o cenário.

**5. Especificação**

- Ler `<tarefa>.simulation-request.json`: versão, identificador, revisão do projeto, fontes com SHA-256, cenário, limites por grandeza com unidade.
- Conferir antes: arquivo existe, impressão bate, unidade conhecida, componente encontrado. Cada recusa diz o campo e o que fazer.
- Gravar `<tarefa>.simulation-result.json`: estado (`passed`, `failed`, `inconclusive`, `unsupported`, `cancelled`), as impressões das entradas, versão do cálculo, fidelidade, eventos, séries, critérios não avaliados.
- `passed` só com **todos** os limites pedidos avaliados e dentro.
- Mudou uma entrada, o resultado antigo é marcado como vencido, e não apagado.

**Interface no MultiPhysics**

- Aberto por um pedido, uma faixa no topo: "Simulação pedida pelo MultiProject, T-0006. **Ver a ficha**".
- **Conferência antes de rodar:** três grupos, "Veio pronto", "Falta" e "Vou supor". Cada suposição tem **Aceitar** e **Mudar**; nenhuma vale sem o clique.
- **Enviar o resultado** mostra o que vai: estado, pior caso, o que não foi avaliado.
- Resultado ruim também é enviado. O botão não some.

**Interface no MultiProject:** o cartão mostra a frase do diagnóstico, a imagem do pior instante, a tabela "limite e resultado" e **Abrir no MultiPhysics**. Inconclusivo tem cor e texto próprios: "Não deu para concluir: falta o atrito".

**Estados:** pedido válido; com falta; de versão desconhecida; fonte mudada; resultado enviado; vencido; pedido cancelado durante a conta.

**6. Interfaces.** Gravação em arquivo temporário e troca de nome. Campo desconhecido é preservado.

**7. Procedimento.** Leitura e recusas; gravação; conferência na tela; vencimento.

**8. Decisões.** SHA-256 aqui, embora a suíte use SHA-1 em outros pontos: é o que o contrato pede. Converter só na fronteira.

**9. Proibido.** Transformar `inconclusive` ou `unsupported` em aprovação. Rodar com suposição escondida.

**10. Riscos.** Caminho relativo com acento e espaço; fuso horário nas datas.

**11. Resultado esperado.** Leitor, gravador, tela, exemplos bons e ruins em `tests/data/`.

**12. Pronto quando**

- ida e volta com dez exemplos: três bons e sete ruins, cada um recusado pelo motivo certo;
- mudar 1 byte de uma peça vence o resultado;
- um limite não avaliado impede `passed`;
- o mesmo pedido duas vezes dá o mesmo resultado, fora as datas.

**13. Parar e perguntar.** Onde guardar o cenário, **antes de começar**. Mostre as duas opções: dentro do `.mphys` (um arquivo só, mais simples) ou separado (vários cenários para a mesma peça).

**14. Referências.** `multiproject/docs/INTEGRACAO_MULTIPHYSICS_SIMULACAO_TEMPORAL.md`, `src/shared/multisuite_taskresult.pas`.
