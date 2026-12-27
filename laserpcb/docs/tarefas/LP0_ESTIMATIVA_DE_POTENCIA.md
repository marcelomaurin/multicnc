# LP0: a estimativa de potência no LaserPCB

Relato do usuário em 27/12/2026: a estimativa daqui também dá valor errado. É a mesma conta do LaserArt, e a correção é uma só, feita em conjunto: a ficha completa é a [LA0](../../../laserart/docs/tarefas/LA0_ESTIMATIVA_DE_POTENCIA.md).

**O que é só do LaserPCB**

- **O mais grave: remover cobre.** O programa diz que um diodo de 10 W remove 35 micrometros em 9 passadas. Pela condução de calor, são precisos perto de 30 W só para fundir, e repetir não adianta. A tabela e a fórmula estão na LA0, em "A conta certa". O resultado passa a ser "este laser não remove cobre". Laser pulsado é outro cálculo: usar a potência de pico, e, se ela não for informada, dizer que não dá para estimar.
- **Superfície do cobre: limpa, com spray preto de grafite, com spray de marcação, pintada ou outro.** A tela pergunta sempre, e o aditivo entra na conta (tabela na LA0). Com grafite, avisar que ele conduz: limpar a placa e medir o isolamento entre as trilhas. O usuário confirmou na máquina dele, de 10 W: limpo não marca, com spray marca. Marcar com spray é um processo próprio, e a remoção do cobre continua impossível com esse laser. Detalhes no caso real da LA0.
- `ENERGY_VOL`, em `laserpcb_powerest.pas`: o gabarito afere **cobre** e **corte**, e a **tinta** e a **marcação** ignoram o que foi aferido (`LPEstimate`, linhas das condições `ekCopper` e `ekCutBoard`). Aferir os quatro.
- Tinta e marcação sofrem do mesmo problema de potência mínima.
- A aferição que já existe em perfis salvos continua valendo, com os mesmos valores.
- Na remoção de tinta, potência a mais fere o cobre embaixo: aqui a mínima vem junto com um aviso de máxima, e o gabarito é obrigatório antes de dizer "ensaiado".
- No gabarito, um quadrado marcado como bom na tinta passa a gravar a aferição da tinta.

## Corroer a placa com spray: dois processos, com desenhos opostos

O usuário usa o Laser Black no cobre e **depois corrói** (27/12/2026). O programa precisa perguntar qual dos dois, porque trocar um pelo outro **corrói a trilha e deixa o resto**:

| | A. A camada protege | B. A marca protege |
| --- | --- | --- |
| Onde o laser passa | **Entre** as trilhas, para tirar a camada | **Em cima** das trilhas, para fundir a marca |
| Depois | Escovar o resíduo queimado e corroer | Lavar o que não foi marcado e corroer |
| Camada típica | Tinta preta fosca | Spray de marcação |
| Conta | Energia para **remover** a camada | Energia para **fundir** a camada no cobre |
| Referência | J Tech: laser de 2,8 W, 100 mm/min, uma passada | Sem dado confirmado |

- **O usuário trabalha no processo A** (27/12/2026): com o Laser Black, "o laser passava entre as trilhas". É o padrão do programa, e já é o que a isolação de hoje desenha. O B fica como opção, sem prioridade.
- **Cuidado próprio do Laser Black no A:** ele é feito para **fundir** no metal. Potência demais pode grudar a marca justamente onde o cobre tem de sair, e o ácido não come ali. Por isso a estimativa busca a **menor** energia que limpa, avisa o limite de cima e lembra de escovar o resíduo antes de corroer. Não confirmado em ensaio; se o spray aguenta o percloreto, também não.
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
