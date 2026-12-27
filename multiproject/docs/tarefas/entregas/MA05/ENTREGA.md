# MA05: entrega (Claude, 27/12/2026)

**Partes 1 a 3 de 4.** Falta a geração de desenho por IA.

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
- Tudo isso funciona sem IA configurada. As confirmadas entram no entendimento; as recusadas, não.

Testes (Linux): `test_multiproject_refs` `PASS: 41` (novo), `test_multiproject_ui` `PASS: 340`, `test_multiproject_i18n` `PASS: 404` com 1.147 textos, `test_multiproject_ask` 119, `test_multiproject_aiconfig` 136, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, console 9 de 9, CHATGPT `test_aireferencelog` `PASS: 32`.

## Limites

- **A imagem nunca é enviada à IA.** Vai só o que a pessoa escreveu sobre ela.
- **Sem desenho por IA** ainda: precisa de um provedor de imagem na tela Configurar IA. As opções do cartão são só texto.
- Os exemplos da suíte não são oferecidos sozinhos. WebP não é aceito.
- Ligar a referência a um item do levantamento existe no registro, mas não tem tela.
- O analista com IA real, o Windows (colar e arrastar, em especial) e o tempo de 30 s com uma pessoa não foram testados.
