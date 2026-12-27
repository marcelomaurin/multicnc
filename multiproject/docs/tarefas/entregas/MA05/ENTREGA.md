# MA05: entrega (Claude, 27/12/2026)

## Feito

- **Registro `references` no `.mproj`** (`TAIReferenceLog`, CHATGPT): imagem, endereço ou ideia, com origem, estado, o que vale, SHA-256, rodada de escolha e datas. Só é gravado quando há alguma; projeto antigo abre igual.
- **A cópia fica na pasta do projeto.** Antes do primeiro salvar, numa pasta de rascunho; ao salvar, vem junto. O arquivo original da pessoa não é tocado.
- **Imagem da pessoa:** botão **Imagem**, Ctrl+V ou arrastar para a janela, até 3 por mensagem. Aparece pequena antes de enviar, com ✕. PNG, JPEG e BMP, conferidos pelo conteúdo, até 20 MB.
- **Depois de enviar,** o cartão pergunta o que vale: a forma, a cor, o encaixe, outra coisa. Com comentário, propõe "Vou guardar: ... Certo?". Diz que a IA não enxerga a imagem e que medida de foto não vale.
- **Endereço** no começo da mensagem vira referência, abre no navegador da pessoa.
- **Cartão de escolha:** o analista propõe 2 ou 3 formas, descritas em texto. **É a opção 1**, **Parecido, mas…** ou **Nenhum destes**; escrever "o segundo" também serve.
- **Mudar** reabre qualquer decisão. Recusar guarda o motivo. Cada ação é um passo de desfazer.
- **Ver imagens** mostra as que valem e as descartadas. Clicar amplia, com setas; Esc volta.
- **Arquivo que sumiu ou mudou** é avisado na conversa, com Localizar, Usar o arquivo novo ou Não usar mais.
- **Desenhar as opções:** aparece quando a IA configurada é OpenAI ou Gemini com chave. Só desenha no clique, e o cartão avisa antes o que é enviado e que a chave é cobrada por imagem. A janela não trava, dá para cancelar ou escolher sem esperar. O desenho leva a etiqueta "Desenho feito por IA". Se falhar, as opções continuam por escrito; se só parte ficar pronta, ela é aproveitada.
- O resto funciona sem IA configurada. As confirmadas entram no entendimento; as recusadas, não.

Testes (Linux): `test_multiproject_refs` `PASS: 41` (novo), `test_multiproject_ui` `PASS: 340`, `test_multiproject_i18n` `PASS: 404` com 1.154 textos, `test_multiproject_ask` `PASS: 138` com desenho em servidor simulado, `test_multiproject_aiconfig` 136, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, console 9 de 9, CHATGPT `test_aireferencelog` `PASS: 34`.

## Limites

- **A imagem da pessoa nunca é enviada à IA.** Vai só o que a pessoa escreveu sobre ela.
- **Desenho com a conta do ChatGPT ou do Google, ou com modelo local, não existe:** só com chave. O modelo de imagem é o padrão do catálogo, sem tela para trocar. Nenhum desenho real foi gerado, para não gastar a chave de ninguém.
- Os exemplos da suíte não são oferecidos sozinhos. WebP não é aceito.
- Ligar a referência a um item do levantamento existe no registro, mas não tem tela.
- `test_multiproject_refs` ainda não está no CI (`.github/` é compartilhado).
- O analista com IA real, o Windows (colar e arrastar, em especial) e o tempo de 30 s com uma pessoa não foram testados.
