# LA0: a estimativa de potência que acerta

**1. Contexto.** O usuário usa o laser há tempo e relatou em 27/12/2026: a estimativa de potência do LaserArt dá valor errado, **ele acha que fraco**, e a do LaserPCB também. A conta das duas é a mesma: energia por volume (`Ev`) x largura x profundidade, em `laserart_powerest.pas` e `laserpcb_powerest.pas`.

**2. Finalidade.** O número sugerido marca o material na primeira tentativa, na máquina dele.

**3. Requisitos atendidos.** Relato do usuário em 27/12/2026. Vale também para o LaserPCB ([LP0](../../../laserpcb/docs/tarefas/LP0_ESTIMATIVA_DE_POTENCIA.md)).

**4. Entradas.** As duas unidades; `laserpcb_testgridform.pas`, que já aprende com o gabarito de teste; o caso real do usuário, ainda por receber.

**O que a leitura do código mostrou, com a conta rodada:**

| # | Achado | Certeza |
| --- | --- | --- |
| 0 | **O modelo está incompleto como engenharia.** Só soma energia. Falta o calor que foge pelo material: abaixo de uma certa potência, a peça nunca chega na temperatura, e **repetir passadas não resolve**. Ver "A conta certa" | Provado com cálculo |
| 1 | **Gravar em madeira é tratado como profundidade**, e quem grava quer **tom escuro**. O número sai baixo para isso no CO2. Ver "Madeira" | Provado contra ensaio publicado |
| 2 | **Marcar usa a velocidade de corte** (`LA_PREF_CUT`, 300 mm/min), e não uma de marcação. É o que puxa a potência para baixo no achado 1 | Provado no código |
| 3 | **O LaserArt não aprende com o ensaio.** O LaserPCB aprende, mas só para cobre e corte: tinta e marcação ignoram a aferição | Provado no código |
| 4 | O texto pede "potência óptica", mas muito laser é vendido pela potência elétrica. Quem digita 40 W num laser de 5 W ópticos recebe sugestão 8 vezes mais fraca | Provável causa; perguntar ao usuário |
| 5 | O S máximo do programa (padrão 1000) precisa ser igual ao `$30` da placa. Com 255 no programa e 1000 na placa, sai um quarto da potência | Conta: provada. Se é o caso dele: perguntar |
| 6 | Não há nenhum teste da estimativa do LaserArt, nem dos casos que os comentários citam | Provado |

### O cálculo é padrão, para qualquer máquina

Decisão do usuário em 27/12/2026: "isso não deveria ser referência da minha máquina; o cálculo deveria ser referência padrão", aplicado às outras potências.

- **O padrão já acerta sem ensaio**, para 5, 10, 20 ou 40 W. O ensaio da pessoa é um ajuste fino opcional, e nunca condição para a conta funcionar.
- **As amostras reais conferem o cálculo padrão.** Tabela de amostras, com fonte: a do usuário (10 W, 60 mm/min, 7 passadas, spray, removeu só uma parte), a da J Tech (2,8 W, 100 mm/min, uma passada, tira a tinta preta) e as da faia com CO2. O teste falha se o cálculo contrariar qualquer uma.
- **Levar de uma potência para outra não é regra de três no cobre.** Na madeira e na tinta, é: o dobro da potência permite o dobro da velocidade. No metal existe um limite: abaixo dele nada acontece, e acima a sobra é que conta. Exemplo com spray e cobre de 35 micrometros, a 60 mm/min: o limite fica entre 12 e 14 W. Com 10 W não sai em nenhuma quantidade de passadas; com 20 W sobra potência.
- A absorção do spray (0,8 a 0,9) é o número menos seguro. Uma amostra que não terminou só diz "abaixo do limite"; uma que terminou fecha o valor. Cada amostra nova entra na tabela, e o padrão melhora para todos.

### A conta certa

O usuário pediu em 27/12/2026: "é uma coisa de engenharia, tem que rever o cálculo". Duas condições, e valem as duas ao mesmo tempo:

