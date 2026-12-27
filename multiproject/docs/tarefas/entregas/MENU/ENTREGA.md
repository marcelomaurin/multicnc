# Menu do MultiProject (27/12/2026)

Pedido do usuário: "um menu suspenso, com Projetos (Novo, Abrir, Salvar, Salvar como), Tarefas (Buscar, Nova), Sobre, Sair. No botão novo, incluir a opção Assistido por IA, tradicional."

- **Projetos:** Novo (Assistido por IA, Tradicional), Abrir, Salvar, Salvar como.
- **Tarefas:** Buscar (Ctrl+F) e Nova.
- **Sobre** e **Sair**, direto na barra.
- O botão **Novo** da lateral abre as mesmas duas opções. Ctrl+N abre a janela que explica cada uma.
- "Tradicional" é o modo que se chamava Manual. No arquivo continua `mode: manual`.

| Antes | Agora |
|---|---|
| IA > Novo projeto com a IA | Projetos > Novo > Assistido por IA |
| IA > Gerar tarefas com IA, O que faço agora? | Tarefas |
| IA > Configurar IA | Projetos |
| Arquivo local > Salvar cópia em arquivo | Projetos |
| Nuvem (opcional) | Projetos > Nuvem |
| Exibir | Tarefas > Exibir |

**Salvar como** passa a trabalhar no arquivo novo. **Salvar cópia** grava outro e continua no atual.

**Buscar** olha código, nome, descrição, notas e ferramenta, sem ligar para maiúscula ou acento, e mostra a tarefa mesmo que o filtro da vista a esconda.

Testes no Linux: `ui` (404), `i18n` (470, 11 idiomas), e os menus abertos com o mouse no programa. Não ensaiado no Windows. A janela de salvar do sistema não foi exercitada pelo teste.
