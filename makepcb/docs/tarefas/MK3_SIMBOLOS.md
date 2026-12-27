# MK3: editor de símbolo

**1. Contexto.** Dá para criar componente com encapsulamento próprio, mas o símbolo do esquema sai genérico.

**2. Finalidade.** Esquema que se lê.

**3. Requisitos atendidos.** `ARCHITECTURE.md`, "Próximos passos".

**4. Entradas.** Editor de componentes atual; `componentes_pcb.json`.

**5. Especificação.**

- Linha, retângulo, arco, texto e pino com nome, número e tipo (entrada, saída, alimentação, passivo).
- **Começar pronto:** caixa com os pinos do componente, já arrumados: alimentação em cima, terra embaixo, entradas à esquerda, saídas à direita.
- Conferir: todo terminal tem pino, nenhum número repetido, pinos na grade.

**Interface.** Símbolo e encapsulamento lado a lado. Pino sem par fica laranja nos dois. Prévia no tamanho em que aparece no esquema.

**Estados:** automático; editado; pino faltando; repetido; fora da grade; em uso (diz em quais projetos abertos muda).

**6. Interfaces.** Biblioteca antiga ganha o símbolo automático.

**7. Procedimento.** Símbolo automático; editor; conferência.

**8. Decisões.** Automático primeiro: resolve a maioria sem desenhar.

**9. Proibido.** Mudar componente da biblioteca que acompanha o programa; oferecer uma cópia.

**10. Riscos.** CI com muitos pinos: dividir em partes fica para depois.

**11. Resultado esperado.** Editor, testes e capturas.

**12. Pronto quando.**

- um CI de 14 terminais sai com símbolo legível sem nenhum desenho;
- número repetido impede salvar, com o pino marcado;
- o esquema de exemplo não muda.

**13. Parar e perguntar.** Não há.

**14. Referências.** `makepcb_library.pas`.
