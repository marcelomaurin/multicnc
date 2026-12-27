# LA0: a estimativa de potência que acerta

**1. Contexto.** O usuário usa o laser há tempo e relatou em 27/12/2026: a estimativa de potência do LaserArt dá valor errado, **ele acha que fraco**, e a do LaserPCB também. A conta das duas é a mesma: energia por volume (`Ev`) x largura x profundidade, em `laserart_powerest.pas` e `laserpcb_powerest.pas`.

**2. Finalidade.** O número sugerido marca o material na primeira tentativa, na máquina dele.

**3. Requisitos atendidos.** Relato do usuário em 27/12/2026. Vale também para o LaserPCB ([LP0](../../../laserpcb/docs/tarefas/LP0_ESTIMATIVA_DE_POTENCIA.md)).

**4. Entradas.** As duas unidades; `laserpcb_testgridform.pas`, que já aprende com o gabarito de teste; o caso real do usuário, ainda por receber.

**O que a leitura do código mostrou, com a conta rodada:**

| # | Achado | Certeza |
| --- | --- | --- |
| 1 | **Não existe potência mínima.** A conta só olha a energia por milímetro, e então aceita potência muito baixa em velocidade baixa. "Marcar" em compensado, 300 mm/min: 10 W sugere **10%** (1 W); 40 W sugere **5%**. Em papel, com 10 W, 5% (0,5 W). Na prática, devagar e fraco o calor se espalha e a marca sai clara ou não sai | Conta: provada. Efeito: provável, falta ensaio |
| 2 | **Marcar usa a velocidade de corte** (`LA_PREF_CUT`, 300 mm/min), e não uma de marcação. É o que puxa a potência para baixo no achado 1 | Provado no código |
| 3 | **O LaserArt não aprende com o ensaio.** O LaserPCB aprende, mas só para cobre e corte: tinta e marcação ignoram a aferição | Provado no código |
| 4 | O texto pede "potência óptica", mas muito laser é vendido pela potência elétrica. Quem digita 40 W num laser de 5 W ópticos recebe sugestão 8 vezes mais fraca | Provável causa; perguntar ao usuário |
| 5 | O S máximo do programa (padrão 1000) precisa ser igual ao `$30` da placa. Com 255 no programa e 1000 na placa, sai um quarto da potência | Conta: provada. Se é o caso dele: perguntar |
| 6 | Não há nenhum teste da estimativa do LaserArt, nem dos casos que os comentários citam | Provado |

**5. Especificação.**

- **Potência mínima por material e tipo de laser**, guardada na tabela ao lado do `Ev`. A sugestão nunca fica abaixo dela: aumenta a **velocidade** até a energia fechar. Se a velocidade bater no limite da máquina, avisar que vai marcar mais forte.
- Velocidade própria para **marcar**, separada da de corte.
- **Aprender com o ensaio, no LaserArt e em todos os processos do LaserPCB.** A pessoa informa um resultado que funcionou: potência, velocidade e passadas. O programa calcula o `Ev` **dela**, para aquele laser e material, e usa dali em diante. Guardado no perfil do equipamento, com data; "Voltar ao padrão" ao lado.
- O valor aferido vence sempre o da tabela, e a tela diz qual foi usado: "do seu ensaio de 27/12" ou "tabela geral, ainda não ensaiado".
- Ajuda no campo da potência: "A potência de luz, e não a da fonte. Num módulo vendido como 40 W, costuma ser de 5 a 10 W."
- Conferir o S máximo do perfil com o `$30` que o MultiCNC já leu da placa, quando houver, e avisar se diferem. Sem abrir a porta serial.
- **Uma unidade só para os dois.** Conta genérica com teste; se for para a CHATGPT, precisa de autorização do usuário: perguntar antes. Sem ela, `src/shared/`, com aviso.
- Os números novos da tabela **não são inventados**: cada um com fonte escrita, ou marcado como provisório até o ensaio do usuário.

**Interface.** O resultado em cima, em letra grande: "35% a 1500 mm/min, 1 passada". Embaixo, uma linha: "tabela geral, ainda não ensaiado". Um botão: **Já sei o que funciona aqui**, com três campos. A explicação da energia fica recolhida em "Como calculei".

**Estados:** sem potência informada; tabela geral; do ensaio; impossível com este laser; material proibido; S diferente da placa; acima do limite da máquina.

**6. Interfaces.** `LAEstimate` e `LPEstimate` continuam com a mesma assinatura. Perfil e projeto antigos abrem iguais, sem aferição.

**7. Procedimento.** Teste com os casos de hoje, para registrar o antes; potência mínima; velocidade de marcar; aferição; tela; LaserPCB.

**8. Decisões.** Subir a velocidade em vez de só subir a potência mantém a energia igual e não queima.

**9. Proibido.** Aumentar tudo por um fator até "parecer bom". Aplicar na camada sem a pessoa confirmar. Ligar o laser.

**10. Riscos.** Sugestão forte demais queima e pode pegar fogo: a potência sobe só até a mínima, com a velocidade junto. O aviso do teste de material continua.

**11. Resultado esperado.** Unidade comum, teste, telas dos dois programas e a tabela antes/depois.

**12. Pronto quando.**

- com um ensaio informado de 60% a 1500 mm/min, pedir o mesmo trabalho devolve 60% a 1500, com até 1% de diferença;
- nenhuma sugestão fica abaixo da potência mínima do material, em nenhum tipo de laser;
- a energia por milímetro é a mesma de antes, com até 2%, exceto onde a máquina não alcança a velocidade, e aí a tela avisa;
- dobrar a potência do laser nunca piora a sugestão;
- o caso real do usuário vira um teste.

**13. Parar e perguntar.** O caso real: potência do laser, material, o que o programa sugeriu e o que ele usa de verdade. Dá para fazer tudo, menos a tabela, sem isso.

**14. Referências.** `laserart/src/core/laserart_powerest.pas`, linhas 100 a 160; `laserpcb/docs/REFERENCIAS_LASER.md`, se existir.
