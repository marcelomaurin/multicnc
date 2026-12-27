# RB1: a bancada em 3D

**1. Contexto.** A vista mostra o braço em linhas. As áreas de entrada e saída, a caixa e a peça existem como números. É difícil imaginar o que o programa vai fazer.

**2. Finalidade.** Ver o trabalho acontecer antes de ligar o braço.

**3. Requisitos atendidos.** S01, S02 e A03 de `tasks.md`.

**4. Entradas.** `multiarm_view.pas`, perfis, cadastros de áreas e objetos, driver de simulação; peças do MultiCAD.

**5. Especificação.**

- Cena com mesa, esteira, braço em volume, garra, áreas, peças e obstáculos. Arquivo `.bancada.json`, à parte do programa.
- Pôr objetos: caixa, cilindro ou STL; arrastar na mesa e digitar a altura. Medidas em mm, a partir da base do braço.
- O programa `.mpas` roda **sem mudança** na cena: a garra pega a peça que estiver ao alcance, a peça anda junto e cai no lugar solto.
- A câmera simulada vê a cena e passa pelo mesmo caminho da câmera real. Ela não entrega a posição pronta.
- Parar, passo a passo e velocidade; a linha do programa acompanha.

**Interface.** Centro com a cena; girar e aproximar com os mesmos gestos do MultiCAD. Embaixo, a linha do tempo com as ações ("pegou", "andou", "soltou"). Selo fixo **Simulação** ou **Braço real**, com cor e palavra, impossível de confundir.

**Estados:** sem bancada (oferece a do Doctor); parado; rodando; peça fora de alcance; não pegou (diz a distância); programa com erro, na linha; braço real conectado (a cena acompanha a posição e não comanda).

**6. Interfaces.** Programas e perfis atuais continuam iguais.

**7. Procedimento.** Cena com teste; peças; garra; câmera; tela.

**8. Decisões.** A cena é separada: a mesma bancada serve a vários programas.

**9. Proibido.** Simulação mandar comando ao braço. Usar a posição da cena como se a câmera tivesse visto.

**10. Riscos.** Sem placa de vídeo: desenhar por programa, como o MultiCAD.

**11. Resultado esperado.** Cena, exemplos e testes.

**12. Pronto quando.**

- os quatro exemplos de `samples/visao` rodam na cena;
- a tampa azul termina na área de saída, a menos de 5 mm;
- mover a peça 30 mm muda o caminho sem mexer no programa;
- 25 quadros por segundo com 20 objetos;
- nenhum byte sai pela serial na simulação, provado com porta falsa.

**13. Parar e perguntar.** Medidas da bancada real que faltarem.

**14. Referências.** `multiarm/samples/perfis/doctor_bancada.json`.
