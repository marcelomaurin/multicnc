# CAD2: linhas ocultas, linhas de centro, corte e detalhe

**1. Contexto.** O próprio código avisa: "Não há remoção de linhas ocultas: arestas de trás aparecem como as da frente". O desenho de um bloco com furo parece ter linhas que não existem.

**2. Finalidade.** Um desenho que um torneiro lê sem erro. Linha oculta desenhada cheia faz usinar o lado errado.

**3. Requisitos atendidos.** Fase 7: ISO 128, corte, detalhe.

**4. Entradas.** CAD1; `MeshSegments` em `multicad_drawing.pas`; o corte dinâmico da vista 3D.

**5. Especificação**

- Cada aresta é dividida nos pontos em que passa atrás de uma face. Cada trecho é visível ou oculto. Tolerância de 0,001 mm; aresta em cima da própria face é visível.
- Trecho visível em cima de um oculto: só o visível.
- **Linhas:** visível cheia de 0,5 mm; oculta tracejada de 0,25; centro de traço e ponto de 0,25; corte com hachura a 45 graus, espaçada conforme a área.
- **Centro automático** em círculos e cilindros, passando 3 mm da borda.
- **Corte:** a pessoa risca a linha numa vista; o resultado aparece como A-A. Eixo, parafuso e nervura cortados ao comprido não são hachurados, quando o programa souber que são isso.
- **Detalhe:** círculo numa vista gera o detalhe ampliado, com letra e escala.
- Camadas novas no DXF: `OCULTA`, `CENTRO`, `CORTE`, `HACHURA`.

**Interface**

- **Corte:** clicar o início e o fim, com captura em centro de furo; a prévia do corte acompanha o mouse; clicar põe na folha. O rodapé diz o passo: "Clique no fim da linha de corte".
- Setas do corte viram de lado com um clique.
- Mover a linha A-A atualiza o corte.
- Ocultas ligadas nas três vistas e desligadas na isométrica, com uma chave por vista.

**Estados:** escolhendo o início; escolhendo o fim; corte vazio ("A linha não passa pela peça"); calculando; pronto; peça aberta ("Esta peça importada não é fechada; o corte pode sair incompleto").

**6. Interfaces.** Quem usa a camada `VISIVEL` continua achando só o visível.

**7. Procedimento.** Visibilidade com testes; linhas e camadas; centro; corte; detalhe.

**8. Decisões.** Cálculo pela malha, para funcionar nos dois núcleos. A precisão é a da malha; o texto da cota vem da peça.

**9. Proibido.** Desenhar tudo cheio quando o cálculo falhar: avise na vista.

**10. Riscos.** Faces coincidentes e arestas quase de perfil. Custo: separar os triângulos numa grade.

**11. Resultado esperado.** Unidade nova com teste, ferramentas e capturas.

**12. Pronto quando**

- cubo de frente: 4 linhas visíveis, nenhuma oculta;
- bloco 60 x 30 x 20 com furo de 10 pelo Z: a frontal tem o círculo visível; a superior e a lateral têm duas linhas ocultas cada, a 10 mm uma da outra;
- corte pelo centro do furo: duas áreas hachuradas, que somam `(60 - 10) x 20 = 1000 mm²` no corte horizontal;
- cilindro mostra o contorno sem linhas de faceta;
- 50 mil triângulos em menos de 3 s.

**13. Parar e perguntar.** Se `test_drawing` só passar mudando a contagem de linhas visíveis: explique a diferença antes.

**14. Referências.** ISO 128, NBR 10067.
