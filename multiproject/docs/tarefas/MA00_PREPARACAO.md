# MA00: Preparação e acabamento do que já existe

**1. Contexto.** É a primeira tarefa. O modo assistido vai crescer sobre a janela atual (`src/app/multiproject_main.pas`), que tem textos sem acento e botões cortados. A MA01 e a MA02 mexem nas mesmas telas.

**2. Finalidade.** Garantir que você repete os resultados antes de mudar algo e que a pessoa veja um programa acabado. Se pular, os defeitos se misturam aos seus e ninguém sabe de onde vieram.

**3. Requisitos atendidos.** Guia de interface, seções 3, 8 e 9.

**4. Entradas.** Ramo `fila` atualizado; biblioteca CHATGPT no `main`.

**5. Especificação**

- Compilar e rodar todos os testes do README. Anotar cada linha `PASS`.
- Corrigir **todo texto visível sem acento** do MultiProject: "Relacoes", "Relatorios", "Sugestoes", "DUVIDAS E DECISOES", "Revisao", "Versao", "Realcar criticas", "Descricao", "maquina", "projeto nao", mensagens de estado, dicas e janelas.
- **Não** acentuar nomes gravados em arquivo (`kind`, `state`, chaves JSON), nomes de unidades nem textos que um teste ou outra ferramenta lê de um arquivo.
- Nenhum botão com texto cortado, em nenhuma escala.

**Interface**

| Onde | Hoje | Como fica |
| --- | --- | --- |
| Lateral, SUGESTÕES | "Aceitar" e "Recu..." em 92 px | Dois botões que cabem o texto inteiro; se não couber lado a lado, um embaixo do outro |
| Lateral | "Gera..." | "Gerar com IA", 190 px |
| Lateral | "Agora?" | "O que faço agora?", 190 px |
| Etapa 1 | "Decompor c..." | "Criar tarefas com IA", 290 px, abaixo de Aplicar |
| Etapa 6 | título "DUVIDAS E DECISOES" | "DÚVIDAS E DECISÕES" |

A lateral precisa caber em 768 px de altura: se faltar espaço, a lista de cadeias encolhe primeiro.

**6. Interfaces.** Os testes de tela comparam textos. Ao acentuar uma mensagem, mude a expectativa do teste para o texto novo **inteiro**, sem afrouxar.

**7. Procedimento**

1. Rodar tudo e guardar as capturas em `entregas/MA00/antes/`.
2. Listar os textos: procurar literais passados a `Caption`, `Hint`, `SetStatus`, `MessageDlg`, `Lbl`, `Btn`, `Edit`, `Memo`, `Combo`, `Section`, e as mensagens de `Reason`, `Err` e `Why` que chegam à tela.
3. Corrigir por arquivo, compilando a cada um.
4. Medir os botões pelo texto (`Canvas.TextWidth` mais ícone e margem).
5. Rodar tudo e comparar as capturas lado a lado.

**8. Decisões.** Acentuar agora, e não junto da tabela de idiomas: a tabela usa o texto em português como chave, e mudar depois sairia mais caro.

**9. Proibido.** Mudar comportamento, posição das etapas ou formato de arquivo.

**10. Riscos.** Fonte do Pascal salva com codificação errada vira "RevisÃ£o": manter UTF-8 e conferir na captura. A tradução (`SuiteTr`, em `multisuite/src/core/multisuite_i18n.pas`) usa o texto em português como chave: se o texto acentuado estiver na tabela sem acento, corrija a chave junto, senão a tradução some. `Pos()` com acento funciona em UTF-8, mas `Length` conta bytes, então não corte texto por posição.

**11. Resultado esperado.** Código, testes e capturas de antes e depois.

**12. Pronto quando**

- os números do README se repetem, ou a diferença está explicada;
- nenhuma captura tem reticências em botão, em 1024 x 768 e a 150%;
- uma busca pelos textos da lista acima não acha nenhum sem acento na tela;
- projeto salvo antes abre igual.

**13. Parar e perguntar.** Se um teste falhar antes de você mudar qualquer coisa.

**14. Referências.** [GUIA_DE_INTERFACE.md](GUIA_DE_INTERFACE.md), `../LAYOUT.md`.
