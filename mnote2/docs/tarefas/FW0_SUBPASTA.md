# FW0: o MNote2 da suíte, numa subpasta

**1. Contexto.** Decisão do usuário em 27/12/2026: o MNote2 da suíte é um derivado do MNote2 original e fica **numa subpasta do multicnc**, a `mnote2/`, que já existe desde a M1. Não há repositório separado nem submódulo.

**2. Finalidade.** As mudanças da suíte ficam aqui, e as melhorias do original continuam chegando, sem cópia por cima e sem mexer nele.

**3. Requisitos atendidos.** "As atualizações você mantém nele", 27/12/2026.

**4. Entradas.** Pasta `mnote2/`, com as mudanças da M1 e da M2; o original, `marcelomaurin/MNote2`, ramo `master`, **só para leitura**.

**5. Especificação**

- `mnote2/ORIGEM.md`: repositório, commit do original que serviu de base, data de cada atualização trazida e a lista das mudanças que são só da suíte, com o motivo.
- A cópia da M1 trouxe cerca de 30 arquivos que ainda não estavam no GitHub. Achar o commit mais próximo e listar esses arquivos à parte.
- **Trazer novidades do original:** pegar só a diferença entre o commit-base e o novo, e aplicar na subpasta com junção de três lados:
  `git diff <base>..<novo> --binary` no original, e `git apply --3way --directory=mnote2` aqui.
- Fora sempre: `.git`, `bin/`, `lib/`, `*.exe`, `*.deb`, instaladores, `*_conexao.con` e qualquer arquivo com senha.
- Conflito: a mudança da suíte e a do original aparecem lado a lado na entrega, e o Claude responde. Nunca escolher em silêncio.
- Cada atualização é um envio só dela, com os testes da M1 e da M2 rodados.
- Script pequeno em `mnote2/tools/`, que mostra o que viria **antes** de aplicar.

**Interface.** Em **Sobre**: "MNote2 da MultiSuite, com base no MNote2 de 24/12/2026". Nada mais muda.

**6. Interfaces.** O caminho `mnote2/` não muda.

**7. Procedimento.** Achar a base; escrever `ORIGEM.md`; script com teste numa cópia; primeira atualização, se houver novidade.

**8. Decisões.** Subpasta comum: quem baixa o multicnc recebe tudo, sem comando a mais.

**9. Proibido.** Enviar qualquer coisa ao original. Copiar a pasta inteira por cima. Trocar por submódulo.

**10. Riscos.** Final de linha diferente entre Windows e Linux faz tudo parecer mudado: comparar ignorando isso antes de aplicar.

**11. Resultado esperado.** `ORIGEM.md`, script e, se houver, a primeira atualização.

**12. Pronto quando**

- `ORIGEM.md` explica cada arquivo diferente do original;
- numa cópia, uma mudança de teste no original chega sem perder o `--file` nem a compilação de firmware;
- rodar o script duas vezes não aplica nada na segunda;
- os testes da M1 e da M2 passam.

**13. Parar e perguntar.** Se não der para achar o commit-base, ou se aparecer senha.

**14. Referências.** Tarefa M1, no `AGENTS.md`.
