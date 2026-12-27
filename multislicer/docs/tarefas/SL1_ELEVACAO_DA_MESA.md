# SL1: provar a elevação da mesa

**1. Contexto.** `PrintStartZ` desloca a impressão para cima em máquinas com a mesa acima do zero. Está no código sem nenhum teste. Um erro aqui faz o bico raspar a mesa ou imprimir no ar. O `test_fdm_catalog` também falha no Linux.

**2. Finalidade.** Confiar no número antes de encostar o bico.

**3. Requisitos atendidos.** Extensão de 17/10, no `PLANO_TAREFAS.md`.

**4. Entradas.** `multislicer_printers.pas`, `multislicer_pipeline.pas`; `test_modern_slicer.lpr`.

**5. Especificação.**

- Teste: com 0, o G-code é idêntico ao de antes. Com 3 e primeira camada de 0,20, a peça começa em Z = 3,20.
- Conferir **todos** os Z: camada, suporte, base, saia, subida antes de viajar, partida, fim e a caixa `MS-BOUNDS`.
- O modelo de partida da pessoa não é deslocado; o programa mostra os Z dele e avisa se algum ficar abaixo da mesa.
- Altura útil = altura da máquina menos a elevação.
- Perfil antigo sem o campo vale 0; projeto e troca de máquina guardam o valor.
- `test_fdm_catalog.lpr`, linha 40: `Abs(C[...].FilamentDia-2.85)<1E-9`. É precisão do Linux, e não defeito do programa.

**Interface.** O campo diz o que faz, com um desenho de lado: zero da máquina, mesa e bico. "Deixe 0 se o sensor ou o ajuste de Z já resolvem isso." Diferente de 0, um aviso fixo na etapa 7: "Impressão elevada em 3 mm".

**Estados:** zero; positivo; negativo (recusado, com o motivo); alto demais para a peça; perfil antigo.

**6. Interfaces.** Chave `print_start_z` e `MS-PRINT-START-Z` não mudam.

**7. Procedimento.** Testes primeiro; consertos; tela.

**8. Decisões.** Mostrar o aviso sempre que não for zero: esquecer ligado é o perigo.

**9. Proibido.** Dizer que foi provado na máquina.

**10. Riscos.** Compensar duas vezes: no programa e no firmware.

**11. Resultado esperado.** Testes, desenho e capturas.

**12. Pronto quando.**

- os dois casos acima passam, com e sem base e suporte;
- nenhum movimento abaixo da elevação depois da partida;
- 10 de 10 testes de console;
- a prévia e o arquivo mostram o mesmo Z.

**13. Parar e perguntar.** Antes de qualquer ensaio na impressora: é com o usuário.

**14. Referências.** `docs/CONTRATO_GCODE.md`.
