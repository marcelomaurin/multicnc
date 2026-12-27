# Tradução: entrega (Claude, 27/12/2026)

Pedido do usuário: as traduções estavam saindo quebradas. O MultiProject não tinha tabela de idiomas: só o que por acaso existia na tabela da suíte mudava, e o resto ficava em português.

## O que mudou

- **Tabela própria** nos 11 idiomas, com 942 textos: `src/app/multiproject_i18n.txt`, que gera `multiproject_i18n.pas` pelo `tools/gen_app_i18n.py`.
- **`src/core/multiproject_lang.pas`** (nova): `PJT` traduz o texto do código; `PJTMsg` traduz mensagens que chegam prontas da biblioteca ou ficam gravadas no projeto. Sem o aplicativo (testes de console) tudo continua em português.
- **Textos montados** passam por `Format(PJT('... %s'), [...])`: a frase inteira é traduzida, não pedaços.
- **O que é desenhado** também muda: colunas, meses e dias do Gantt, quadro, rede e equipe. A biblioteca CHATGPT ganhou `MonthNames`, `WeekdayLetters`, `ColumnCaptions` e `ResourceCaption`.
- **Troca na hora:** as listas são refeitas e ficam a etapa, a tarefa escolhida, a opção de cada lista e o texto digitado que ainda não foi aplicado.
- **Medidas:** um rótulo que não cabe cresce e empurra o resto da página; um botão que só cabe sem o ícone perde o ícone; a barra e a lateral alargam conforme o texto.
- **Códigos que apareciam crus:** a situação do arquivo (`none`, `valid`) virou frase, e as restrições mostram o significado ("SNET - não iniciar antes de").
- **CI do commit 8e88019 (MA00), vermelho:** a letra do GitHub é mais larga e três botões ficavam cortados por 2 a 5 px. A regra do ícone resolve. O teste de tela agora mede o botão como ele é desenhado, com ou sem ícone.

## Testes (Linux, FPC 3.2.2, Lazarus 3.0)

- **`test_multiproject_i18n`** (novo): `PASS: 313 checks`. Confere:
  - 11 colunas, os mesmos `%` na mesma ordem e nenhum português copiado em outra coluna, fora uma lista curta de exceções escrita no teste;
  - cada idioma, trocado pelo seletor do cabeçalho, nas 8 páginas, 4 vistas, menus e 9 diálogos: nenhum texto em português, nenhum botão, rótulo ou caixa cortado;
  - ida e volta por alemão, árabe e russo, com o português igual ao de antes.
- Passou também com a tela a 150% e só com a letra DejaVu, parecida com a do GitHub.
- Os demais continuam iguais: tela 187, regras na tela 34, ferramentas 7, núcleo 112, custos 154, grafo 88, vínculos 86, recursos 116, regras 145, cronograma 82, estados 132, IA 24, IA simulada ok. `PASS` em todos.
- Capturas nesta pasta, em alemão, russo, chinês e árabe. Os nomes das tarefas aparecem em português porque são do projeto de exemplo.

## Fica em português de propósito

- Pedidos enviados à IA e a conferência da resposta dela. A IA continua respondendo em português em qualquer idioma da tela.
- Nomes dados pela pessoa e nomes criados pelas regras ("Liberado para fabricação"), que passam a fazer parte do projeto.
- Folha de torno, porque o verificador lê as linhas em português.
- Códigos TI, II, TT, IT e unidades `min`, `h`, `d`, `sem`: são lidos do que a pessoa digita. As dicas explicam cada um no idioma.
- Datas em dia/mês/ano e valores em R$.
- Detalhe técnico vindo do banco PostgreSQL ou do leitor de JSON, depois da frase traduzida.

No espanhol, cerca de 90 textos são iguais ao português porque a palavra é a mesma ("Recursos", "Estado").

## Não testado, e limites

- **As traduções foram feitas por IA e nenhum falante revisou.** Hindi, árabe, japonês e russo são os que mais precisam.
- Windows, e o `bin/multiproject.exe` instalado, que continua o antigo.
- Árabe: os textos estão em árabe, mas a janela não é espelhada (os menus continuam à esquerda).
- Os botões Sim e Não das perguntas do sistema seguem o Lazarus, não o seletor.
