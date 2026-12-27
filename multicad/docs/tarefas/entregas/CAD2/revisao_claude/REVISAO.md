# Revisão do Claude: CAD0, CAD1 e CAD2

## Terceira revisão (27/12/2026, `9ac0480`)

**CAD1 e CAD2 aceitas. CAD0 aceita no código; falta o Linux.** No Windows, numa cópia só com o que está no git: `test_hlr` 16, `test_sheet` 22, `test_drawing` 11, `test_multicad_ui` 354, todos sem falha. O corte sai limpo: seção hachurada, furos vazios e só o contorno do que está atrás. Um Ctrl+Z por arraste, corte vazio recusado, textos nos 11 idiomas e "ISOMÉTRICA" certa.

![Corte certo](terceira_corte_certo.png)

**Falta uma coisa: o Linux.** Em `3c85e72` (execução 52153150900), a etapa "UI test" parou com o código 124, que é o limite de 200 segundos. O Windows passou. O fluxo não diz qual dos 13 testes parou. Na etapa, rode cada teste num laço que mostre o nome e o tempo, siga para os outros quando um parar, escreva `::error::<nome> passou de 200 s` e termine com falha no fim. Com o nome na mão, conserte a causa sem tirar verificação e sem aumentar o limite. Se for só lentidão do servidor, divida o teste em dois. Isto pode andar junto com a CAD3.

**Não testado por mim:** Linux, tela em 150% real e o DXF em outro programa.

---

## Segunda revisão (27/12/2026, `3c85e72`)

Melhorou muito: a folha está legível. Medido de novo no Windows, numa cópia: `test_hlr` 14, `test_sheet` 22, `test_drawing` 10.

| Itens da primeira revisão | Situação |
| --- | --- |
| 2, 3, 4, 7, 8 e 11 | **Aceitos.** Centros exatos (2, 1 e 1 no bloco; 10 na placa), um Ctrl+Z por arraste, 12 movimentos em 0,1 a 0,2 s (eram 11,5 s), aviso de corte vazio, corte que se seleciona e arrasta, detalhe recortado |
| 5 | **Aceito.** `FaceLost` ainda não é ligado por nada; fica para quando uma vista nascer de uma face |
| 1 | Limites de tempo aceitos. Falta o fluxo terminar verde no Linux |
| 6, 9, 10 e 12 | **Corrigir**, abaixo |

![Segunda revisão](segunda_corte_preto.png)

Corrija nesta ordem, antes de enviar a CAD3. O que já fez dela no computador fica como está:

1. **Corte (item 9), o mais grave.** O que está atrás do plano sai com todas as arestas dos triângulos e sem esconder nada: o ressalto vira um bloco preto e aparecem diagonais na base. Em `CadComputeSectionCut`, o corte do bloco com furo tem 253 linhas visíveis. Recorte a malha pelo plano, feche a face cortada e passe o resultado pelo mesmo cálculo das outras vistas (arestas vivas, silhuetas e linhas escondidas). Prova: no corte do bloco pelo centro do furo não há diagonal nem linha dentro da hachura; no suporte cortado perto da borda, o ressalto mostra só o contorno; e virar as setas numa peça assimétrica mostra o que está do outro lado.
2. **Tradução (item 6).** Os textos passam por `CadTr`, mas faltam na tabela: "Inverter setas do corte", "Mostrar linhas ocultas" e "A linha não passa pela peça." só existem em `multicad_main.pas`. Confira todos os textos novos, inclua os que faltarem nos 11 idiomas e faça um teste que falhe quando faltar um. Na folha, "ISOMéTRICA" sai com o "é" minúsculo: `UpperCase` não trata acento, use `UTF8UpperCase`.
3. **Prévia (item 10).** A captura no centro está certa. Falta a prévia do corte acompanhando o mouse antes do clique que o põe na folha: em `stmSectionPlace`, `MouseMove` não faz nada.
4. **Teste da tela (item 12).** O teste novo do desfazer monta a pilha por conta própria e passaria também com o defeito antigo. `test_multicad_ui` não mudou. Teste a janela nele: arrastar com vários movimentos e um só desfazer; corte vazio não cria; corte criado é selecionado e movido.

---

## Primeira revisão (27/12/2026)

Base: `8831b97`, numa cópia separada, no Windows. O código não foi alterado.

| Tarefa | Situação |
| --- | --- |
| CAD0 | **Aceita no código.** Falta o item 1 para fechar |
| CAD1 | **Corrigir**: itens 3 a 6 |
| CAD2 | **Corrigir**: itens 2 e 7 a 12 |

