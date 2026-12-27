# MA07: documentação completa do projeto

> Entregue em 27/12/2026: [entrega](entregas/MA07/ENTREGA.md).

**1. Contexto.** Fase Documentar. Com o levantamento fechado, sem dúvida nem contradição e com o escopo viável aceito, o analista escreve o documento do projeto, do jeito que ele vai ser feito. O aprovador (MA08) lê só isto. As fichas das tarefas (MA09) nascem daqui.

**2. Finalidade.** Transformar a conversa em algo que uma pessoa de fora entende e pode aprovar. Se sair raso, o aprovador aprova o que não entendeu.

**3. Requisitos atendidos.** `../APROVACAO_DO_PROJETO.md`; `../ESPECIFICACAO_PROJETO_REVISAO_PARES.md`, conteúdo mínimo.

**4. Entradas.** `survey`, `requirements`, `references`, `conflicts`, dúvidas, parecer de viabilidade, recursos cadastrados.

![Documentação e aprovação](telas/tela_2_documentacao_aprovacao.png)

**5. Especificação**

**Capítulos:** 1 o que é; 2 como funciona, passo a passo; 3 requisitos; 4 especificações; 5 referências; 6 como será construído (materiais, máquinas, programas, etapas previstas); 7 prazo e custo estimados; 8 o que fica de fora; 9 riscos; 10 viabilidade; 11 decisões e o que foi descartado; 12 como saber que ficou pronto; histórico de versões.

**Montagem em duas partes:** tabelas, valores, IDs, decisões e referências são postos **pelo programa**, a partir dos registros. A IA escreve só o texto que liga e explica, um capítulo por vez. Depois, o programa confere que todo número e ID do texto existe nos registros; o que não existir recusa o capítulo.

**Versão:** `documents` no `.mproj`, com número, data, SHA-256 do conteúdo, estado (`draft`, `confirmed`, `sent`, `approved`, `rejected`, `replaced`) e quem confirmou. Versão confirmada não muda: alteração cria a seguinte.

**Saídas:** tela e **Word (.docx)** com `TAIDOCXWriter`, da CHATGPT, com as imagens confirmadas. O `TAIDOCXWriter` de hoje só tem título, parágrafo e tabela; imagem, sumário e numeração de página entram nele ou no `TAIWordDocument`, na biblioteca. PDF: pelo Word da pessoa, por enquanto.

**Interface**

- Folha branca no centro, largura de leitura (máximo 800 px), letra 11 pt, espaço generoso. **Índice** dos capítulos à esquerda da folha, quando couber.
- **Passar o mouse** num requisito mostra a origem e o botão **Ver na conversa**.
- **Clicar num parágrafo** oferece "Falar sobre isto": a conversa abre ao lado com o trecho citado. Não se edita o texto direto na folha: a mudança passa pela conversa, para o registro mudar junto.
- Estimativa aparece com a palavra "estimativa" ao lado do número, e não só numa nota.
- **Comparar com a versão anterior:** o que entrou em fundo verde-claro com sinal +, o que saiu riscado com sinal −.
- Painel direito: situação, conferências e a ação principal, **Está certo, confirmar**.

**Jornada**

1. O analista avisa: "Vou escrever a documentação. São 12 capítulos, leva alguns minutos. Pode ir lendo os que ficarem prontos."
2. Os capítulos aparecem conforme ficam prontos: "Escrevendo 6. Como será construído, 6 de 12". Dá para pausar.
3. A pessoa lê e comenta. O capítulo atingido é refeito, e só ele.
4. **Está certo, confirmar.** O programa lembra o que ela está confirmando: "Você confirma que a versão 1 descreve o que quer. Isso não é a aprovação." E segue para a pergunta da MA08.

**Estados:** ainda não pode gerar (diz o que falta); escrevendo; capítulo com falha (os outros seguem; **Tentar este de novo**); rascunho; confirmada; **desatualizada** ("Você mudou o alcance depois desta versão. **Gerar a versão 2**"); só leitura.

**6. Interfaces.** Confirmar libera a MA08. Mudar qualquer registro usado marca a versão como desatualizada. A impressão digital usa o conteúdo em ordem fixa, sem data nem posição de tela.

**7. Procedimento.** Modelo e versão; montagem das partes certas; tela; redação da IA com conferência; Word; comparação.

**8. Decisões.** O documento nasce dos registros, e não da conversa: conversa tem idas e vindas. Word em vez de PDF porque a CHATGPT já escreve Word e o aprovador pode comentar.

**9. Proibido.** Número sem registro de origem. Escrever "a definir". Mudar versão confirmada. Texto de enfeite.

**10. Riscos.** Projeto pequeno com documento enorme: capítulo sem conteúdo vira uma linha com o motivo. Nome de arquivo com acento no Word: testar no Windows.

**11. Resultado esperado.** `multiproject_projectdoc.pas`, tela, `.docx` de exemplo do braço, melhorias no `TAIDOCXWriter` com teste.

**12. Pronto quando**

- alguém que não viu a conversa responde, só com o documento: o que é, o que faz quando dá errado, quanto custa e como conferir;
- um número inventado pela IA de teste recusa o capítulo;
- o `.docx` abre no Word e no LibreOffice, com imagens e acentos;
- a mesma versão, gerada duas vezes, tem a mesma impressão digital;
- mudar uma medida marca a versão como desatualizada na hora.

**13. Parar e perguntar.** Se ele quiser um modelo de documento da empresa ou da prefeitura.

**14. Referências.** `pacote/AI Output/`, `../APROVACAO_DO_PROJETO.md`.
