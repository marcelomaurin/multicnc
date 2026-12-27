# Linguagem do MultiArm (especificação)

> **Estado (21/12/2026):** especificação. Em 27/12/2026 a linguagem já está no MultiArm (`multiarm_pascal`, `multiarm_language`).
> Os quatro exemplos de `samples/visao` já compilam e rodam no protótipo
> `tools/proto_linguagem.lpr`, com robô e câmera falsos. Tarefas C1 a C8 e M1 a M5 em `AGENTS.md`.

O programa do robô é escrito em Object Pascal, em arquivos `.mpas`. Nenhuma área, altura, objeto ou
ordem fica fixa no MultiArm: tudo vem do programa ou dos cadastros que ele cita pelo nome.
Os scripts `.mas` ([PADRAO_COMANDOS.md](PADRAO_COMANDOS.md)) continuam funcionando.

O interpretador é o **PascalScript** (RemObjects), que já vem com o Lazarus. A licença permite o uso
e pede uma linha visível com o nome e a origem na tela Sobre.

## O que vem do Free Pascal

`program`, `const`, `type`, `var`, `begin..end`, `if`, `case`, `for..to/downto`, `while`,
`repeat..until`, `Break`, `Continue`, `Exit`, `procedure`, `function`, parâmetros `const` e `var`,
registros, matrizes (`SetArrayLength`, `GetArrayLength`), conjuntos, `try..except`, `try..finally`,
`IntToStr`, `FloatToStr`, `StrToInt`, `Copy`, `Pos` e `Format`.

Diferenças, conferidas no interpretador:

| Free Pascal | No MultiArm |
|---|---|
| `raise Exception.Create('x')` | `Falhar('x')` |
| `for x in lista do` | `for i := 0 to GetArrayLength(lista) - 1 do` |
| criar uma `class` no programa | não existe; use registros, procedimentos e os objetos abaixo |
| `Length` e `SetLength` de matriz | `GetArrayLength` e `SetArrayLength` |

## Tipos

```pascal
TObjeto = record
  Id: Integer; Nome: string;
  X, Y, Z: Double;                       // centro e topo, em mm, na base do robô; para pegar, desça a Z - Altura / 2
  Angulo, Largura, Comprimento, Altura: Double;
  Confianca: Double;                     // 0 a 100
  Duvidoso: Boolean;                     // encostado em outro ou cortado pela borda
end;
TObjetos = array of TObjeto;             // do mais confiável para o menos
TLugar = record Id: Integer; Area: string; X, Y: Double; Livre: Boolean; end;
TTrajetoria = record
  Id: Integer; X, Y, Z: Double;
  Valida: Boolean; Erro: Double; Motivo: string;
end;
```

## Objetos

| Comando | O que faz |
|---|---|
| `Robo.Velocidade(pct)` | velocidade dos próximos movimentos, 1 a 100 |
| `Robo.MoverPara(x, y, z)` | vai direto ao ponto |
| `Robo.MoverJunta(junta, valor)` | move uma junta do braço; 90 = centro; junta reta em mm |
| `Robo.MoverJuntas([v1, v2, ...])` | move todas as juntas do perfil juntas; a esteira, se houver, vem primeiro, em mm |
| `Robo.Calcular(x, y, z, alturaSegura): TTrajetoria` | calcula o caminho passando pela altura segura; **não move** |
| `Robo.Seguir(trajetoria)` | executa a trajetória calculada |
| `Robo.Inicio` | posição inicial do perfil |
| `Robo.X`, `Robo.Y`, `Robo.Z` | posição atual |
| `Robo.Comando('MOVESERVO=1,90')` | uma linha do padrão ou um comando do usuário |
| `Garra.Abrir`, `Garra.Fechar`, `Garra.Posicionar(pct)` | garra; 0 = aberta, 100 = fechada |
| `Esteira.MoverPara(mm)`, `Esteira.Posicao` | leva a esteira / posição atual |
| `Camera.Usar(nome)` | câmera cadastrada (webcam, Kinect ou arquivo), com a calibração dela |
| `Camera.Capturar: Boolean` | tira uma imagem nova |
| `Visao.Detectar(objeto, area): TObjetos` | procura um objeto ensinado, só dentro da área |
| `Visao.DetectarTodos(area, altura): TObjetos` | acha qualquer objeto; a altura vale quando a câmera não mede |
| `Visao.Ignorar(objeto, motivo)` | não oferece mais esse objeto nesta execução |
| `Areas.Definir(nome, [x1, y1, x2, y2, ...])` | cria uma área em mm, com 3 pontos ou mais |
| `Areas.LugarLivre(area, objeto, folga): TLugar` | acha um lugar que não encosta nos ocupados |
| `Areas.Ocupar(lugar)`, `Areas.Limpar(area)` | marca o lugar como usado / esquece os ocupados |

