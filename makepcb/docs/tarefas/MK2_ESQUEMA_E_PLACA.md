# MK2: esquema e placa sempre de acordo

**1. Contexto.** Do esquema para a placa já existe. Mudança feita na placa não volta, e escolher uma rede num lado não mostra no outro.

**2. Finalidade.** Não fabricar uma placa diferente do esquema.

**3. Requisitos atendidos.** `ARCHITECTURE.md`, "Próximos passos".

**4. Entradas.** `TMPDocument`, conversão do esquema.

**5. Especificação.**

- **Destaque cruzado:** clicar em peça, pino ou rede marca nos dois lados, com o nome no rodapé.
- **Comparar:** lista do que difere: peça a mais, a menos, valor, ligação.
- Para cada diferença: **Levar para a placa**, **Trazer para o esquema**, **Deixar assim** (fica registrado).
- Exportar com diferença mostra o aviso uma vez.

**Interface.** Selo sempre visível: "Esquema e placa iguais" ou "3 diferenças". Clicar abre a lista, e cada linha leva aos dois lugares, com a tela dividida.

**Estados:** só esquema; só placa; iguais; diferentes; aceito como diferente; peça renomeada (perguntar se é a mesma).

**6. Interfaces.** `.mpcb` ganha campo opcional.

**7. Procedimento.** Comparação com teste; destaque; levar e trazer.

**8. Decisões.** Nada muda sozinho.

**9. Proibido.** Apagar trilha pronta sem mostrar qual.

**10. Riscos.** Peça trocada de encapsulamento.

**11. Resultado esperado.** Comparação, tela e testes.

**12. Pronto quando.**

- as três placas de exemplo dão zero diferença;
- trocar o valor de R2 na placa aparece e volta ao esquema;
- Ctrl+Z desfaz cada decisão;
- o Gerber não muda só por comparar.

**13. Parar e perguntar.** Peça que existe dos dois lados com ligações muito diferentes.

**14. Referências.** `projects/samples/`.