**O que está certo:** o MultiCAD, o teste de tela e o MultiPhysics compilam; `test_multicad_ui` 26 de 26; `test_sheet` 19; `test_hlr` 9; `test_drawing` 10. As linhas ocultas do bloco com furo estão certas: duas em cada vista, a 10 mm. O corte pelo furo soma 1000,1 mm² e o corte em y = 3 soma 1200,0. A folha do suporte abre em 1,2 s, e `.mcad` com corte e detalhe reabre com os dois.

![Folha](folha_centro_errado.png)

## Corrigir, nesta ordem

1. **CAD0, Linux parado.** No **MultiCAD CI**, a etapa "UI test" do Linux não termina: em `29fe50f` ela ficou 23 minutos até o fluxo ser cancelado (execução 52140521633). A etapa roda 13 testes em sequência, sem limite, e o registro não diz qual parou. **Autorizado** mudar `.github/workflows/multicad-ci.yml`, só nisto: `timeout 200` em cada teste de tela e `test_sheet` e `test_hlr` na etapa "Core tests". Depois conserte o teste que parar, sem tirar verificação. Pronto quando o fluxo ficar verde no Linux e no Windows.
2. **CAD2, linhas de centro falsas.** É o defeito mais grave: o desenho fica ilegível. `AddAutoCenterlines` (`multicad_hlr.pas`) inventa círculos:
   - bloco com furo: 34 linhas de centro na superior e 34 na lateral. O certo é 1 em cada, no eixo do furo;
   - cilindro: 66 na superior e 66 na lateral. O certo é 1 em cada;
   - placa com quatro furos de 8 mm e um de 2,4: 24 na frontal, com cruzes entre furos. O certo é 10. Os centros saem 0,1 mm fora, e o furo de 2,4 fica sem centro.

   Troque o método: junte as arestas que formam um laço fechado e aceite como círculo só se todos os pontos estiverem à mesma distância do centro. De frente, duas linhas cruzadas; de lado, só o eixo; na isométrica, nenhuma.
3. **CAD1, desfazer.** Um arraste de 12 movimentos pediu 12 vezes Ctrl+Z. `DrawSheetChanged` chama `Modified`, que guarda um estado a cada movimento, e `OnBeforeChange` não está ligado a nada. Guarde um só estado, ao soltar o botão.
4. **CAD1, arraste lento.** Cada movimento refaz todas as vistas: 12 movimentos levaram 11,5 s no suporte de exemplo. Guarde os trechos por vista e refaça só quando a peça mudar (seção 10 da ficha).
5. **CAD1, tela.** A faixa de ferramentas aparece **acima** do cabeçalho do programa; o lugar dela é embaixo, como na peça. O estilo "Sombreada" não muda nada no desenho: faça funcionar ou tire a opção. `FaceLost` é lido, mas nada o liga: falta o aviso de vista cuja face sumiu.
6. **CAD1, tradução.** Os textos novos (VISTAS, Escala da vista, Estilo, avisos e rodapé) estão fixos em português. Passe por `CadTr` e pela tabela.
7. **CAD2, corte vazio.** Uma linha fora da peça cria o corte sem nada na folha e sem aviso. Mostre "A linha não passa pela peça" e não crie.
8. **CAD2, corte criado não se edita.** Clicar nele não seleciona; ele não arrasta, não apaga, a linha A-A não se move, e não há como virar as setas. `FlipSide` só espelha o desenho.
9. **CAD2, só a fatia.** O corte desenha apenas o plano cortado. Falta o que se vê atrás dele: no suporte cortado perto da borda, o ressalto não aparece.
10. **CAD2, ao riscar.** Faltam a captura no centro do furo e a prévia do corte acompanhando o mouse.
11. **CAD2, detalhe.** As linhas passam do círculo; recorte na borda. O nome sai "B" mesmo já existindo um corte B: use a próxima letra livre entre cortes e detalhes.
12. **Testes que deixam passar.** `test_hlr` aceita "2 ou mais" ocultas, calcula a distância e não a confere, e aceita "2 ou mais" linhas de centro. Exija o número exato: 2 ocultas a 10 mm (folga de 0,02), 2 de centro na frontal e 1 nas outras, e a placa do item 2 com 10. Acrescente ao teste de tela: um Ctrl+Z por arraste, corte vazio e corte selecionado e movido. Conte as linhas do SVG e do DXF contra as da tela.

![Corte e detalhe](corte_e_detalhe.png)

**Não testado por mim:** Linux, Windows com escala real de 150% (só simulada, com a folha inteira visível), e abrir o DXF em outro programa.
