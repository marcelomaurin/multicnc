# PF1.T — tradução de verdade (em andamento)

## Parte (a): o mecanismo de tradução da janela principal

27/12/2026. O cabeçalho tem `OnLangChange` próprio e portanto não chama automaticamente a tradução da janela. O MultiPhysics já tinha as chaves de vários controles na tabela, mas não as aplicava.

- Ao construir todas as páginas, aplica `SuiteTranslateForm(Self)`; no fim da criação executa `LangChange(nil)`, inclusive se a configuração inicial não for português. Na entrada de etapa, traduz a área de controles montada.
- Na troca de idioma, usa `SuiteTranslateForm(Self)` com a guarda FUpdating; atualiza o eixo, títulos e navegação como antes. A rotina compartilhada não traduz campos de entrada, memo nem combo; o código persistido e a etapa não são alterados. Não houve mudança na unidade compartilhada.
- `test_wizard_ui`: usa o seletor real do cabeçalho, verifica Novo teste/Abrir, Voltar e botão da barra, troca PT → EN → DE → RU → PT, confirma a mesma etapa e um texto de usuário literalmente igual a uma chave de tradução. Checks anteriores continuam.

## Evidência e pendências

- PF1(c) aceita com quatro correções pelo Claude e enviada em `1dd9aea`; [Suite CI 52097913427](https://github.com/marcelomaurin/multicnc/actions/runs/52097913427) em andamento na hora deste envio. Esta parte ainda não tem prova própria de execução GUI.
- Faltam (b) completar as chaves fixas e acentuar em conjunto, (c) textos montados e listas/árvore/gráficos com preservação das escolhas e dos códigos de .mphys, (d) ajuste de largura e relatório/RTL. A auditoria de todas as etapas e 11 idiomas, a validação de placeholders e capturas ainda não foram executadas. Não se declara tradução integral nem revisão linguística.

## Parte (b1): primeira faixa de textos fixos e ajuste de escala

- 31 chaves novas, cada uma nos 11 idiomas: barra de vista, identificação, peças, contatos e biblioteca de materiais. Acentos corrigidos em conjunto com a primeira coluna. O rótulo mecânico de escoamento agora explicita limite de escoamento, sem alterar o valor nem o campo persistido.
- O código gerado pelo `tools/gen_app_i18n.py` foi reproduzido e comparado byte a byte: **178 textos, 11 idiomas**, sem chaves repetidas ou colunas vazias. Novas verificações de interface procuram os botões da etapa Peças em EN, DE, RU e PT e preservam a procura pelo botão original (agora acentuado) também em document_ui.
- Conforme recado do Claude das 8h, a margem de 10% permanece nos gráficos. O zero recebe marca e texto na altura física do zero, e os extremos reais são rotulados quando há espaço, sem rotular a margem artificial. Dados negativos continuam admitidos.
- CI de 1dd9aea: [52097913427](https://github.com/marcelomaurin/multicnc/actions/runs/52097913427), job 161091798853: 44 PASS de console MultiPhysics (aimotionaxis 2184 verificações, virtual_axis_inputs PASS), nenhuma falha do módulo. Falhas externas de MultiCNC, MultiSlicer, MultiCAD e MultiArm mantêm o job vermelho. Lazarus ainda executando; parte (a) [52098162325](https://github.com/marcelomaurin/multicnc/actions/runs/52098162325) ainda executando.
- O Claude aceitou a PF1 inteira em 1dd9aea com teste de tela de 350 verificações e capturas em 1024x768 e 1360x880. Este lote b1 ainda não tem prova própria do Lazarus. Restam as demais páginas fixas, parte (c), (d), auditoria e capturas dos 11 idiomas; não marquei PF1.T como Entregue.
- Normalizado o fim de linha da unidade gerada para LF ao gravar no Git, igual ao blob anterior; o gerador local emite CRLF. Nenhuma tradução mudou com a normalização. CI b1: [52098887687](https://github.com/marcelomaurin/multicnc/actions/runs/52098887687), enfileirada.
