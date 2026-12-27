# PF1.0: testes de tela e de placa no Linux

**1. Contexto.** Duas falhas achadas na PF0. Responde à dúvida D2 do `AGENTS.md`.

**2. Finalidade.** A PF1 só pode ser provada com o fluxo do GitHub aprovado. Um teste que para no meio esconde os defeitos que vêm depois.

**3. Requisitos atendidos.** Regra dos testes, no `AGENTS.md`.

**4. Entradas.** [Base Linux](entregas/PF0/base_linux/README.md).

**5. Especificação**

| Arquivo | Mudança |
| --- | --- |
| `tests/test_board_faults.lpr` | `R` deixa de ser constante e passa a ser achada subindo as pastas a partir do executável, como em `test_samples.lpr`, linhas 104 a 107 |
| `tests/test_wizard_ui.lpr` | `{$IFDEF UNIX}cthreads,{$ENDIF}` antes de `Interfaces` |
| `tests/test_board_ui.lpr`, `tests/test_document_ui.lpr` | A mesma linha, porque abrem a mesma janela |
| Datas mostradas ao usuário em `src/` | `dd"/"mm"/"yyyy`, com as barras entre aspas |

A última linha é um defeito **do programa**. Com `cthreads`, o Claude rodou o `test_wizard_ui` numa cópia: 278 de 291 passam. As 13 falhas são "relatorio com data, descricao e imagem". A causa provável é a data: `dd/mm/yyyy` sem aspas usa o separador do sistema, e as telas do Linux mostram "27-12-2026". Confirme com o teste.

**Interface.** A data aparece com barras em qualquer computador. Nada mais muda.

**6. Interfaces.** Data gravada em arquivo não muda de formato. Se a mesma função servir para gravar e mostrar, separe.

**7. Procedimento.** Um envio com os três testes; ler o fluxo; um envio com as datas.

**8. Decisões.** Corrigir o programa, e não a expectativa do teste.

**9. Proibido.** Tirar verificação, aceitar as duas formas de data no teste ou mudar o verificador da suíte.

**10. Riscos.** O fluxo **Suite CI** compila os testes de tela, mas pode não rodá-los. Veja no registro; se não rodar, peça ao Claude para executar e diga isso na entrega.

**11. Resultado esperado.** Três testes corrigidos e as datas.

**12. Pronto quando** `test_board_faults` passa pelo verificador, com 25 verificações; `test_wizard_ui` termina com 291 de 291; os outros testes continuam iguais.

**13. Parar e perguntar.** Se as 13 falhas não forem a data.

**14. Referências.** `tools/verify_suite.py`.
