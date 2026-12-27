# MA07: entrega (Claude, 27/12/2026)

## Feito

- **12 capítulos montados pelo programa** (`multiproject_projectdoc.pas`), a partir dos registros: tabelas, valores, IDs, imagens confirmadas, decisões e descartes. Capítulo sem conteúdo é uma linha com o motivo. Estimativa traz a palavra ao lado do valor. **Sem IA o documento já sai completo.**
- **A IA escreve só o texto que explica**, em cinco capítulos (o que é, como funciona, como será construído, riscos, como saber que ficou pronto), um pedido por capítulo (contrato `MultiProject.AIChapter` v1). O programa confere cada número, medida e ID; o que não existir nos registros recusa o capítulo, e os outros seguem. **Tentar este de novo** fica no próprio capítulo.
- **Versões** em `documents`, no `.mproj` (`TAIDocLog`, CHATGPT), com SHA-256 conferido ao abrir. Confirmada não muda. Mudar uma medida deixa a versão desatualizada na hora, e a seguinte reaproveita os textos que ainda conferem.
- **Tela:** a conversa oferece escrever e diz para onde os dados vão. A folha abre no centro (`TAIDocView`, CHATGPT). À direita ficam situação, ação principal, conferência e histórico. **Falar sobre isto** leva o trecho para a conversa ao lado; **Ver na conversa** mostra a origem; **Comparar** marca o que entrou e o que saiu.
- **Está certo, confirmar** avisa que isso não é a aprovação. Só depois dela a produção é liberada (`DocumentLock`, dentro de `DecisionLock`).
- **Salvar em Word** (`TAIDOCXWriter` com imagem, sumário, rodapé e número de página). [Exemplo do braço](exemplo_braco.docx).
- Projeto assistido que já tinha tarefa em andamento não é travado. Projeto manual não muda.

Testes (Linux): `test_multiproject_projectdoc` `PASS: 71` (novo, no console), `test_multiproject_ui` 376, `test_multiproject_i18n` 459 com 1.308 textos, `test_multiproject_ask` 156 com IA simulada, `test_multiproject_states` 186, `test_multiproject_refs` 41, `test_multiproject_aiconfig` 136, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, console 11 de 11. CHATGPT: `test_aidocversions` 37, `test_aidocxwriter` 23, `test_aidocview` 24.

![A folha](81_folha.png)
![Capítulo recusado](83_capitulo_recusado.png)
![Comparar](84_comparar.png)

## Limites

- O `.docx` foi aberto no LibreOffice e lido com python-docx. **Falta abrir no Word** e testar nome com acento no Windows.
- A conferência olha número, medida e ID. Uma frase errada sem número passa: por isso a pessoa lê antes de confirmar.
- O texto da IA é conferido contra o documento todo: um número certo usado no lugar errado, com a mesma unidade, passa.
- O documento fica no idioma em que foi escrito.
- Cada capítulo escrito pela IA é um passo de desfazer.
- Os requisitos aparecem no capítulo 3 e, os que têm como conferir, também no 12.
- Não testado: IA real, Windows e uma pessoa de fora lendo o documento.
