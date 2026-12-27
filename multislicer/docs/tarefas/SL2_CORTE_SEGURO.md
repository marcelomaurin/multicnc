# SL2: o corte que sempre fecha a peça

**1. Contexto.** `SplitMeshAxis` corta por um plano e tenta tampar. Não tem teste. Compara vértices com tolerância fixa de 0,00001 mm, e furo dentro do contorno é o caso mais difícil.

**2. Finalidade.** Uma parte com buraco invisível fatia errado e só se descobre na impressão.

**3. Requisitos atendidos.** `PLANO_FRAGMENTACAO_3D.md`, seção "Algoritmo geométrico exigido".

**4. Entradas.** `multislicer_fragment.pas`; `multislicer_meshcheck`, já testado.

**5. Especificação.**

- Conferir a peça antes: aberta, com aresta de três faces, normais trocadas. Dizer o que há, onde, e se dá para continuar.
- Tolerância conforme o tamanho da peça.
- Vértice em cima do plano é tratado de um jeito só nas duas metades.
- Contornos: externo, furo e ilha dentro do furo, com o sentido certo da tampa.
- Depois do corte, conferir **cada parte** com a mesma rotina: fechada, volume positivo. A soma dos volumes tem de bater com a original.
- Não fechou: nenhum arquivo é gravado, e a tela mostra o lugar.

**Interface.** A mensagem diz a causa e a saída: "A peça tem 3 buracos perto da base. **Mostrar** / **Tentar fechar**". O lugar pisca uma vez na vista e fica marcado.

**Estados:** conferindo; peça boa; defeito que não atrapalha; defeito que impede; plano que só encosta; cortado.

**6. Interfaces.** A assinatura de `SplitMeshAxis` continua.

**7. Procedimento.** Testes com peças conhecidas; tolerância; contornos; conferência; mensagem.

**8. Decisões.** Conferir a saída sempre, mesmo com a peça boa.

**9. Proibido.** Gravar parte aberta, ou avisar só no registro.

**10. Riscos.** Plano coincidente com uma face inteira: deslocar 0,001 mm e avisar.

**11. Resultado esperado.** Corte provado e testes.

**12. Pronto quando.**

- cubo de 20 no meio: duas partes fechadas de 4.000 mm³;
- cubo de 20 com furo passante de 10: a soma dá `8000 - π·25·20 = 6429,2 mm³`, a 0,5%, e cada tampa tem um furo;
- tubo dentro de tubo fecha certo;
- peça aberta de propósito é recusada, com o número de buracos;
- cortar em 50 posições seguidas, passando por vértices, nunca abre.

**13. Parar e perguntar.** Se uma peça real do usuário não fechar.

**14. Referências.** `multicad_csg.pas`, como referência.
