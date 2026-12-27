# PF1.T — tradução de verdade (em andamento)

## Parte (a): o mecanismo de tradução da janela principal

27/12/2026. O cabeçalho tem `OnLangChange` próprio e portanto não chama automaticamente a tradução da janela. O MultiPhysics já tinha as chaves de vários controles na tabela, mas não as aplicava.

- Ao construir todas as páginas, aplica `SuiteTranslateForm(Self)`; no fim da criação executa `LangChange(nil)`, inclusive se a configuração inicial não for português. Na entrada de etapa, traduz a área de controles montada.
- Na troca de idioma, usa `SuiteTranslateForm(Self)` com a guarda FUpdating; atualiza o eixo, títulos e navegação como antes. A rotina compartilhada não traduz campos de entrada, memo nem combo; o código persistido e a etapa não são alterados. Não houve mudança na unidade compartilhada.
- `test_wizard_ui`: usa o seletor real do cabeçalho, verifica Novo teste/Abrir, Voltar e botão da barra, troca PT → EN → DE → RU → PT, confirma a mesma etapa e um texto de usuário literalmente igual a uma chave de tradução. Checks anteriores continuam.

## Evidência e pendências

- PF1(c) aceita com quatro correções pelo Claude e enviada em `1dd9aea`; [Suite CI 52097913427](https://github.com/marcelomaurin/multicnc/actions/runs/52097913427) em andamento na hora deste envio. Esta parte ainda não tem prova própria de execução GUI.
- Faltam (b) completar as chaves fixas e acentuar em conjunto, (c) textos montados e listas/árvore/gráficos com preservação das escolhas e dos códigos de .mphys, (d) ajuste de largura e relatório/RTL. A auditoria de todas as etapas e 11 idiomas, a validação de placeholders e capturas ainda não foram executadas. Não se declara tradução integral nem revisão linguística.