1. **Energia** (o que existe hoje): energia por milímetro suficiente para o volume retirado ou o tom pedido.
2. **Temperatura** (o que falta): potência absorvida suficiente para o ponto chegar à temperatura do processo, **apesar do calor que foge**. É a fonte móvel de Rosenthal. Em folha fina de espessura `d`:

`P absorvida = 2 x pi x k x d x (T processo - T ambiente) / [exp(-v.x/2a) x K0(v.r/2a)]`

`k` é a condutividade, `a` a difusividade, `r` o raio do feixe, `v` a velocidade e `K0` a função de Bessel. Em peça grossa, usar a forma tridimensional. A potência do laser é essa, dividida pela absorção.

**Cobre: o erro grave, no LaserPCB.** Folha de 35 micrometros, diodo azul, feixe de 0,1 mm, absorção de 45% (a do próprio programa), só para **fundir**, sem contar o calor que vai para o FR4:

| Velocidade | Potência óptica mínima, pela física | O que o programa responde hoje |
| --- | --- | --- |
| 100 mm/min | cerca de 26 W | |
| 600 mm/min | cerca de 33 W | |
| laser de 5 W | não funde | "17 passadas a 620 mm/min" |
| laser de 10 W | não funde | "9 passadas a 657 mm/min" |
| laser de 20 W | não funde | "5 passadas a 729 mm/min" |

O programa promete algo que não acontece, com qualquer número de passadas. Valores aproximados: propriedades constantes, cobre limpo. Cobre pintado ou oxidado absorve mais. O resultado certo é: "Este laser não remove cobre. Remova a tinta e corroa."

**Caso real do usuário, 27/12/2026.** Laser de **10 W**: no cobre limpo **não marca**, o que concorda com a conta. Com um spray (ou gel) de marcação por cima, **marca**. São dois processos diferentes, e o programa precisa separar:

- **Cobre limpo:** a superfície reflete metade da luz ou mais, e a folha espalha o resto. Resultado: não marca.
- **Cobre com spray:** quem recebe a luz é a camada. Ela absorve quase tudo, esquenta e muda de cor ou adere ao metal, sem precisar derreter a folha. É marcação, com a energia da **camada**, e não a do cobre.
- **Ensaio dele, com 10 W no máximo e 7 passadas:** removeu uma parte do cobre, e não tudo. A conta concorda: com o spray, 18 micrometros é possível no limite, e 35 pede 13 W ou mais. Tabela na [LP0](../../../laserpcb/docs/tarefas/LP0_ESTIMATIVA_DE_POTENCIA.md).

**Aditivo na conta, pedido do usuário em 27/12/2026:** "na conta você tem que perguntar se tem o spray também; se tiver aditivo, você já acrescenta ele". O dele se chama **Laser Black**, "Aditivo para Gravação a Laser", 300 ml, da ER do Brasil. O usuário achava que era grafite; pelo fabricante, é aditivo próprio para gravar metal ("Metais e suas Ligas"), e a composição não é informada além de solvente, propelente e "aditivos especiais". O fabricante não dá potência nem velocidade: **só o ensaio diz**. Aplicar até cobrir, secar uns 5 minutos.

| Superfície | O que muda na conta |
| --- | --- |
| Limpa | Absorção do próprio material |
| Spray preto de grafite | **Escurecedor:** absorve a luz e passa o calor ao metal. A conta é a do metal, com a absorção da camada (partida de 0,8 a 0,9, provisória) no lugar da do cobre. A camada some onde o laser passa: na passada seguinte a absorção pode voltar a cair, e o programa não multiplica o ganho por passada |
| Spray de marcação, que funde no metal (**Laser Black, provável**) | **A camada é o processo:** energia própria do produto, vinda de ensaio |
| Tinta comum, como máscara | **Remover a camada:** energia da tinta, e o cobre sai depois na corrosão |
| Outro | Nome, espessura e absorção digitados, ou só o ensaio da pessoa |

