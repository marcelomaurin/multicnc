# CAD3: cotas, tolerâncias e acabamento

**1. Contexto.** O desenho traz só largura, altura e profundidade. As medidas dos esboços e das operações já existem na peça, com nome (`D1@Esboço1`).

**2. Finalidade.** Fabricar só com a folha. Cota faltando gera telefonema; tolerância errada gera peça que não monta.

**3. Requisitos atendidos.** Fase 7: ISO 129, 286, 1101, 1302, 2768.

**4. Entradas.** CAD1; cotas do esboço; tabelas de rosca já existentes em `multicad_threads`.

**5. Especificação**

- **Trazer da peça:** cada cota aparece uma vez, na vista em que a forma é vista de frente. Diâmetro com Ø, raio com R, furos iguais como "2× Ø6".
- **Criar na folha:** entre duas linhas, dois pontos ou um círculo. É medida, e não manda na peça.
- **Tolerância:** nenhuma, ±, dois limites ou ajuste. Tabela ISO 286 em arquivo de dados, de 1 a 500 mm: H7, H8, G7, F8, N7, P7, g6, f7, h6, k6, n6, p6.
- **Geral:** ISO 2768 (f, m, c) no carimbo.
- **Geométrica:** planeza, perpendicularismo, paralelismo, posição e concentricidade, com referência A, B, C.
- **Acabamento:** Ra, com o símbolo.
- A tolerância é gravada na cota da peça, para servir à montagem e à fabricação.

**Interface** (painel direito da [tela 1](telas/tela_1_desenho.png))

- **Cota:** o mesmo gesto da cota inteligente do esboço. Arrastar o texto muda de lugar.
- Cota que veio da peça tem a etiqueta "Veio da peça"; mudar o valor muda a peça, com desfazer.
- **O ajuste é explicado em milímetros e em uso:** "De 19,980 a 19,993 mm. Num furo H7, sobra de 0,007 a 0,041 mm: desliza".
- Quem não conhece os códigos escolhe pelo uso: "Desliza", "Encaixa justo", "Entra na prensa". O programa mostra o código escolhido.
- **Conferência**, à esquerda: medida sem cota, cota repetida, texto em cima de linha. Clicar leva até lá.

**Estados:** nenhuma cota; cota boa; valor alterado na mão (não permitido: usar Nota); fora da tabela ("Só há ajuste até 500 mm"); referência perdida (cota laranja, com **Religar** e **Apagar**).

**6. Interfaces.** DXF grava a cota como linhas e texto na camada `COTA`, como hoje.

**7. Procedimento.** Tabela com teste; modelo; trazer da peça; posicionar sem sobrepor; criar; geométrica; acabamento.

**8. Decisões.** Os valores vêm de fonte conferida e citada no arquivo, com teste. Sem a fonte de um valor, ele não entra.

**9. Proibido.** Digitar a tabela de memória. Mostrar um número diferente do medido.

**10. Riscos.** Limite de faixa: 18 mm pertence a "acima de 10 até 18". Muitas cotas: afastar em filas de 8 mm.

**11. Resultado esperado.** Tabela, unidade de cotas, painel e capturas.

**12. Pronto quando**

- Ø20 H7 dá +0,021/0 e Ø20 g6 dá -0,007/-0,020;
- a combinação dá folga de 0,007 a 0,041;
- as bordas de cada faixa têm teste;
- o suporte de exemplo é cotado sem sobreposição e sem medida faltando;
- mudar a cota na folha muda a peça, e Ctrl+Z desfaz os dois.

**13. Parar e perguntar.** Se não achar fonte confiável para parte da tabela.

**14. Referências.** ISO 286-1 e 286-2, ISO 129, `ARCHITECTURE.md`, seção 6A.
