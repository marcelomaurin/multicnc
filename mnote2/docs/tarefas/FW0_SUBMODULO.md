# FW0: o MNote2 da suíte como submódulo

**1. Contexto.** Hoje `mnote2/` é uma cópia dos arquivos dentro do multicnc, feita na M1, sem o histórico do original. O usuário quer outra coisa (27/12/2026): **um submódulo, ligado a um repositório próprio que seja um derivado do MNote2**, com as atualizações mantidas nele.

**2. Finalidade.** O MNote2 da suíte evolui com histórico próprio, recebe as melhorias do original e não mexe nele.

**3. Requisitos atendidos.** Decisão do usuário, 27/12/2026.

**4. Entradas**

- **Um repositório novo no GitHub, criado pelo usuário.** O GitHub não deixa fazer o derivado automático dentro da mesma conta; por isso é um repositório novo que recebe o histórico do MNote2. Nome sugerido: `MNote2-suite`.
- O original, só para leitura: `marcelomaurin/MNote2`, ramo `master`.
- A pasta `mnote2/` atual, com as mudanças da M1 e da M2.

**5. Especificação**

| Peça | Como fica |
| --- | --- |
| Repositório novo | Histórico do original e, por cima, as mudanças da suíte. Ramo principal `main` |
| Ligação com o original | Remoto `original`, só de leitura |
| `mnote2/` no multicnc | Submódulo apontando para um commit do repositório novo |
| Mudança feita para a suíte | Vai para o repositório novo; depois o multicnc passa a apontar para ela |
| Novidade do original | Trazida por junção (`merge`), nunca por cópia de arquivos |

- A cópia atual incluiu cerca de 30 arquivos que o original ainda não tinha no GitHub. A diferença entre a cópia e o commit de partida entra como um primeiro commit, com isso escrito.
- `docs/TRAZER_DO_ORIGINAL.md`, no repositório novo: os comandos, o que conferir e quem decide em conflito.
- Quem baixa o multicnc precisa de `git clone --recurse-submodules`; quem já tem, de `git submodule update --init`. Escrever no README principal.
- Fluxos do GitHub que usarem `mnote2/`: `submodules: true` no `checkout`.
- Sem o submódulo baixado, o resto da suíte compila, e a mensagem diz o comando que falta.

**Interface.** Nenhuma mudança no programa. Em **Sobre**, mostrar "MNote2 da MultiSuite" e o commit.

**6. Interfaces.** O caminho `mnote2/` não muda, então as outras fichas continuam valendo.

**7. Procedimento**

1. Trazer o histórico do original para o repositório novo.
2. Aplicar a diferença da cópia atual e compilar.
3. Rodar os testes da M1 e da M2 lá.
4. No multicnc, num só commit, tirar a pasta e pôr o submódulo.
5. Baixar tudo do zero numa pasta vazia e compilar.

**8. Decisões.** Repositório próprio, e não um ramo dentro do MNote2: o original fica separado e intocado.

**9. Proibido.** Enviar qualquer coisa ao repositório original. Reescrever histórico. Apagar a pasta antes de o repositório novo estar completo e provado.

**10. Riscos.** Arquivo com senha no histórico do original: procurar antes de enviar e, se achar, **parar**. Enviar primeiro o multicnc e depois o MNote2 deixa um apontamento quebrado: a ordem é MNote2 e só então multicnc.

**11. Resultado esperado.** Repositório novo, submódulo, README e o guia de atualização.

**12. Pronto quando**

- um clone novo, com submódulos, compila o MNote2 e passa nos testes da M1 e da M2;
- a pasta antes e depois tem os mesmos arquivos, conferidos por SHA-256;
- uma mudança de teste no original é trazida pela junção numa cópia, sem perder as da suíte;
- o repositório original não recebeu nenhum envio.

**13. Parar e perguntar.** Enquanto o repositório novo não existir, e se aparecer senha no histórico.

**14. Referências.** Tarefa M1, no `AGENTS.md`.
