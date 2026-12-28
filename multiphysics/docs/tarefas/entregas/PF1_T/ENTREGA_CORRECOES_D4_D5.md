# Entrega PF1.T — correções D4/D5 e testes de interface

Situação: entregue para revisão parcial; não marca a ficha como aceita.

## Alterações
- Restabelecer caminhos de Clipper2 e MultiCAD nos três projetos LPI de teste de interface.
- Registrar multiphysics_i18n no teste de placa.
- D4: nomes e unidades corretos de resistência/capacidade térmica, dicas traduzidas e mais altura para os rótulos.
- D5: fluxo independente de auditoria da tabela no GitHub Actions, sem alterar a CI de outros programas.
- Traduções das ações de ocultar/mostrar na vista 3D, mensagens de importação MultiCAD, dicas dos arquivos e cabeçalhos do relatório.
- Relatório HTML com lang conforme o seletor e dir=rtl no árabe; cabeçalhos, rótulos e rodapé traduzidos. Valores e textos fornecidos pelo usuário permanecem intactos.

## Prova executada no Windows (Lazarus / FPC 3.2.2)
- multiphysics.lpi: compilação com exit 0.
- test_wizard_ui.lpi: compilação e execução exit 0, 457 verificações (inclui rth/cth nos 11 idiomas e relatório pt/en/ar).
- test_board_ui.lpi: compilação e execução exit 0, 32 verificações.
- test_document_ui.lpi: compilação e execução exit 0, 17 verificações.
- python multiphysics/tests/test_i18n_table.py: PASS 314 chaves, 11 idiomas, sete casos do analisador e unidade gerada correspondente.

Comandos: lazbuild --pcp=<configuração isolada> multiphysics/tests/test_wizard_ui.lpi (idem board/document), executáveis dos testes com MULTISUITE_CONFIG_DIR isolado; lazbuild multiphysics/src/app/multiphysics.lpi; python tools/gen_app_i18n.py multiphysics/src/app/multiphysics_i18n.txt multiphysics/src/core multiphysics/src/ui.

## O que falta
- Validação no Linux/CI, revisão linguística humana, varredura exaustiva de Caption/Hint/listas em todas as etapas, largura dos controles e tradução de todos os resultados dinâmicos e registros do solver. Não confundir cabeçalhos traduzidos com tradução integral do relatório.
- PF2 e seguintes permanecem nas respectivas fichas. Não foi alterada a biblioteca CHATGPT, o binário distribuído, instalador ou os arquivos pertencentes a outros agentes.
