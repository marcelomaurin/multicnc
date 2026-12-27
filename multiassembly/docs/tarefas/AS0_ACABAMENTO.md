# AS0: a tela inteira, sem nada por cima

**1. Contexto.** Na captura de hoje, em 1360 x 880, o botão **Gerar Manual & BOM** cobre a mensagem do rodapé. "3D Ór…", "Super…", "Ajust…" e "Salvar Alter…" estão cortados, e os botões de pasta são quadrados com reticências. **Validar ERC** e **MultiPhysics** não aparecem.

**2. Finalidade.** A primeira impressão diz se dá para confiar. Mensagem coberta é informação perdida.

**3. Requisitos atendidos.** Guia de interface, seções 3, 8 e 9.

**4. Entradas.** `multiassembly_main.pas`: rodapé (linhas 310 a 326) e barra da vista.

**5. Especificação.**

- Rodapé: a posição dos botões é calculada também na abertura, e não só ao redimensionar. A mensagem termina antes do primeiro botão.
- Largura de todo botão pelo texto. Sem espaço, a barra da vista quebra em duas linhas ou agrupa as vistas numa lista.
- Tirar os símbolos `📁`, `🔄`, `▶`, `⏹` e `✅` do texto: em alguns computadores viram quadrados. Usar os ícones da suíte.
- **Um só botão cheio** no rodapé, conforme a etapa.
- Fundo da vista igual ao do MultiCAD, claro, com opção de escuro. Hoje a peça escura some no marrom.
- Montagem vazia: no centro, "Comece pela base da montagem" e o botão **Escolher peça**.

**Estados:** vazia; com peça; mensagem longa (quebra em duas linhas); 1024 x 768; 150%.

**6. Interfaces.** Nenhum formato muda.

**7. Procedimento.** Capturas de antes; rodapé; barra; símbolos; vazio; capturas de depois.

**8. Decisões.** Corrigir antes de crescer: as próximas tarefas acrescentam botões.

**9. Proibido.** Mudar comportamento ou ordem das etapas.

**10. Riscos.** Texto alemão é uns 30% maior: medir nele.

**11. Resultado esperado.** Código e capturas.

**12. Pronto quando.**

- nenhuma captura tem texto coberto ou com reticências em botão, em português e alemão;
- os três botões do rodapé aparecem em 1024 x 768;
- os quatro testes atuais passam.

**13. Parar e perguntar.** Se faltar espaço para as seis etapas em 768 px de altura.

**14. Referências.** `multiproject/docs/tarefas/entregas/MA00/`, que resolveu o mesmo no MultiProject.
