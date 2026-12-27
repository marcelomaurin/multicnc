# AS1: desfazer e refazer

**1. Contexto.** Não existe desfazer. Excluir um componente ou arrastar sem querer não tem volta, a não ser abrir de novo.

**2. Finalidade.** Poder experimentar. Montar é tentativa e erro.

**3. Requisitos atendidos.** `MA-P` do `TAREFA.md` (comandos com desfazer).

**4. Entradas.** `TAssemblyProject.SaveToJSON` e `LoadFromJSON`; `third_party/chatgpt/AIProjectCore/aiundohistory.pas`.

**5. Especificação.**

- Fotos do projeto antes e depois, pela biblioteca. **Não** criar outro histórico.
- Um gesto é um passo: arrastar inteiro, unir, inserir, excluir com os fios e relações que saem junto, editar propriedades, mover etapa do manual.
- Guardar seleção, câmera e etapa aberta, para a pessoa ver o que voltou.
- A marca de "alterado" volta a limpo se a pessoa desfizer até o ponto salvo.

**Interface.** Botões na barra e Ctrl+Z, Ctrl+Y. A dica diz o que será desfeito: "Desfazer: unir Motor e Suporte". Botão apagado quando não há nada.

**Estados:** nada a desfazer; vários passos; no meio de um arraste (Esc cancela); simulando movimento (para antes); arquivo recém-aberto (histórico limpo).

**6. Interfaces.** `.massembly` não muda.

**7. Procedimento.** Histórico com teste; ligar cada comando; interface.

**8. Decisões.** Fotos do JSON: simples, e o arquivo é pequeno.

**9. Proibido.** Desfazer durante o arraste, deixando meia mudança.

**10. Riscos.** Montagem grande: limitar por memória, e não só por quantidade.

**11. Resultado esperado.** Histórico, testes de cada comando e a captura.

**12. Pronto quando.**

- 20 ações diferentes, 20 desfazer: o JSON final é idêntico ao inicial, byte a byte;
- 20 refazer devolvem o último;
- excluir uma peça com 2 fios e 1 união volta tudo num passo;
- desfazer até o salvo tira a marca de alterado.

**13. Parar e perguntar.** Se alguma ação mudar arquivo no disco.

**14. Referências.** `multiproject_document.pas` (`BeginChange` e `EndChange`).
