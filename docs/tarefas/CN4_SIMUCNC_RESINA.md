# CN4: impressora de resina no SimuCNC

**1. Contexto.** O MultiSlicer gera resina e o MultiCNC envia pela rede. Não há como ensaiar o envio sem a impressora ligada.

**2. Finalidade.** Testar o caminho todo sem gastar resina nem travar a máquina.

**3. Requisitos atendidos.** Fila de espera do `AGENTS.md`; `docs/IMPRESSORAS_RESINA.md`.

**4. Entradas.** `multicnc_resin_net.pas`, `multicnc_resin_job.pas`; simulador atual.

**5. Especificação.**

- Um equipamento falso **na própria máquina** (`127.0.0.1`), que responde como a impressora conforme o que o `multicnc_resin_net` usa. O que não se sabe do protocolo fica como "não imitado".
- Recebe o arquivo, confere tamanho e impressão, abre e mostra camada, exposição, subida e tempo.
- Defeitos à escolha: rede lenta, cai no meio, sem espaço, arquivo de outro modelo, ocupada.
- Nunca aparece como impressora de verdade: "Simulador" no nome.

**Interface.** Cuba e plataforma de lado, com a peça crescendo de cabeça para baixo; a camada acesa ao lado. Correr o tempo até 100 vezes. Defeito ativo sempre visível.

**Estados:** esperando; recebendo; pronta; imprimindo; pausada; caiu; arquivo recusado, com o motivo; terminada.

**6. Interfaces.** O MultiCNC não muda para falar com o simulador.

**7. Procedimento.** Protocolo com teste; recepção; tela; defeitos.

**8. Decisões.** Só na própria máquina, sem abrir para a rede.

**9. Proibido.** Dizer que imita um modelo real por inteiro. Enviar para impressora de verdade.

**10. Riscos.** Protocolo descoberto por tentativa: marcar o que é certeza e o que é suposição.

**11. Resultado esperado.** Simulador, testes e capturas.

**12. Pronto quando.**

- o MultiCNC envia um arquivo e recebe "pronto" sem mudança no código dele;
- cair a 50% é tratado pelo MultiCNC sem dizer que enviou;
- o tempo calculado bate com o do MultiSlicer, a 2%;
- nenhum endereço além de `127.0.0.1` é usado.

**13. Parar e perguntar.** Modelo de impressora a imitar primeiro.

**14. Referências.** `docs/IMPRESSORAS_RESINA.md`.
