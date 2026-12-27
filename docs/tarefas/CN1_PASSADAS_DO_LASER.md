# CN1: descida entre passadas do laser

**1. Contexto.** `TransformGCodeForLaser` (`src/core/multicnc_laser_config.pas`) grava, entre passadas, `G91 G0 Z-0.500 G90` **na mesma linha**. G90 e G91 são do mesmo grupo de modos, e o GRBL recusa a linha com `error:21`. Achado pelo Claude lendo o código, em 27/12/2026; não foi visto numa máquina.

**2. Finalidade.** A segunda passada tem de sair na altura certa, ou o trabalho para no meio com a peça já cortada pela metade.

**3. Requisitos atendidos.** `docs/CONTRATO_GCODE.md`; regra de um comando de cada grupo por linha.

**4. Entradas.** `TLaserSettings.PassZStep`, `PassPauseMS`; analisador e validador do MultiCNC.

**5. Especificação.**

- Três linhas: `G91`, `G0 Z-0.500`, `G90`. O `G90` sai sempre, mesmo se o passo for zero no meio do caminho.
- Laser desligado (`M5` ou `S0`) antes de descer e antes da pausa.
- Se o programa original estava em `G91`, devolver o modo dele.
- Conferir que o total de descidas não passa do curso conhecido; sem curso conhecido, avisar.
- No fim, voltar à altura do começo, com o laser desligado e **por cima**: decisão a confirmar na revisão.
- Procurar o mesmo erro no resto: `grep` por `G91` e `G90` na mesma linha em todo o repositório.

**Interface.** Ao lado de "Passadas", um resumo: "3 passadas, desce 0,5 mm entre elas, 1,0 mm no total". A prévia do G-code mostra a troca de passada.

**Estados:** uma passada (nada muda); várias sem descida; várias com descida; com pausa; programa em modo relativo.

**6. Interfaces.** LaserArt e LaserPCB usam uma passada e não são afetados: provar.

**7. Procedimento.** Teste que falha hoje; conserto; varredura; tela.

**8. Decisões.** Linhas separadas, e não coordenada absoluta: a altura inicial é do usuário.

**9. Proibido.** Testar em máquina. Mudar potência ou velocidade.

**10. Riscos.** Interromper no meio do `G91` deixaria a máquina em modo relativo: conferir **Parar**.

**11. Resultado esperado.** Conserto, teste e o antes e depois.

**12. Pronto quando.**

- nenhuma linha gerada tem dois comandos do mesmo grupo, conferido por um teste que lê a saída;
- 3 passadas de 0,5: a soma dos Z relativos é -1,0 antes da volta;
- com uma passada, a saída é idêntica à de hoje;
- parar no meio termina com `G90` e `M5`.

**13. Parar e perguntar.** Sobre a volta à altura inicial, **antes** de enviar.

**14. Referências.** `multicnc_gcode_compat`, BUG-010.
