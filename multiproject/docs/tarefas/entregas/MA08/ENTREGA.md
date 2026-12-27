# MA08: entrega (Claude, 27/12/2026)

## Feito

- **A pergunta** aparece logo depois de confirmar a versão, com os dois botões iguais. **Não precisa** registra quem dispensou e pergunta se pode preparar as tarefas. **Precisa, e eu digo quem** pede nome e contato no próprio campo.
- **O pedido:** Word da versão, texto pronto para copiar e **Já enviei**, que começa a espera. O programa não envia nada.
- **A espera** aparece na conversa e na folha, com a situação de cada aprovador e há quanto tempo. **Lembrar** gera um texto novo. Prazo vencido só avisa.
- **"a Carla aprovou"**, dito na conversa, é entendido pelo programa, sem IA, nos 11 idiomas. Ele mostra a frase que vai gravar e só grava com **Registrar**; **Corrigir** e **Anexar comprovante** (com SHA-256) ficam ao lado. "Acho que aprovou" vira pergunta e não libera. Nome fora da lista: **Incluir** ou **Era outra pessoa**. Recusa exige o motivo.
- **A etiqueta diz a forma:** "Versão 2 aprovada: Bruno Lima, informado por Marcelo.".
- **Regras** num cartão: quem aprova, quantos, o que volta para aprovação, se quem desenvolve pode aprovar e o prazo. Valem os padrões da ficha até alguém mudar: toda mudança volta, e quem desenvolve não aprova.
- **A trava** é uma função só (`ApprovalLock`, a última parte de `DecisionLock`). A versão nova volta com os capítulos que mudaram.
- **`approval` no `.mproj`** (`TAIApprovalLog`, CHATGPT): regras, pedidos, respostas e mudanças de regra. Só cresce, e o desfazer não mexe nele.

Testes (Linux): `test_multiproject_approval` 115 (novo), `test_multiproject_ui` 460, `test_multiproject_i18n` 1108 com 1.453 textos, `test_multiproject_projectdoc` 72, `test_multiproject_states` 190, `test_multiproject_ask` 156 com IA simulada, `test_multiproject_refs` 41, `test_multiproject_aiconfig` 136, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, console 12 de 12. CHATGPT: `test_aiapprovallog` 49. Compilados para Win64 e rodados no Wine: `approval`, `projectdoc`, `states` e `ui`, com os mesmos números.

![A pergunta](90_pergunta.png)
![A espera na folha](92_folha.png)
![Registro assim?](93_registro.png)
![Aprovada](95_aprovada.png)

## Limites

- A resposta é **informada** por quem conduz o projeto: o programa não confere se a pessoa aprovou mesmo. A resposta direta do aprovador é a MA12.
- A fala é entendida por palavras conhecidas. O que ele não reconhecer segue para a IA como conversa comum; **Informar a resposta…** faz o mesmo sem depender da frase.
- Resposta gravada por engano se corrige com outra resposta; as duas ficam no histórico.
- **Preparar as tarefas** ainda usa o gerador atual, até a MA09.
- Não testado: o Windows da máquina do usuário e IA real.
