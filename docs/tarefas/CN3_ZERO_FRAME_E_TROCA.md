# CN3: zero, contorno e troca de ferramenta

**1. Contexto.** O arquivo da suíte já traz zero, caixa e ferramenta (`MS-DATUM`, `MS-BOUNDS`, `MS-TOOL`, `MS-STAGE`), e o MultiCNC só aproveita parte.

**2. Finalidade.** Evitar os três erros que quebram fresa: zero no lugar errado, peça fora do curso e ferramenta trocada.

**3. Requisitos atendidos.** Fila de espera do `AGENTS.md`; `CONTRATO_GCODE.md`.

**4. Entradas.** `multicnc_zero_assist.pas`; leitura do cabeçalho; contorno (**Frame**).

**5. Especificação.**

- **Zero:** desenho da chapa com o ponto marcado e a frase "Encoste a fresa no canto inferior esquerdo, no topo".
- **Contorno:** usa `MS-BOUNDS` quando existe; senão, calcula. Compara com o curso **antes** de mover. Anda no Z seguro, com a fresa parada.
- Não cabe: "Passa 12 mm à direita. Mova o zero ou gire a peça", e o contorno não anda.
- **Vários arquivos do mesmo trabalho:** lista na ordem, com a ferramenta de cada um. Entre um e outro: "Troque para a fresa V de 60 graus, 6 mm. Refaça o zero do Z". Só segue com a confirmação das duas coisas.
- Cabeçalho que não bate com os movimentos: vale o movimento, com aviso.

**Estados:** sem cabeçalho; com; curso desconhecido (contorno permitido, com aviso); não cabe; trocando; mesma ferramenta (não pede troca); arquivo fora de ordem.

**6. Interfaces.** O contrato não muda.

**7. Procedimento.** Leitura com teste; conta do curso; tela do zero; troca.

**8. Decisões.** A pessoa confirma o zero do Z depois de toda troca: a fresa nova tem outro comprimento.

**9. Proibido.** Mover sem clique. Ligar o giro no contorno.

**10. Riscos.** Curso cadastrado errado: mostrar de onde veio o número.

**11. Resultado esperado.** Telas, testes com transporte falso e capturas.

**12. Pronto quando.**

- caixa de 100 x 50 com zero a 250 num curso de 300: passa 50 mm, e nenhum comando é enviado;
- a ordem dos arquivos do exemplo 555 é a do cabeçalho;
- trocar sem confirmar o Z não libera;
- arquivo de outro programa funciona como hoje.

**13. Parar e perguntar.** Se faltar algo no contrato.

**14. Referências.** `docs/CONTRATO_GCODE.md`.
