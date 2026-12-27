# LP2: várias placas no material, pela forma real

**1. Contexto.** A arrumação usa a caixa de cada placa. Placa redonda ou em L desperdiça material.

**2. Finalidade.** Menos sobra de fenolite.

**3. Requisitos atendidos.** `docs/PENDENCIAS.md`: "nesting por polígonos".

**4. Entradas.** `laserpcb` (arrumação atual, travas e áreas proibidas); `clipper2`; `multicam_nesting.pas`, a comparar antes.

**5. Especificação.**

- Contorno real com a folga; girar de 90 em 90, ou livre se a pessoa deixar. Nunca espelhar.
- Respeitar travas, áreas proibidas e margem.
- Tempo limite de 10 s, mostrando a melhor até ali.
- **Quantas cabem?** Preencher o material com cópias.

**Interface.** Prévia com as peças se arrumando e o aproveitamento: "62% usado, cabem 9". **Usar esta** e **Voltar**. Peça que não coube vai para uma lista ao lado.

**Estados:** cabe; não cabe tudo; peça maior que a mesa; travada; calculando, com **Parar e usar**; empate com a arrumação atual.

**6. Interfaces.** Usa as posições que já existem no projeto.

**7. Procedimento.** Comparar com o que há no MultiCAM; conta com teste; tela.

**8. Decisões.** Nunca pior que a arrumação por caixa: calcula as duas e fica com a melhor.

**9. Proibido.** Sobrepor. Girar peça com face marcada.

**10. Riscos.** Contorno com furo: não colocar peça dentro, nesta entrega.

**11. Resultado esperado.** Arrumação nova, testes e capturas.

**12. Pronto quando.**

- 4 peças em L encaixam em menos área que pela caixa;
- nenhum par sobreposto nem com folga menor, conferido por conta de área;
- mesma entrada, mesmo resultado;
- em 20 casos sorteados, nunca pior que a atual.

**13. Parar e perguntar.** Se o material tiver sentido de fibra.

**14. Referências.** `laserpcb/docs/POSICIONAMENTO.md`.
