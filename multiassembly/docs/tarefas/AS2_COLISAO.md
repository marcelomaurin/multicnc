# AS2: colisão e folga de verdade

**1. Contexto.** `TKinematicSolver.Intersects` compara caixas **sem considerar o giro** nem a forma, ignora qualquer par unido e grava `OverlapVolume := 1.0` sempre. A tela pode dizer "Sem colisões detectadas" com duas peças atravessadas, e o contrário também.

**2. Finalidade.** Um aviso de colisão falso atrasa. Um "sem colisão" falso quebra peça.

**3. Requisitos atendidos.** `MA-V01` a `MA-V05`.

**4. Entradas.** `TAssemblyGeometry` (caixa, cilindro, prisma), posições resolvidas do solver; `TAssemblyInterference` em `multiassembly_engineering.pas`, que faz papel parecido: unificar.

**5. Especificação.**

- Triagem por caixa **girada** (eixos separadores); depois, malha contra malha das primitivas.
- Três resultados: **atravessa**, **encosta** (até 0,01 mm) e **folga**, com a distância.
- Pares unidos também são conferidos. Encaixe esperado, como parafuso no furo, é marcado **por relação e tipo**, e não escondido: "3 encaixes esperados. Ver".
- Volume atravessado calculado, com o erro da malha escrito. Sem conta possível: "volume não calculado", nunca 1.
- Folga mínima pedida por par: "Entre a correia e a tampa, pelo menos 2 mm".
- Durante o movimento: conferir ao longo do curso e dizer em que posição bate.
- Peça sem forma detalhada: usa a caixa, com a palavra **aproximado**.

**Interface.** Na etapa 5, lista do pior ao melhor: "Motor atravessa Suporte em 3,2 mm". Clicar enquadra o par, deixa o resto transparente e pinta a região. Botão **Afastar até encostar**. Topo: "1 colisão, 2 folgas pequenas".

**Estados:** conferindo, com andamento e **Cancelar**; sem problema, dizendo quantos pares foram conferidos; com problema; aproximado; desatualizado depois de mover.

**6. Interfaces.** O MultiProject lê "colisões" do resultado: manter o nome do campo.

**7. Procedimento.** Caixa girada com teste; malha; pares unidos; folga; movimento; tela.

**8. Decisões.** Mostrar o encaixe esperado em vez de esconder o par: esconder foi o que gerou o engano atual.

**9. Proibido.** Dizer "sem colisão" sem ter conferido todos os pares.

**10. Riscos.** Cilindro em malha tem erro de corda: considerar na tolerância.

**11. Resultado esperado.** Unidade única de interferência, testes e tela.

**12. Pronto quando.**

- dois cubos de 20 mm afastados 25 mm entre centros, em X: folga de 5 mm; com o segundo girado 45 graus em Z, a folga cai para `25 - 10 - 14,142 = 0,858 mm`;
- com 24 mm e o mesmo giro: atravessa em 0,142 mm;
- eixo de 8 em furo de 8,2: folga de 0,1 mm;
- 200 peças em menos de 2 s;
- nenhum lugar do código grava volume fixo.

**13. Parar e perguntar.** Se a mudança acusar colisão nos exemplos do repositório: listar antes de mexer neles.

**14. Referências.** `multicad_csg.pas`, só para leitura.
