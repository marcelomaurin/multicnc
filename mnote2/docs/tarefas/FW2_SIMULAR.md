# FW2: simular na placa com um clique

**1. Contexto.** O MultiPhysics já roda um `.hex` do ATmega328P sobre a placa, com botões, LEDs e serial. Falta o caminho a partir do editor.

**2. Finalidade.** Achar o erro antes de gravar. Um curto na tela não queima nada.

**3. Requisitos atendidos.** Ciclo do README; tarefa M3.

**4. Entradas.** FW1, M3; `multiphysics/src/ui/multiphysics_boardstation.pas` (`LoadProgram`).

**5. Especificação**

- **Simular na placa** compila se precisar, grava o `firmware.msfw.json` e abre o MultiPhysics nele, pelo lançador da suíte.
- MultiPhysics já aberto com a mesma placa: recarrega o programa, sem abrir outro.
- Voltar: o MultiPhysics grava `<programa>.sim.json` com problemas, instante, componente e a serial recebida. O MNote2 mostra.
- Família que o simulador não roda: o botão continua visível e explica, "A simulação ainda não roda ESP32. Dá para compilar e gravar".

**Interface**

- Um botão só, no rodapé, ao lado de **Compilar**.
- Resultado no painel de saída, no mesmo estilo dos erros: "D1 recebe 109 mA: falta resistor". Clicar abre a peça na placa.
- Tudo certo: "Rodou 10 s sem problema. **Ver no MultiPhysics**".

**Estados:** sem placa ligada ao projeto (oferece escolher); compilando; compilação falhou (não abre o simulador); abrindo; rodando; com problema; sem problema; programa mudou depois da simulação ("Simulado antes da última mudança"); MultiPhysics não instalado.

**6. Interfaces.** O formato do `firmware.msfw.json` não muda.

**7. Procedimento.** Abrir; recarregar; resultado de volta; estados.

**8. Decisões.** O MNote2 não simula nada: usa o que existe.

**9. Proibido.** Dizer que o programa está certo porque a simulação passou. O texto é "sem problema na simulação".

**10. Riscos.** Imagem antiga depois de falha de compilação: conferir a impressão do arquivo.

**11. Resultado esperado.** Ligação nos dois sentidos, com teste.

**12. Pronto quando**

- o semáforo abre no simulador com um clique, e o LED verde acende;
- um erro de propósito no código não abre simulação nenhuma;
- tirar o resistor R2 da placa mostra o aviso de corrente no MNote2;
- mudar o código marca o resultado como antigo.

**13. Parar e perguntar.** Se o MultiPhysics precisar mudar mais do que receber e gravar o resultado.

**14. Referências.** `multiphysics/tests/test_board_ui.lpr`.