- A pergunta aparece **sempre que o material é metal**: "Tem alguma coisa aplicada por cima?". Em madeira, fica em "Mais opções".
- O aditivo fica salvo no perfil, com nome, e o ensaio vale para o par material e aditivo.
- **Grafite conduz eletricidade.** No LaserPCB, o resto entre duas trilhas pode causar fuga ou curto: a tela avisa para limpar a placa e medir o isolamento.
- A tela mostra a diferença: "Limpo: não marca. Com grafite: 80% a 600 mm/min, ainda não ensaiado" (números de exemplo).

No programa, este é o campo **Superfície**, que muda a absorção e o processo. A energia do spray depende da marca e entra pelo ensaio; sem ele, "ainda não ensaiado". Serve também para inox, latão e alumínio. Falta saber só a espessura do cobre; o ensaio foi a 60 mm/min. Ele usa o spray para tirar o cobre **entre as trilhas**: ver a LP0.

**Madeira.** A fuga de calor é desprezível (centésimos de watt), e então vale a energia por área. Ensaio publicado em faia, com CO2 (Forests 2024, 15(12), 2211), claridade L* de 75,6 sem gravar:

| Energia por área | Claridade L* | Aparência |
| --- | --- | --- |
| 6 J/cm2 | 66 | mal se vê |
| 31 J/cm2 | 44 | marrom médio |
| 62 J/cm2 | 35 | escuro |
| 93 J/cm2 | 32 a 33 | bem escuro |

"Gravação leve" com CO2 no programa entrega **20 J/cm2** em madeira macia e **30** em madeira dura: fraco, metade ou um terço do necessário para um escuro bom. Isso concorda com o que o usuário relatou, **se o laser dele for CO2**. No diodo, o programa entrega 65 J/cm2 em compensado, e a causa mais provável passa a ser a 4, a 5 ou o feixe real maior que o informado. A tabela do ensaio é de um material e um laser: serve de referência, e não vale para todos.

**5. Especificação.**

- **Unidade de cálculo nova, com as duas condições acima**, e as propriedades de cada material com unidade e fonte: condutividade, densidade, calor específico, temperatura do processo, absorção por tipo de laser.
- Se a potência do laser não chega à temperatura, o resultado é **impossível**, e não "mais passadas".
- **Gravação em madeira e couro pelo tom** (claro, médio, escuro), em energia por área. Profundidade fica para gravação funda e corte.
- Potência mínima estável do laser no perfil (muitos não acendem direito abaixo de alguns por cento). A sugestão nunca fica abaixo dela: aumenta a **velocidade** até a energia fechar, e avisa se a máquina não alcança.
- Conferir as unidades de cada fórmula num teste, com um caso feito à mão ao lado.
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

**10. Riscos.** Sugestão forte demais queima e pode pegar fogo: a energia não sobe além do tom pedido, e o que passar disso é avisado. O aviso do teste de material continua.

**11. Resultado esperado.** Unidade comum, teste, telas dos dois programas e a tabela antes/depois.

**12. Pronto quando.**

- **caso do usuário:** 10 W em cobre limpo responde "não marca"; com spray, remover 35 micrometros responde "só uma parte", e 18, "no limite";
- cobre de 35 micrometros com diodo de 5, 10 e 20 W responde "não remove", com o motivo; a potência mínima calculada bate com a tabela acima, com até 5%;
- faia com CO2, tom escuro, pede de 55 a 75 J/cm2;
- com um ensaio informado de 60% a 1500 mm/min, pedir o mesmo trabalho devolve 60% a 1500, com até 1% de diferença;
- nenhuma sugestão fica abaixo da potência mínima do material, em nenhum tipo de laser;
- tabela antes e depois de todos os casos, com o motivo de cada mudança;
- dobrar a potência do laser nunca piora a sugestão;
- o caso real do usuário vira um teste.

**13. Parar e perguntar.** O caso real: potência do laser, material, o que o programa sugeriu e o que ele usa de verdade. Dá para fazer tudo, menos a tabela, sem isso.

**14. Referências.** `laserart/src/core/laserart_powerest.pas`, linhas 100 a 160; `laserpcb/docs/REFERENCIAS_LASER.md`, se existir.
