# Motor DC

Abra `motor_dc_inicial.mproj` para começar só com as quatro tarefas de projeto.
Use **Gerar tarefas** e confira as sugestões. Montagem e validação aparecem
conforme os projetos e suas entregas ficam prontos.

`motor_dc.mproj` apresenta o plano inteiro, gerado pelas mesmas regras: 15 tarefas,
21 vínculos, gravação do logo depois do corte e liberação antes da fabricação.
Os vínculos diretos dos projetos para a fabricação representam a entrega de arquivos.
As tarefas estão planejadas e os critérios pendentes.

O botão Demo mantém o exemplo de cronograma e recursos da versão anterior.
Os modelos novos ficam em `models/multiproject`.

## Com as fichas completas

`motor_dc_assistido.mproj` é o mesmo motor no modo Assistido por IA, com 14 tarefas e a
ficha detalhada de cada uma: medidas com origem, passos, riscos e como conferir. Abra,
clique em **Conversa** e depois em **Ver as fichas**. As fichas estão completas e esperam
a sua leitura, porque nenhuma foi conferida numa oficina: use como modelo de detalhe, não
como projeto testado.

O texto das fichas fica em `motor_dc_fichas.json`. O teste `test_multiproject_example`
confere que nenhuma tem falta e, com `--write`, grava o `.mproj` de novo.
