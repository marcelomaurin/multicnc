# PF1.T: tradução de verdade, em todas as telas

**1. Contexto.** Pedido do usuário em 27/12/2026: as traduções estão saindo quebradas. O Claude capturou o programa em alemão, inglês e russo: só mudam os nomes das etapas, o título e o botão do relatório. O resto fica em português.

![Alemão](entregas/TRADUCAO_ANTES/de-DE_static.png)

**2. Finalidade.** Quem escolhe um idioma usa o programa inteiro nele. Meia tradução é pior que nenhuma: a pessoa acha que o programa está com defeito.

**3. Requisitos atendidos.** Regra dos textos, no `AGENTS.md`; decisão de 24/12 sobre os textos de dentro das etapas.

**4. Entradas.** `multiphysics/src/app/multiphysics_i18n.txt` (59 textos), `tools/gen_app_i18n.py`, `multisuite/src/core/multisuite_i18n.pas`. A PF1 pronta.

**5. Especificação**

| Causa | Onde se vê | Conserto |
| --- | --- | --- |
| A janela principal **nunca chama** `SuiteTranslateForm`. Ao definir `Header.OnLangChange`, ela também desliga a tradução automática do cabeçalho | "Voltar" e "Novo teste" estão na tabela e ficam em português | Chamar no fim da criação, no `LangChange` e depois de montar cada página |
| Textos fora da tabela | Botões, campos, ajudas, avisos | Completar os 11 idiomas |
| Texto montado com número | "Estatica linear resolvida em 736 ms" | Traduzir o modelo e depois encaixar: `Format(SuiteTr('%s resolvida em %d ms (%s).'), [...])` |
| Pedaços colados com `+` | "Modelo: ", "Estudo: " | Virar uma frase inteira com `%s` |
| Listas, árvore, gráfico e vista 3D | "Tensao de von Mises", "Pecas (1)" | A tradução automática não alcança: passar por `SuiteTr` ao preencher ou desenhar, e refazer ao trocar de idioma |
| Texto que não cabe | "Закрепления и нагру..." | Largura pelo texto; ver o guia de interface |
| Relatório | HTML | No idioma da tela, com `lang` certo e, em árabe, `dir="rtl"` |

- **O português também:** acentue os textos do código e a primeira coluna da tabela **juntos**, senão a tradução some.
- Nome dado pela pessoa, unidade, código de grandeza e texto gravado no `.mphys` não se traduzem.
- `ESTIMATIVA`, `ENGENHARIA` e `VALIDADO` se traduzem na tela e continuam iguais no arquivo.
- Termo técnico igual em todo o programa. Comece por uma lista de termos: tensão, deformação, malha, apoio, torque, passo perdido.

**Interface.** Trocar o idioma muda tudo na hora, sem perder etapa, dados nem resultado.

**Estados:** cada um dos 13 tipos e o Eixo virtual, em cada etapa, com e sem resultado; assistente; mensagens de erro; relatório.

**6. Interfaces.** `multisuite_i18n.pas` é da suíte: não mude. Precisa de algo nela? Abra uma dúvida.

**7. Procedimento.** (a) chamada que falta e teste que a prova; (b) textos fixos; (c) textos montados e listas; (d) larguras e relatório. Um envio para cada.

**8. Decisões.** O teste varre a janela em vez de conferir uma lista escrita à mão: hoje ele confere só os nomes das etapas, e por isso não viu nada.

**9. Proibido.** Copiar o português para a coluna de outro idioma. Esconder texto sem tradução. Escrever "revisado" sem revisão de quem fala a língua.

**10. Riscos.** `%s` e `%d` fora de ordem em outro idioma: use `%0:s`, `%1:d`. Faltar um deles derruba o programa.

**11. Resultado esperado.** Tabela completa, `test_i18n` novo e a entrega.

**12. Pronto quando**

- um teste abre cada tipo, em cada etapa, nos 11 idiomas, e lista todo `Caption`, `Hint` e item de lista que continua igual ao português. A lista só tem os da relação de exceções, escrita e justificada;
- outro teste confere que cada linha da tabela tem 11 colunas preenchidas e os mesmos `%` em todas;
- trocar de idioma três vezes e voltar ao português devolve exatamente os textos do começo;
- nenhum botão com reticências em alemão e russo, que são os mais longos;
- os 291 testes do assistente continuam passando.

**13. Parar e perguntar.** Termo técnico com mais de uma tradução possível.

**14. Referências.** [Capturas de antes](entregas/TRADUCAO_ANTES/), `multiarm/src/app/multiarm_i18n.txt` (724 textos, bom exemplo).

O Claude tira as capturas de cada idioma e responde com os defeitos vistos.
