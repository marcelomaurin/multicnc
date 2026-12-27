# LA2: texto em arco e em contorno

**1. Contexto.** Está em "Ferramentas futuras" no plano. Hoje o texto é sempre reto.

**2. Finalidade.** Medalha, tampa, chaveiro e logotipo redondo.

**3. Requisitos atendidos.** Plano do LaserArt.

**4. Entradas.** `laserart_fontoutline.pas`; `laserart_geom.pas`; MR2.

**5. Especificação.**

- Texto em arco: raio, posição, por cima ou por baixo, para dentro ou para fora.
- Texto seguindo uma forma escolhida: círculo, elipse, retângulo arredondado ou caneta.
- Cada letra é colocada pelo centro da sua largura e girada; a letra **não** entorta. Opção à parte para dobrar a letra.
- Continua editável: mudar a palavra ou a forma refaz.

**Interface.** Escolher o texto e a forma, clicar em **Texto na forma**. Uma alça corre o texto pela linha. **Cabe?** O programa mostra quanto sobra ou passa e oferece **Ajustar ao espaço**.

**Estados:** cabe; passa do fim (letras em vermelho, com o botão de ajuste); curva fechada demais (letras se tocam); forma apagada (o texto fica onde estava e avisa).

**6. Interfaces.** Campo novo e opcional no `.lart`; quem não o conhece vê o contorno guardado.

**7. Procedimento.** Posição das letras com teste; arco; forma; alça; ajuste.

**8. Decisões.** Letra rígida por padrão: é o que se espera de um carimbo.

**9. Proibido.** Converter em contorno sem volta.

**10. Riscos.** Fonte com ajuste entre letras: medir pela distância real.

**11. Resultado esperado.** Ferramenta, testes e capturas.

**12. Pronto quando.**

- 12 letras iguais num círculo ficam a 30 graus, com erro menor que 0,1;
- o texto medido na linha de base tem o mesmo comprimento do reto, a 1%;
- mudar o raio refaz sem perder a fonte;
- Ctrl+Z num passo.

**13. Parar e perguntar.** Não há.

**14. Referências.** MR3, que usa o mesmo contorno de fonte.
