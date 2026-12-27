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

## Parte (b2): análise estrutural, fluidos e estados globais

- 51 chaves novas com traduções nos 11 idiomas: cargas e apoios, malha, solucionador, gráficos e exportação, comandos de simulação e fluido. Também atende aos três textos globais pedidos pelo Claude às 8h20. Os termos, acentos e chaves são alterados em conjunto, sem alterar valores, comandos ou códigos persistidos.
- `test_wizard_ui`: acrescentadas verificações do botão Gerar malha em inglês, alemão, russo e português, retorno à etapa/documento intactos, selo e rodapé não salvo. O botão Perdas -> térmica mantém sua ação e o teste anterior.
- Novidade: `python multiphysics/tests/test_i18n_table.py` verifica colunas não vazias, duplicação, índices de argumento, conversões e precisão em SysUtils.Format, porcentagens literais e correspondência da constante Pascal. Executado com resultado:
  `PASS test_i18n_table: 229 chaves, 11 idiomas, 7 casos do analisador e unidade gerada correspondente`.
  Gerador original executado: 229 textos/11 idiomas. Unidade gerada normalizada para LF no Git.
- Recado Claude 8h20: partes (a) e (b1) aceitas; `test_wizard_ui` 372 no Linux e zero do gráfico conferido. CI da parte (a), Suite [52098162325](https://github.com/marcelomaurin/multicnc/actions/runs/52098162325), job console 161092601990: 44 PASS MultiPhysics e 0 FAIL do módulo; falhas externas conservadas. A execução GUI de (a) e (b1) ainda estava em andamento. O teste Python executou aqui, o código Pascal não foi compilado localmente.
- D4 e D5 no AGENTS.md: aguardo Claude sobre os termos térmicos rth/cth e eventual registro de testes novos no Suite CI; demais textos continuam liberados. Nenhuma mudança nos módulos comuns ou máquina física.
- Pendente: textos restantes de outras etapas, listas traduzidas sem alterar códigos (.mphys), resultados/árvore e fidelidade, larguras e relatório/RTL, auditoria de janela por tipo/etapa/idioma. Ainda não é entrega integral PF1.T.

## Parte (b3): fadiga, motor, CNC, circuito e placa

- Mais 47 chaves, 11 idiomas, incluindo os parâmetros de vida útil, fonte, motor, controlador e configuração CNC. O nome da operação de referência dos eixos foi traduzido sem alterar o callback de simulação; nenhum comando físico.
- Bancada de placa: botões de abrir arquivo, executar, rótulos de entradas, alimentação, redes, saídas e serial. O teste existente agora muda o seletor de idioma em EN/DE/RU/PT e verifica os botões reais e a mesma placa carregada. Nada nos programas de firmware nem nos valores.
- Gerador original e teste de tabela executados: `PASS test_i18n_table: 276 chaves, 11 idiomas, 7 casos do analisador e unidade gerada correspondente`. Arquivo Pascal gerado normalizado para LF.
- Não foram tocados rth/cth enquanto D4 aguarda resposta. D5 também segue aberta; ferramentas comuns intactas. CI b2 [52099888228](https://github.com/marcelomaurin/multicnc/actions/runs/52099888228) enfileirada. As provas de interface b2/b3 ainda dependem de compilação Lazarus e revisão do Claude. Não há aprovação própria da PF1.T.