Funções soltas: `Registrar(texto)`, `Esperar(ms)`, `Perguntar(texto): Boolean`, `Falhar(texto)`,
`MotivoDoErro: string` (dentro do `except`) e `Format`.

## Como o programa roda

- **Conferir** compila e mostra linha e coluna do erro. Também verifica se câmeras, objetos e áreas
  citados por texto fixo existem. Nada se move.
- Um comando de movimento só devolve o controle quando o robô informa **concluído**. Enquanto espera,
  o interpretador chama uma função de espera do aplicativo, que atende a tela e o driver.
- As posições só são conhecidas durante a execução. Por isso, cada movimento passa pela validação
  inteira logo antes de sair; o que não passa não é enviado e gera um erro que o programa pode tratar.
- `PARAR` e Esc interrompem em qualquer ponto, inclusive em laço sem fim. A interrupção **não** pode
  ser capturada por `try..except`, e nenhum movimento sai de um `finally` depois dela.
- Alarme do robô, porta fechada e perda de comunicação têm o mesmo tratamento de `PARAR`.
- `Seguir` recusa trajetória inválida ou calculada em outra posição do braço.
- `Detectar` recusa imagem com mais de 2 segundos, imagem de outra resolução que não a calibrada e,
  com robô real, imagem simulada.
- Limite de tempo do programa: configurável, 30 minutos por padrão.

A trajetória respeita os limites das juntas e não desce abaixo da mesa. O mesmo vale para `MoverJunta`, `MoverJuntas` e `Comando`: as juntas e a ponta da garra são conferidas na ordem em que o braço anda. **Não desvia de obstáculos.**

## Ferramentas (etapas Script e Visão)

| Ferramenta | Para que serve |
|---|---|
| MNote2 | editor completo, com autocompletar e depuração: [INTEGRACAO_IDE.md](INTEGRACAO_IDE.md) |
| Programa | na etapa Script: abrir, conferir, executar, pausar e PARAR |
| Exemplos | abre os programas de `samples/visao` |
| Da sequência | gera um `.mpas` a partir da sequência ensinada |
| Câmeras | cadastrar webcam, Kinect ou arquivo com um nome e ver a imagem |
| Calibrar mesa | marcar 4 pontos ou mais e informar X e Y do robô; mostra o erro em mm |
| Mesa vazia | guardar a foto usada para comparar |
| Áreas | desenhar na imagem, dar nome e inserir `Areas.Definir(...)` no programa |
| Ensinar objeto | selecionar na imagem; guarda nome, cor, tamanho, forma e altura |
| Testar detecção | mostrar contorno, posição, ângulo e confiança, sem mover nada |
| Ver trajetória | mostrar o caminho no desenho do braço antes de executar |

## Notas para quem implementa

- Os registros trocados com o interpretador têm de ser `packed record`. Com alinhamento normal, os
  valores voltam errados e o programa trava (ocorreu no protótipo).
- Usar só as units sem tela (`uPSCompiler`, `uPSRuntime`, `uPSUtils`). Não registrar acesso a
  arquivos, processos, rede nem DLL: o programa só enxerga o que está nesta página.
- Desligar a declaração `external` do compilador e testar que ela é recusada.
- No Windows 64 bits, uma exceção não pode sair de um comando: ela não atravessa a chamada do
  PascalScript e o aplicativo cai. O comando guarda a recusa e ela é entregue ao programa na instrução
  seguinte (`Refused` e `Tick` em `multiarm_pascal.pas`).
- A parada usa `OnRunLine` com `Stop`, que interrompeu `while True do;` no protótipo.

## Limites conhecidos do Doctor

Com 3 servos, o braço não controla a inclinação nem o giro da garra. O programa pode testar
`Objeto.Angulo` e ignorar um objeto virado. As medidas do catálogo (70, 105 e 155 mm) são
provisórias: sem as reais, X, Y e Z não correspondem à mesa.
