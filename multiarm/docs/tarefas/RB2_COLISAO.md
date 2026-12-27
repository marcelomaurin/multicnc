# RB2: não bater em nada conhecido

**1. Contexto.** Hoje só a mesa é conferida. O braço pode bater na caixa, na esteira ou nele mesmo.

**2. Finalidade.** Proteger a máquina e quem está perto. Não substitui a parada de emergência.

**3. Requisitos atendidos.** L05 e L08 de `tasks.md`; C1.

**4. Entradas.** RB1; `multiarm_table.pas`, `multiarm_movecheck.pas`; PF5, para usar a mesma conta de cápsulas.

**5. Especificação.**

- Elos como cápsulas, com margem de 10 mm, editável. Contra objetos da cena, mesa, esteira e o próprio braço.
- Conferir o **caminho**, e não só o destino: o braço vai de um ponto a outro com as juntas andando juntas.
- Na dúvida, recusar. Mensagem: "O antebraço passaria a 3 mm da caixa. Suba 20 mm antes".
- Peça presa na garra entra na conta.
- Vale para movimento manual, alavanca, programa e ensino, no mesmo ponto em que a mesa já é conferida.
- **Não** desviar sozinho nesta entrega: só dizer.

**Interface.** O par que bateria fica vermelho, com a posição do contato em transparência. **Ver o caminho** percorre. Aviso laranja a menos de 30 mm.

**Estados:** livre; perto; bateria; sem bancada ("Só a mesa está sendo conferida", sempre visível); saindo da posição de partida (regra atual do Doctor mantida).

**6. Interfaces.** A recusa usa o mesmo caminho das recusas atuais.

**7. Procedimento.** Conta com teste; caminho; ponto único; tela.

**8. Decisões.** Um só lugar confere tudo.

**9. Proibido.** Botão para ignorar a conferência com o braço real.

**10. Riscos.** Passo grande do caminho pula obstáculo fino: limitar o passo pela margem.

**11. Resultado esperado.** Conferência, testes e capturas.

**12. Pronto quando.**

- caixa no meio de um caminho com destino livre é acusada;
- dois elos paralelos a 25 mm entre eixos, raio 10: folga de 5 mm;
- os movimentos dos exemplos aprovados hoje continuam aprovados;
- a conferência leva menos de 20 ms.

**13. Parar e perguntar.** Se um exemplo do usuário passar a ser recusado.

**14. Referências.** `AGENTS.md`, "MultiArm: correções para o braço real".
