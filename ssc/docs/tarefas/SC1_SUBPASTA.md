# SC1: trazer o SSC para a subpasta

**1. Contexto.** O SSC vive num repositório próprio, com 169 MB, quase tudo executável antigo. A S1 já previa uma cópia em `ssc/`; faltava dizer como.

**2. Finalidade.** A suíte inteira num lugar só, sem perder a ligação com o original.

**3. Requisitos atendidos.** Decisão do usuário, 27/12/2026; tarefa S1.

**4. Entradas.** O repositório público, no commit do README. Dá para fazer pelo GitHub, sem o computador do usuário.

**5. Especificação.**

- Trazer: `src/` (sem `backup/`, `teste.*` e `tela2.pas`, se nada usar), `Felinesrv/`, `escuta/`, `LICENSE`, os README e os ícones.
- **Não trazer:** `bin/`, `instalador/`, `win_bin/`, `.github/`, `*.exe`, `*.deb`, `lib/`.
- `ssc/ORIGEM.md` e atualizações do original como na [FW0 do MNote2](../../../mnote2/docs/tarefas/FW0_SUBPASTA.md): diferença entre dois commits, aplicada por junção. O mesmo script serve aos dois, recebendo a pasta e o endereço.
- O `.lpi` pede os pacotes `openai_input` e `openai_core`. Aqui, usar as pastas das unidades, como os outros programas, para compilar sem instalar pacote. As unidades que faltarem vêm da CHATGPT, idênticas, para `third_party/chatgpt/AISerial` (pasta comum: **avisar antes**).
- `cthreads` ligado no Linux sempre, e não só com uma opção.
- Entrar no **Suite CI** e na lista de programas do verificador.

**Interface.** Nenhuma mudança nesta tarefa. Em **Sobre**: "SSC da MultiSuite, com base no SSC 3.0.0".

**Estados:** sem porta; com porta; como no original.

**6. Interfaces.** O arquivo de preferências `ssc3.ini` continua o mesmo.

**7. Procedimento.** Trazer; compilar; `ORIGEM.md`; script; fluxo.

**8. Decisões.** Subpasta comum: quem baixa o multicnc recebe tudo.

**9. Proibido.** Enviar ao original. Trazer executável.

**10. Riscos.** O `.gitignore` do multicnc pode esconder arquivos necessários: conferir a lista.

**11. Resultado esperado.** `ssc/` compilando no Windows e no Linux.

**12. Pronto quando.**

- `ssc/` tem menos de 5 MB;
- compila no fluxo do GitHub sem pacote instalado;
- abre sem conectar em nada;
- `ORIGEM.md` lista cada arquivo deixado de fora.

**13. Parar e perguntar.** Se uma unidade da CHATGPT não estiver no ramo `main`.

**14. Referências.** `AGENTS.md`, S1.
