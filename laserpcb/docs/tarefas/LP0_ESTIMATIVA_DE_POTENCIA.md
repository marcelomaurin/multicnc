# LP0: a estimativa de potência no LaserPCB

Relato do usuário em 27/12/2026: a estimativa daqui também dá valor errado. É a mesma conta do LaserArt, e a correção é uma só, feita em conjunto: a ficha completa é a [LA0](../../../laserart/docs/tarefas/LA0_ESTIMATIVA_DE_POTENCIA.md).

**O que é só do LaserPCB**

- `ENERGY_VOL`, em `laserpcb_powerest.pas`: o gabarito afere **cobre** e **corte**, e a **tinta** e a **marcação** ignoram o que foi aferido (`LPEstimate`, linhas das condições `ekCopper` e `ekCutBoard`). Aferir os quatro.
- Tinta e marcação sofrem do mesmo problema de potência mínima.
- A aferição que já existe em perfis salvos continua valendo, com os mesmos valores.
- Na remoção de tinta, potência a mais fere o cobre embaixo: aqui a mínima vem junto com um aviso de máxima, e o gabarito é obrigatório antes de dizer "ensaiado".
- No gabarito, um quadrado marcado como bom na tinta passa a gravar a aferição da tinta.

**Pronto quando**

- os quatro processos usam a aferição, com teste para cada um;
- um perfil salvo hoje dá para cobre e corte exatamente o mesmo resultado de antes;
- os critérios da LA0 passam também com os casos do LaserPCB.
