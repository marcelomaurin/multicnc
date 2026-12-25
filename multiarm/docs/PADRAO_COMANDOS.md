# Padrão de comandos MultiArm

O MultiArm usa a sintaxe do firmware **Doctor** (`Transporte_firmware.ino`, versão 0.10) como
linguagem comum para todos os braços. Um script escrito nesse padrão vai sem mudança ao Doctor
e, pelo **tradutor**, a qualquer braço cujo protocolo esteja descrito no **Editor de comandos**.
Quando um comando não existe no outro equipamento, o tradutor usa uma alternativa (por exemplo,
`MOVEJUNTAS` vira um `MOVESERVO` por eixo) ou avisa; comando de movimento sem tradução é erro,
e nada é enviado.

Código: `multiarm/src/core/multiarm_protocol.pas` (padrão, dialetos e tradutor),
`multiarm_script.pas` (script ↔ sequência) e `multiarm_serialdriver.pas` (driver serial).

## Sintaxe

- Uma linha por comando: `NOME` ou `NOME=arg1,arg2`. Maiúsculas e minúsculas são iguais no nome.
- Números com ponto decimal (`12.5`).
- Comentários: linhas começando com `#`, `;` ou `//`, e o resto da linha depois de ` #`.
- **Ângulo**: 90 = centro da junta (como no servo do Doctor). Juntas do perfil: ângulo = 90 + valor.
- **Eixo**: juntas do braço a partir de 1, sem contar a esteira.

## Comandos do Doctor (iguais ao firmware)

| Comando | Argumentos | O que faz |
|---|---|---|
| `MOVESERVO` | eixo, ângulo | move uma junta (0..180) |
| `MOVEPASSO` | passos | leva a esteira à posição absoluta em passos |
| `MOVEDIR` / `MOVEESQ` | passos | anda a esteira para a direita / esquerda |
| `RETORNOCARRO` | — | leva a esteira ao início |
| `CALIBRACAO` | — | percorre os dois fins de curso e mede o curso |
| `POSFIMSERVA` / `POSFIMCARRO` | — | informa o curso / a posição da esteira |
| `ATIVABRACO` / `BRACOOFF` | — | liga / desliga os servos |
| `RESET`, `INICIO`, `FIM` | — | volta ao início |
| `MAN` | — | ajuda do firmware |
| `REPORT` | — | etiqueta na impressora térmica |

No Doctor o servo 4 é a pinça (`GARRAABERTA` = 50, `GARRAFECHADA` = 120).

## Extensões do padrão

| Comando | Argumentos | O que faz |
|---|---|---|
| `MOVEJUNTAS` | ângulo1, ângulo2, ... | move todas as juntas juntas |
| `GARRA` | 0..100 | 0 = aberta, 100 = fechada |
| `VELOCIDADE` | 1..100 | % da velocidade máxima dos próximos movimentos |
| `ESPERA` | ms | espera (no computador, se o braço não tiver) |
| `HOME` | — | todas as juntas na posição inicial do perfil |
| `PARAR` | — | parada do braço, se o protocolo tiver |
| `STATUS` | — | pede o estado ao braço |
| `MOVEESTEIRA` | mm | leva a esteira à posição absoluta em mm |

## Respostas

O Doctor termina cada comando com `flgComando=false` e recusa com `Cmd nao reconhecido`.
Um firmware novo no padrão deve responder `OK` a cada linha e `ERRO=motivo` quando recusa.
O driver envia uma linha por vez e só manda a próxima depois da confirmação; sem confirmação
no tempo limite (30 s, mais o tempo do percurso quando a esteira do Doctor anda), o robô entra em falha e a sequência para.

No Doctor, o percurso da esteira sai em trechos de até 100 passos, com um `MOVEDIR=0` (não move nada) entre eles: a placa
lê o fim de curso só entre comandos. Se o sensor do fim encostar antes do destino, o movimento falha e nada mais é enviado.

## Protocolos (dialetos)

Cada protocolo descreve como o braço recebe cada comando:

- **Modelo** de texto por comando, com marcadores:
  `{eixo} {angulo} {ch} {v}` (por eixo), `[[...]]` repete o trecho para cada eixo em
  `MOVEJUNTAS`, `{garra} {pct}` (garra), `{mm} {passos} {t}` (esteira), `{n}` (passos
  relativos), `{ms} {s}` (espera), `{vel} {tempo} {feed}` (velocidade); `\n` separa linhas.
- **Eixos**: canal e conversão `valor = (ângulo − 90) × escala + deslocamento`.
- Garra aberta/fechada, mm por unidade da esteira, tempo e avanço a 100 %, casas decimais,
  fim de linha, velocidade da porta e as respostas de confirmação e de erro.

Prontos (somente leitura; use **Duplicar** para criar o do seu braço):

| Id | Protocolo | Observação |
|---|---|---|
| `doctor` | Doctor (firmware de transporte) | nativo, 9600 bps |
| `padrao` | Padrão MultiArm | para firmware novo; responde OK/ERRO, 115200 bps |
| `ssc32` | Lynxmotion SSC-32 | `#{ch}P{v}T{tempo}`, pulsos 500..2500 µs; **confira no manual** |
| `gcode` | G-code (controladora GRBL, eixos em graus) | `G1 X.. F..`, esteira no eixo B; **confira no manual** |

Os protocolos SSC-32 e G-code são pontos de partida: canais, escalas e respostas mudam de
um equipamento para outro.

## Meus comandos (macros)

Um comando do usuário é uma lista de linhas do padrão com `{1}`, `{2}`... no lugar dos
argumentos. Exemplo `PEGAR`:

```
GARRA=0
MOVESERVO=2,{1}
GARRA=100
MOVESERVO=2,150
```

No script, `PEGAR=120` expande para essas linhas com `{1}` = 120. Um comando pode chamar
outro (até 8 níveis). Protocolos e comandos do usuário ficam em
`multiarm_protocolos.json`, na pasta de configuração da MultiSuite.

## Segurança

- A simulação é um modo separado (caixa **Simulação** na lateral); a etapa Conexão só lista
  equipamentos reais.
- Movimento físico exige perfil que o permita, porta escolhida e a confirmação do operador ao
  **Habilitar**; a autorização vale até desconectar.
- PARAR e Esc param o envio de comandos; o comando em andamento termina no equipamento.
  Mantenha a parada de emergência física (corte de energia) ao alcance.
