# CN2: registro de 24 horas e a lista em dia

**1. Contexto.** O registro de cada sessão existe, mas vai para uma pasta temporária com nome sem sentido e não é limpo nem reunido (BUG-016). E `bugs.md` pede consertos já feitos.

**2. Finalidade.** Quando algo dá errado na oficina, achar o que aconteceu.

**3. Requisitos atendidos.** BUG-011, BUG-012 e BUG-016.

**4. Entradas.** `Trace`, em `multicnc_session.pas`.

**5. Especificação.**

- Pasta do usuário, arquivo por dia: `2026-12-27_CNC3018.log`. Guardar 24 horas, medidas ao abrir e a cada hora; o arquivo de um trabalho em andamento nunca é apagado.
- **Exportar as últimas 24 horas:** um arquivo com máquina, versão, configuração `$$`, comandos e respostas. Senha de rede fora.
- Marcos fáceis de achar: conectou, começou, pausou, alarme, fim.
- BUG-011: comentário não vai para a placa, e a contagem de linhas da tela continua certa.
- Conferir cada item de `bugs.md` no código e corrigir a tabela e a prioridade. BUG-008 (Klipper) fica como decisão do usuário.

**Interface.** Em Diagnóstico: linha do tempo com os marcos, busca, e **Exportar 24 horas**. Depois de alarme: "Parou na linha 214. **Ver o que aconteceu**".

**Estados:** vazio; conectado; alarme; disco cheio (avisa uma vez e não para o trabalho); exportando.

**6. Interfaces.** O texto do registro não muda de formato.

**7. Procedimento.** Pasta e limpeza com relógio falso; marcos; exportação; BUG-011; lista.

**8. Decisões.** 24 horas, como o usuário pediu.

**9. Proibido.** Gravar no disco atrasando o envio: usar fila.

**10. Riscos.** Relógio do computador mudando para trás.

**11. Resultado esperado.** Registro, testes e `bugs.md` atualizado.

**12. Pronto quando.**

- com relógio falso, some o que tem 25 horas e fica o que tem 23;
- 100 mil linhas não atrasam o envio simulado em mais de 1%;
- a exportação não contém a senha usada no teste;
- comentário nenhum é transmitido, e o programa termina no número certo de linhas.

- HALOT: em `src/core/multicnc_resin_net.pas`, a resposta do `START_PRINT` é lida, e "Impressão iniciada" só aparece quando a impressora confirma; recusa mostra o motivo. Provar com o simulador HALOT-R6 do SimuCNC, sem equipamento real (achado em 27/12/2026). **Adiantado em 28/12/2026** para quem está no SimuCNC, junto com o `SIGPIPE` no Linux: ver `AGENTS.md`, recado de 28/12, 9h50.

**13. Parar e perguntar.** Klipper: faz parte ou não?

**14. Referências.** `docs/bugs.md`.
