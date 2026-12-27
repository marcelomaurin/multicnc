# MR4: relevo 3D na etapa 3

**1. Contexto.** A etapa 3 existe só com um texto. O RouterArt já cria relevo de imagem e gera desbaste e acabamento. A importação do RouterArt avisa: "relevo 3D permanece no RouterArt".

**2. Finalidade.** Fazer bandeja e placa com relevo sem trocar de programa nem perder o trabalho.

**3. Requisitos atendidos.** Fase 6 do `TAREFA.md`; fila do `AGENTS.md`.

**4. Entradas.** `routerart/src/core/routeart_relief.pas` (`TRAHeightMap`), `routeart_reliefcam.pas`; `tpRelief`, já no enum.

**5. Especificação.**

- **Usar as unidades do RouterArt**, sem copiar nem refazer.
- Entrega 1: abrir o relevo que veio do RouterArt, mostrar, mover, mudar tamanho e profundidade, simular e gerar.
- Entrega 2: criar aqui, de imagem ou STL visto de cima.
- Entrega 3: domo, rampa e bandeja a partir de uma forma escolhida.
- Percursos: desbaste em níveis com fresa reta e acabamento com esférica. O programa mostra a **altura da crista** e o tempo antes de calcular.
- Memória e tempo estimados antes, com **Cancelar** durante.

**Interface.** Vista do material com luz de lado. Controles: profundidade, detalhe, suavizar, inverter. A altura do ponto sob o cursor aparece no rodapé. **Fresa e tempo** num quadro que muda na hora: "Esférica de 3 mm, passo 0,3: crista de 0,008 mm, 1 h 12 min".

**Estados:** vazio, com dois botões grandes; lendo; pronto; calculando, com porcentagem; imagem pequena ("Vai ficar serrilhado: 1 ponto por mm"); profundidade maior que a chapa; fresa comprida de menos.

**6. Interfaces.** O G-code segue o contrato e a ordem de saída já definida: relevo antes do recorte.

**7. Procedimento.** Entrega 1 inteira, enviada; depois 2 e 3.

**8. Decisões.** RouterArt continua sendo o lugar da arte; aqui é usinagem com o resto da peça.

**9. Proibido.** Relevo sem simulação. Passar da espessura do material.

**10. Riscos.** Mapa grande: limitar por memória e dizer a resolução usada.

**11. Resultado esperado.** Etapa 3 funcionando e exemplo da bandeja.

**12. Pronto quando.**

- o projeto `projects/face_cristo/` abre com o relevo e dá o mesmo G-code do RouterArt, com a mesma ferramenta;
- crista: `h = r - √(r² - (p/2)²)`; com r = 1,5 e p = 0,3, h = 0,0075 mm;
- domo de 10 mm simulado difere menos de 0,05 mm do desenho;
- cancelar libera a tela em até 1 s.

**13. Parar e perguntar.** Se o resultado divergir do RouterArt: qual dos dois está certo.

**14. Referências.** `routerart/docs/ROUTERART_PLANO.md`; seção RouterArt do `AGENTS.md`.
