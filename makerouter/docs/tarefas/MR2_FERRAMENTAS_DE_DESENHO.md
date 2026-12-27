# MR2: soldar, subtrair, afastar, alinhar e repetir

**1. Contexto.** O MakeRouter precisa delas, e o LaserArt também (lista "Falta / ideias"). O núcleo tem as contas (`MRUnion`, `MRDifference`, `MRIntersect`, `MROffset`), sem botão.

**2. Finalidade.** Letras que se tocam viram um corte só. Encaixes saem com a folga certa.

**3. Requisitos atendidos.** Fase 2 do `TAREFA.md`; plano do LaserArt.

**4. Entradas.** MR1; `src/shared/clipper2`; `makerouter_clip.pas`.

**5. Especificação.**

- Contas numa unidade comum, sem tela, usada pelos dois programas. É mudança em `src/shared`: **avisar antes**, no `AGENTS.md`.
- **Soldar, subtrair, interseção:** com duas ou mais formas. Na subtração, a primeira escolhida fica, e a tela mostra qual é.
- **Afastar:** distância para dentro ou para fora, canto redondo ou vivo, manter a original.
- **Alinhar e distribuir:** entre si ou com a chapa.
- **Repetir:** grade e círculo, com quantidade e espaço.
- **Compensação do corte (LaserArt):** metade da largura do raio para fora no contorno e para dentro no furo.
- O resultado vira contorno livre. Retângulo com medidas deixa de ser retângulo, e o programa avisa antes: "Depois de soldar, a largura não se edita mais por número".

**Interface.** Faixa de ferramentas que aparece ao escolher duas ou mais formas, com ícone **e** nome. **Prévia ao passar o mouse**, antes de clicar. Medidas digitadas mudam a prévia na hora.

**Estados:** uma forma só (apagado, com o motivo); prévia; resultado vazio ("As formas não se tocam"); contorno aberto ("Feche o contorno primeiro"); afastamento que faz a forma sumir.

**6. Interfaces.** Percurso que usava a forma passa a usar o resultado, marcado para recalcular.

**7. Procedimento.** Unidade comum e testes; MakeRouter; LaserArt; compensação.

**8. Decisões.** Uma conta só para os dois programas.

**9. Proibido.** Mudar formas sem mostrar antes.

**10. Riscos.** Contorno com milhares de pontos: simplificar com 0,01 mm.

**11. Resultado esperado.** Unidade, botões nos dois e testes.

**12. Pronto quando.**

- dois quadrados de 20 mm sobrepostos em 10 x 20: soldar dá 600 mm², subtrair 200, interseção 200;
- afastar 2 mm para fora, canto redondo: `20² + 4·20·2 + π·2² = 572,57 mm²`, com erro menor que 0,1%;
- quadrado de 20 com raio de 0,2 mm sai de 20,2 no desenho do corte e mede 20 na peça;
- Ctrl+Z desfaz num passo.

**13. Parar e perguntar.** Se a mudança em `src/shared` afetar o RouterPCB ou o LaserPCB.

**14. Referências.** `laserart_geom.pas` (`OffsetPath`), para substituir.
