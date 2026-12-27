# CM1: ver a peça e o percurso

**1. Contexto.** A janela tem campos à esquerda e uma caixa de texto enorme. A pessoa gera um percurso sem ver por onde a fresa vai passar. Os desenhos já existem no simulador (`multicam_mechanical_canvas`, `multicam_simulation_canvas`).

**2. Finalidade.** Conferir com os olhos antes de gastar material.

**3. Requisitos atendidos.** Guia de interface; `multicam/README.md`.

**4. Entradas.** `multicam_main.pas` (373 linhas), `multicam_partplan.pas`, telas do simulador; `laserart_editor` só como referência de gestos.

**5. Especificação.**

- Etapas na lateral, como nos outros programas: 1 Peça, 2 Material, 3 Operações, 4 Percurso, 5 Saída.
- Centro: peça de cima e em 3D, com o material em volta, o zero e as pontes.
- **Operações encontradas** coloridas na peça e na lista, com o mesmo número. Clicar num lado marca o outro.
- Percurso: corte cheio, deslocamento tracejado, entrada marcada, e um controle que percorre o caminho.
- O que não será usinado aparece hachurado, com o motivo: "Parede inclinada: fora do 2,5D".
- O registro vira uma faixa recolhida embaixo.
- Medidas com a unidade no campo. Profundidade digitada positiva, com o desenho dizendo que é para baixo.

**Estados:** vazia, com **Abrir peça** no centro; lendo; peça sem nada a usinar; operação menor que a fresa (com a fresa que serviria); material menor que a peça; percurso velho; pronto.

**6. Interfaces.** O G-code continua igual: só muda a tela.

**7. Procedimento.** Etapas; peça; operações; percurso; estados.

**8. Decisões.** Aproveitar as telas do simulador, e não criar outra.

**9. Proibido.** Duplicar unidades de desenho.

**10. Riscos.** Malha grande: desenhar uma versão leve ao girar.

**11. Resultado esperado.** Janela nova, testes de tela e capturas.

**12. Pronto quando.**

- as peças de `tests/fixtures` mostram cada operação no lugar certo;
- o G-code delas é idêntico ao de antes, byte a byte;
- mudar a fresa marca o percurso como velho;
- nada cortado em 1024 x 768 e a 150%.

**13. Parar e perguntar.** Se uma tela do simulador precisar mudar muito.

**14. Referências.** `makerouter/src/ui/makerouter_view.pas`.
