# MNote2 como IDE do MultiArm (especificação)

> **Estado (21/12/2026):** o arquivo da linguagem e o `multiarmc` (M1) existem, sem câmera até a C6. O resto é
> especificação: tarefas M2 a M5 em `AGENTS.md`.

O programa `.mpas` ([LINGUAGEM.md](LINGUAGEM.md)) é escrito, conferido e depurado no **MNote2**.
O **MultiArm** continua sendo o único dono do robô: porta serial, câmera, limites, habilitação e
parada ficam nele. O MNote2 nunca fala direto com o equipamento.

## As três ligações

| Ligação | Para que serve | Precisa do MultiArm aberto? |
|---|---|---|
| Arquivo da linguagem | realce, autocompletar e ajuda | não |
| `multiarmc` (console) | conferir e simular | não |
| Canal local | executar e depurar no MultiArm | sim |

## 1. Arquivo da linguagem

`multiarm_linguagem.json`, gerado pelo `multiarmc --language` a partir da mesma tabela que registra os
comandos no interpretador. Assim o autocompletar nunca fica diferente do que o robô aceita.

```json
{ "format": "MultiArm.Language", "schema_version": 1, "extensions": [".mpas"],
  "keywords": ["begin", "end"],
  "types":   [ { "name": "TObjeto", "kind": "record", "fields": [ { "name": "X", "type": "Double", "help": "..." } ] } ],
  "objects": [ { "name": "Robo", "type": "TRobo", "help": "...", "members": [
      { "name": "MoverPara", "kind": "procedure", "signature": "MoverPara(X, Y, Z: Double)", "help": "..." } ] } ],
  "functions": [ { "name": "Falhar", "signature": "Falhar(const Texto: string)", "help": "..." } ],
  "snippets": [ { "name": "pegar", "text": "...", "help": "..." } ] }
```

Tipo que é uma lista declara o tipo do item, para `Lista[0].` funcionar com `Lista: TObjetos`:
`{ "name": "TObjetos", "kind": "array", "element": "TObjeto" }`. Campo de registro traz `type`; a tela
mostra `X: Double`. Item desconhecido ou de tipo errado invalida o arquivo, sem derrubar o MNote2.

## 2. `multiarmc`

Programa de console, sem porta serial e sem câmera real.

| Uso | O que faz |
|---|---|
| `multiarmc --language [arquivo]` | escreve o arquivo da linguagem; `-` mostra na tela |
| `multiarmc --check prog.mpas` | compila; erros em `arquivo:linha:coluna: mensagem` |
| `multiarmc --simulate prog.mpas [--scene cena.json]` | executa com robô simulado e mesa sintética |

Opções: `--robot <perfil>` (padrão `doctor.robo01`) e `--max-seconds <n>` (padrão 600). Na simulação, `Perguntar`
responde Sim e registra a pergunta. `--scene` entra na C6.

Com `--json`, uma linha JSON por evento, igual ao canal local. Saída: 0 = certo, 1 = erro no programa,
2 = erro de uso.

## 3. Canal local

O MultiArm abre um servidor em `127.0.0.1`, em porta livre, **desligado por padrão**. O usuário liga
em **Ligar IDE (MNote2)**. Porta e senha da sessão ficam em `multiarm_ide.json`, na pasta de
configuração da suíte; a senha muda a cada vez que o canal é ligado. Uma linha JSON por mensagem
(UTF-8, até 4 MB) e uma IDE por vez.

| Pedido | Resposta ou eventos |
|---|---|
| `hello` (senha, versão) | versão, robô, simulado ou real, estado |
| `names` | câmeras, áreas e objetos cadastrados, para completar textos |
| `check` (nome, texto) | lista de erros com linha e coluna |
| `load` (nome, texto) | identificação do programa carregado |
| `breakpoints` (linhas) | linhas aceitas |
| `run`, `step`, `pause`, `continue` | evento `state` com a linha |
| `stop` | sempre aceito, em qualquer estado |
| `variables` | nome, tipo e valor, só com o programa pausado |

Eventos: `state` (parado, executando, pausado, terminado, erro), `line`, `log`, `error` e `robot`
(posição, garra, alarme).

## Segurança

- A IDE **não** conecta, não habilita, não reconhece alarme e não muda limites. Não existe pedido para isso.
- Com robô real, `run` e `step` só valem com o robô habilitado no MultiArm **e** depois que o operador
  aceita, na janela do MultiArm, aquele programa. Texto alterado pede novo aceite.
- A IDE não responde a esse aceite: o pedido fica esperando até o operador decidir no MultiArm.
- Se a ligação cair com o programa rodando, o MultiArm para o programa.
- Senha errada fecha a ligação. Nada escuta fora de `127.0.0.1`.
- `PARAR` no MNote2 é um atalho. A parada de verdade continua no MultiArm (Esc) e no corte de energia.

## No MNote2

- Linguagem `multiarm` (`.mpas`), criada com o cadastro de linguagens que já existe, sem mudar a do Pascal.
- Autocompletar: `Robo.` mostra os membros com assinatura e ajuda; também campos de variáveis do
  programa (`Lista[0].` e `Peca.`), palavras da linguagem, modelos prontos e, com o canal ligado, os
  nomes de câmeras, áreas e objetos dentro das aspas.
- Painel **MultiArm**: Conferir, Simular, Executar no MultiArm, Passo, Pausar, PARAR, ponto de parada,
  variáveis e registro. A tela mostra sempre se o destino é **SIMULAÇÃO** ou **ROBÔ REAL**.
- Erros aparecem no painel de problemas e levam à linha.
