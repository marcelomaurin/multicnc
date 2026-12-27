# SC3: o SSC dentro da suíte

**1. Contexto.** Hoje ele abre sozinho e em português, com botões crus. O ciclo do firmware precisa abri-lo já na placa certa, sem conectar por conta própria.

**2. Finalidade.** Da gravação à resposta da placa sem procurar porta nem velocidade.

**3. Requisitos atendidos.** S1; FW4, FW5 e FW6.

**4. Entradas.** SC2; `TSuiteLauncher`, `ReadSuiteContext`; FW6 para a conferência.

**5. Especificação.**

- Parâmetros: `--port COM5 --baud 9600 --protocol <arquivo> --capture <arquivo>`. Preenchem a tela e **não conectam**.
- Registro na suíte e na bandeja, com ícone, no grupo Conferir. É pasta comum: avisar antes.
- A conferência e a conversa em balões da FW6 são o mesmo componente usado no MNote2, e não uma cópia.
- Resultado em `<projeto>.serial-result.json`, com origem **placa real**.
- Controles, cores e os 11 idiomas da suíte.

**Interface.** Cabeçalho com a placa e o programa: "Semáforo, programa de 27/12 01:40". Um botão cheio: **Conectar na COM5**. Antes de conectar, a frase: "Conectar pode reiniciar a placa". Depois: a conversa, com os avisos junto. Topo: "Respondeu às 12 mensagens".

**Estados:** aberto pela suíte; sozinho; porta não existe mais (sugere as atuais); ocupada, com o nome do programa; conectado; roteiro rodando; passou; não passou; placa diferente da esperada.

**6. Interfaces.** O MNote2 e o MultiProject leem só os arquivos, sem conversar com o SSC.

**7. Procedimento.** Parâmetros com teste; registro; tela; resultado.

**8. Decisões.** Quem abre a porta é a pessoa, sempre.

**9. Proibido.** Conectar por parâmetro. Enviar roteiro sem mostrar o que vai.

**10. Riscos.** Fechar o SSC antes de gravar: a porta precisa estar livre, e a FW4 avisa.

**11. Resultado esperado.** SSC na suíte, testes e capturas.

**12. Pronto quando.**

- abrir com todos os parâmetros não abre a porta, provado com porta falsa;
- o roteiro do dimmer passa na porta falsa e gera o resultado que o MultiProject aceita;
- o seletor de idioma muda a janela inteira;
- sem parâmetros, funciona como o original.

**13. Parar e perguntar.** Ensaio com placa real: é com o usuário.

**14. Referências.** `mnote2/docs/tarefas/README.md`.
