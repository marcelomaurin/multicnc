# Mensagens entre o MultiProject e o programa que executa

Código: `src/shared/multisuite_agentmsg.pas` (só FCL). Teste: `multiproject/tests/test_multiproject_agentmsg.lpr`. Exemplo de agente completo, sem tela: `multiproject/tests/fake_agent.lpr`.

O MultiProject pede, o programa executa e responde. Um agente nunca fala com outro: tudo passa pelo MultiProject. Serve a qualquer programa da suíte; o MultiCAD é o primeiro.

## Onde

Ao abrir o programa com `--file` ou `--new <artefato>` e `--task <artefato>.task.json`, o MultiProject cria a pasta `<artefato>.agent`. Se ela não existe, ou não tem pedido, o programa abre como sempre: não muda em nada.

| Arquivo | Quem escreve |
| --- | --- |
| `p-000001-task_request.json` | MultiProject |
| `a-000001-status.json` | o agente |
| `a-alive.json` | o agente, a cada segundo |

Cada lado só escreve os seus, com número próprio e sem buracos. Grava num `.tmp` e troca o nome. A ordem é o número, e não a hora.

## Envelope

`format` (`MultiSuite.AgentMessage`), `schema_version` (1), `id`, `seq`, `from`, `to`, `kind`, `task`, `revision`, `request` (o pedido a que pertence), `reply_to`, `sent` (só informa) e `body`.

| `kind` | De | `body` |
| --- | --- | --- |
| `task_request` | MultiProject | `artifact`, `task_file`, `sheet` (as 14 partes), `sheet_sha256` |
| `status` | agente | `step`, `steps`, `doing` |
| `question` | agente | `question`, `part`, `why`, `options` (`answer`, `effect`), e `subject` (o nome da medida que falta: "Raio dos cantos externos") |
| `answer` | MultiProject | `answer`, `origin` (`RQ-03`, `D-0002`…), `origin_kind` (`record` ou `developer`), `sheet`, `sheet_sha256` |
| `task_result` | agente | `files` (`path` relativo à pasta do artefato, `sha256`, `role`: `primary`, `export`, `image`), `measures` (`name` igual ao da ficha, `value`, `unit`), `differences` (textos) |
| `cancel` | MultiProject | `reason` |

`part` usa os nomes da ficha: `spec`, `interfaces`, `procedure`…

## Regras de quem executa

1. Ao abrir, crie a caixa (`TSuiteAgentBox`, lado `sasAgent`, revisão vazia) e leia com `Next` até acabar. O pedido já tem `task_result` ou foi cancelado? Não execute de novo.
2. Mensagem com `Refused` diferente de `sarNone` não se executa.
3. Chame `Beat` a cada segundo, também durante um cálculo longo, e `Beat(True)` ao fechar. Sem sinal por 15 s, o MultiProject diz à pessoa que o programa parou.
4. Falta um dado? Uma `question` e pare. Não adivinhe. Mande `subject`: sem ele o MultiProject não responde sozinho.
5. A ficha é do MultiProject: o agente nunca a muda.
6. `task_result` só com o que está no disco e com medidas tiradas da peça pronta, nunca copiadas do pedido. O MultiProject confere o SHA-256 e compara as medidas com a ficha dele.
7. Nada aqui move máquina, liga laser nem abre porta.

O MultiProject só oferece o trabalho a um programa compilado com esta unidade (`SuiteProgramHasAgent`).
