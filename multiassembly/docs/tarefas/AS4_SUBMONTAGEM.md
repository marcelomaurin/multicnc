# AS4: conjuntos dentro de conjuntos

**1. Contexto.** A lista de componentes é plana. Uma máquina com 80 peças vira uma lista sem forma.

**2. Finalidade.** Montar por partes, repetir um conjunto e pedir a lista por conjunto.

**3. Requisitos atendidos.** `MA-P`: ocorrências e submontagens.

**4. Entradas.** AS3; `TAssemblyProject`.

**5. Especificação.**

- Uma montagem pode ser inserida em outra, por arquivo, ou criada juntando peças escolhidas.
- Separar **definição** (o parafuso M4x16) de **ocorrência** (o terceiro parafuso). Mudar a definição muda todas.
- Submontagem rígida nesta entrega; identificador com caminho: `Carro/Motor`.
- Recusar um conjunto que contenha a si mesmo, dizendo o caminho.
- Lista de materiais plana ou por conjunto; o total é igual nas duas.

**Interface.** A lista vira árvore, com quantidade: "Parafuso M4x16 (8)". Duplo clique entra no conjunto, com o resto transparente; o topo mostra o caminho e volta com um clique. Clique com o botão direito: **Agrupar**, **Desfazer grupo**, **Repetir**.

**Estados:** plana (arquivo antigo); com conjuntos; dentro de um; conjunto não encontrado; ciclo recusado.

**6. Interfaces.** Arquivo antigo abre como conjunto único. MultiPhysics recebe a lista aberta, com o caminho no nome.

**7. Procedimento.** Modelo e arquivo; árvore; entrar e sair; lista; exportações.

**8. Decisões.** Rígida primeiro: a flexível muda o solver, e fica para depois.

**9. Proibido.** Mudar o identificador de peça de arquivo antigo.

**10. Riscos.** União entre peças de conjuntos diferentes: move o conjunto inteiro.

**11. Resultado esperado.** Modelo, árvore, listas e testes.

**12. Pronto quando.**

- 2 carros iguais de 10 peças: 20 ocorrências e 10 definições;
- a lista por conjunto e a plana somam igual;
- ciclo é recusado;
- arquivo antigo salvo sem mudança continua lido pela versão anterior.

**13. Parar e perguntar.** Se for preciso quebrar a leitura pela versão anterior.

**14. Referências.** `TAREFA.md`, "Modelo de dados e persistência propostos".
