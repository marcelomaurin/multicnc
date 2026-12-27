# CAD1: a folha de desenho na tela

**1. Contexto.** Hoje **Desenho 2D...** abre uma janela de salvar arquivo. A pessoa escolhe "SVG, folha A4" sem ver nada, e só descobre o resultado abrindo noutro programa.

**2. Finalidade.** Ver, arrumar e só então exportar. É a base das outras três.

**3. Requisitos atendidos.** Fase 7: folhas, vistas e desenho associativo.

**4. Entradas.** CAD0; `CadMakeDrawing`; `Drawing2DClick` em `multicad_main.pas`.

![Desenho 2D](telas/tela_1_desenho.png)

**5. Especificação**

- `TCadSheet`, guardada no `.mcad`: tamanho (A4 a A0), sentido, diedro, escala, vistas (tipo, posição, escala, mostrar ocultas), carimbo. A geometria **não** é gravada: sai da peça.
- Mudou a peça, a folha se refaz ao abrir, mantendo posições. Vista cuja face sumiu fica com aviso, e não some.
- Vistas alinhadas à frontal: arrastar a frontal leva as outras; arrastar a lateral só anda na horizontal.
- Exportar usa exatamente o que está na tela.

**Interface**

- **Desenho 2D** troca o centro pela folha e a faixa de cima pelas ferramentas de desenho. **Voltar à peça** e Esc voltam.
- Primeira vez: já aparece pronta, com frontal, superior, lateral e isométrica, na maior escala que cabe. Sem perguntas.
- Mouse: roda aproxima no cursor, botão do meio desloca, F enquadra. Os mesmos gestos da vista 3D.
- Clicar numa vista mostra, à direita, escala, estilo e ocultas. Arrastar move, com linha de alinhamento.
- **Adicionar vista:** miniaturas das vistas possíveis; escolher e clicar na folha.
- Não coube na escala: "Não cabe em A4 na escala 1:1. **Usar 1:2** / **Usar A3**".
- Escala fora da lista da norma é aceita com aviso.

**Estados:** peça sem corpo ("Crie um corpo antes de desenhar", com o botão desligado e o motivo na dica); montando a folha (acima de 1 s, com andamento); pronta; peça mudou ("Atualizado com a peça"); peça com erro (mantém a última folha, com faixa laranja e o nome da operação); vista perdida.

**6. Interfaces.** `CadMakeDrawing` continua com a assinatura atual e ganha uma versão que recebe `TCadSheet`. `test_drawing` não muda.

**7. Procedimento.** Modelo e JSON; montagem a partir dele; tela só de leitura; arrastar; painel; desfazer.

**8. Decisões.** Uma folha por peça nesta entrega; o formato já guarda uma lista. Desenho por `Canvas`, com a espessura de linha certa em cada aproximação.

**9. Proibido.** Gravar o desenho como imagem. Tirar a exportação atual.

**10. Riscos.** Peça grande: guardar os trechos por vista e só refazer quando a peça mudar.

**11. Resultado esperado.** Modelo com teste, tela, capturas de cada estado.

**12. Pronto quando**

- abrir a folha do suporte de exemplo leva menos de 2 s, sem nenhuma pergunta;
- salvar, fechar e abrir mantém posições e escala;
- mudar 80 para 100 mm na peça muda a folha sozinha;
- SVG e DXF têm as mesmas linhas da tela;
- Ctrl+Z desfaz um arraste num passo;
- `.mcad` antigo abre igual, e nada fica cortado a 150%.

**13. Parar e perguntar.** Se o desenho precisar ir para um arquivo separado do `.mcad`.

**14. Referências.** `multicad_view3d.pas` (gestos), ISO 5457, ISO 5455.
