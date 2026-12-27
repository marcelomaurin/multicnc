# LP0: a estimativa de potência no LaserPCB

Relato do usuário em 27/12/2026: a estimativa daqui também dá valor errado. É a mesma conta do LaserArt, e a correção é uma só, feita em conjunto: a ficha completa é a [LA0](../../../laserart/docs/tarefas/LA0_ESTIMATIVA_DE_POTENCIA.md).

**O que é só do LaserPCB**

- **O mais grave: remover cobre.** O programa diz que um diodo de 10 W remove 35 micrometros em 9 passadas. Pela condução de calor, são precisos perto de 30 W só para fundir, e repetir não adianta. A tabela e a fórmula estão na LA0, em "A conta certa". Sem aditivo, o resultado passa a ser "este laser não remove cobre". Laser pulsado é outro cálculo: usar a potência de pico, e, se ela não for informada, dizer que não dá para estimar.
- **Superfície do cobre: limpa, com spray preto de grafite, com spray de marcação, pintada ou outro.** A tela pergunta sempre, e o aditivo entra na conta (tabela na LA0). Com grafite, avisar que ele conduz: limpar a placa e medir o isolamento entre as trilhas. O usuário confirmou na máquina dele, de 10 W: limpo não marca; com spray, remove uma parte. Detalhes no caso real da LA0.
- `ENERGY_VOL`, em `laserpcb_powerest.pas`: o gabarito afere **cobre** e **corte**, e a **tinta** e a **marcação** ignoram o que foi aferido (`LPEstimate`, linhas das condições `ekCopper` e `ekCutBoard`). Aferir os quatro.
- Tinta e marcação sofrem do mesmo problema de potência mínima.
- A aferição que já existe em perfis salvos continua valendo, com os mesmos valores.
- Na remoção de tinta, potência a mais fere o cobre embaixo: aqui a mínima vem junto com um aviso de máxima, e o gabarito é obrigatório antes de dizer "ensaiado".
- No gabarito, um quadrado marcado como bom na tinta passa a gravar a aferição da tinta.

## O caso do usuário: o laser remove o cobre, com spray

Dado real de 27/12/2026: laser de **10 W**, **potência máxima**, spray **Laser Black**, laser passando **entre as trilhas**, **7 passadas**. Resultado: "chegou a corroer um pouco, mas não chegou a corroer tudo". Sem spray, nem marca. Lido como remoção pelo próprio laser, sem ácido; **confirmar com ele**. Velocidade: **60 mm/min**, de memória ("eu acho"). Falta a espessura do cobre.

**A prova de que a conta atual está errada:** 10 W a 60 mm/min são 10 J/mm por passada, e 70 J/mm nas sete. O programa de hoje pede 8,2 J/mm para 35 micrometros: pela conta dele, **uma passada** bastaria. Foram sete, com 8 vezes a energia pedida, e o cobre não saiu todo. Energia somada não é o que falta: é potência. Este é o primeiro teste a escrever.

Isso é o **processo C, remoção direta com aditivo**, e concorda com a conta da LA0: o caso está bem em cima do limite. Potência óptica mínima só para fundir, feixe de 0,1 mm, sem contar a perda para o FR4 (então o real é maior):

| Cobre | Velocidade | Limpo (45%) | Com spray (80 a 90%, provisório) |
| --- | --- | --- | --- |
| 18 micrometros | 100 mm/min | 13 W | 6,6 a 7,4 W |
| 18 micrometros | 600 mm/min | 17 W | 8,5 a 9,5 W |
| 35 micrometros | 100 mm/min | 26 W | 13 a 14 W |
| 35 micrometros | 600 mm/min | 33 W | 17 a 19 W |

- Com 10 W e spray: cobre de **18 é possível, no limite**; o de **35 não chega a fundir por inteiro**. O programa responde isso, e não um número de passadas.
- **O spray some onde o laser passa.** Da segunda passada em diante o cobre volta a refletir, e repetir rende pouco: explica as 7 passadas sem terminar. O programa oferece **parar e reaplicar o spray** a cada N passadas, com pausa que só continua com clique, e N vindo do ensaio.
- **Proteger a base da placa.** Onde o cobre já saiu, a passada seguinte bate direto no FR4, que absorve bem e **queima**: carvão conduz e pode dar curto entre trilhas, e a fumaça é tóxica. O programa avisa quando o pedido passa de um limite de energia sobre a base, e não sugere "mais passadas" para compensar potência que falta. O usuário perguntou exatamente isso em 27/12/2026.
- Mais devagar ajuda pouco (de 600 para 100 mm/min, uns 20% menos potência) e aquece mais o FR4: avisar.
- Quando o cobre afina, o limite cai junto; a conta é refeita com a espessura que resta, e o ensaio registra em quantas passadas furou.
- Quando não der, a tela sugere o caminho que dá: "Com este laser, use o spray como máscara e termine no ácido" (processo A).
- Este caso vira teste: 10 W, 35 micrometros, spray, 7 passadas responde "não remove tudo".

## Terminar no ácido: dois processos, com desenhos opostos

O programa precisa perguntar qual dos dois, porque trocar um pelo outro **corrói a trilha e deixa o resto**:

| | A. A camada protege | B. A marca protege |
| --- | --- | --- |
| Onde o laser passa | **Entre** as trilhas, para tirar a camada | **Em cima** das trilhas, para fundir a marca |
| Depois | Escovar o resíduo queimado e corroer | Lavar o que não foi marcado e corroer |
| Camada típica | Tinta preta fosca | Spray de marcação |
| Conta | Energia para **remover** a camada | Energia para **fundir** a camada no cobre |
| Referência | J Tech: laser de 2,8 W, 100 mm/min, uma passada | Sem dado confirmado |

- Se houver corrosão química, A e B são opções. O caso do usuário, porém, é o C, logo abaixo.
- **Cuidado do spray de gravação no A:** ele é feito para fundir no metal. Potência demais pode grudar a marca onde o cobre tem de sair, e o ácido não come ali. Buscar a menor energia que limpa.
- **Ensaio pronto no programa:** um retalho com seis quadrados, de potências diferentes, dividido ao meio: uma metade é lavada antes de corroer, e a outra não. No processo A, o quadrado bom é o que o ácido comeu inteiro, com a menor potência; o que ficou preto e com cobre passou do ponto. O resultado mostra a melhor potência, e fica salvo no perfil.
- A geometria do B precisa preencher a trilha inteira, sem falha entre as linhas: qualquer risco sem marca vira um corte na corrosão. Conferir se `LPHatch` com a máscara do cobre já serve.
- A prévia pinta de cor de cobre o que **vai sobrar** depois da corrosão, com a frase "O laser vai passar em cima das trilhas" ou "entre as trilhas".
- Nada disso muda o G-code dos projetos existentes: sem escolha, continua como hoje.

**Pronto quando**

- a mesma placa, nos processos A e B, gera áreas de laser complementares, provado comparando as máscaras;
- a prévia do que sobra é igual nos dois, com diferença menor que a largura do feixe;
- os quatro processos usam a aferição, com teste para cada um;
- um perfil aferido hoje dá para corte o mesmo resultado de antes; no cobre, a aferição real da pessoa continua vencendo a conta;
- os critérios da LA0 passam também com os casos do LaserPCB.
