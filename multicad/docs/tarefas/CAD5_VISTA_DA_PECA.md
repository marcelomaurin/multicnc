# CAD5: o que falta na vista 3D e no esboço

**1. Contexto.** A lista 3E de `TAREFA.md` ficou velha. Já existem: desfazer, converter e deslocar entidades, polígono, aparar, seleção de arestas e vista anterior. Esta ficha tem só o resto, a conferir no programa.

**2. Finalidade.** Tirar atritos de quem já modela. Nada aqui é novo de conceito.

**3. Requisitos atendidos.** Fase 3E, decisão D10.

**4. Entradas.** CAD0; `multicad_view3d.pas`, `multicad_propman.pas`, `multicad_sketchedit.pas`.

**5. Especificação, na ordem de valor para quem usa**

1. **Arrastar a profundidade:** seta na prévia da extrusão, com o valor junto do cursor. Captura de 1 mm; Alt solta. Digitar durante o arraste assume o teclado.
2. **Cor da prévia:** acréscimo em amarelo, corte em vermelho, com a palavra "Corte" no painel.
3. **Relações visíveis no esboço:** símbolo pequeno junto da linha (horizontal, vertical, tangente, igual). Clicar seleciona a relação; Delete apaga. Uma chave esconde todos.
4. **Seção arrastável:** plano com seta para mover e arco para inclinar; a face cortada aparece hachurada.
5. **Barra de espaço:** quadro com as vistas e as que a pessoa salvou, junto do cursor.
6. **Confirmar na vista:** ✓ e ✗ no canto, além do painel.
7. **Aceleração por OpenGL:** só depois de medir. O desenho por programa continua como reserva.

**Interface.** Cada ferramenta diz o próximo passo no rodapé. Esc volta um passo, e não sai de tudo. Também visto na captura de 27/12: "Redimensi/onar" quebrado no botão da faixa.

**Estados:** normal; arrastando; valor inválido (campo laranja com o motivo, prévia anterior mantida); peça pesada (prévia só em linhas); sem OpenGL.

**6. Interfaces.** Vistas salvas são campo opcional no `.mcad`.

**7. Procedimento.** Um item por entrega, com captura e teste de tela, nesta ordem.

**8. Decisões.** Medir antes do item 7: se girar 100 mil triângulos já passa de 25 quadros por segundo, ele não é feito.

**9. Proibido.** Mudar atalhos ou gestos que já existem.

**10. Riscos.** Arrastar refaz a peça a cada movimento: usar prévia leve e refazer ao soltar.

**11. Resultado esperado.** Itens 1 a 6 e a medição do 7.

**12. Pronto quando**

- arrastar até 25 dá exatamente 25,000 e um só passo de desfazer;
- apagar uma relação pelo símbolo muda a cor da linha de preto para azul;
- a hachura some ao desligar a seção;
- `test_multicad_ui` mantém as 26 verificações e ganha as novas.

**13. Parar e perguntar.** Se um item já existir de outra forma: mostre a captura e pergunte se basta.

**14. Referências.** `../ARCHITECTURE.md`, seção 6.
