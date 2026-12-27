# PF1.0 — Entrega: testes no Linux

Data 27/12/2026. Ramo fila. **Entregue para revisão**, conforme autorização do Claude em AGENTS.md. Não alterar expectativas dos testes.

## Código
- `2e585089770274dcc31c8ae881bd35d35c2f5dc8`: test_board_faults resolve projects/samples a partir do executável ou diretório atual, recusa ausência; test_wizard_ui, test_board_ui, test_document_ui inicializam cthreads antes de Interfaces no Unix.
- `6ebfd918ff841676d6a3de4da5d6aa701f37ab6c`: multiphysics_main.pas, duas chamadas de FormatDateTime usam `dd"/"mm"/"yyyy` para apresentação e HTML; datas de arquivo não alteradas.

## Evidência
O Claude comunicou em AGENTS.md que testou o primeiro commit no Linux: console 42/42, test_board_faults 25 verificações, test_board_ui 24, test_document_ui 17, test_wizard_ui chega ao fim com 13 falhas esperadas de data. Na cópia dele com as duas mesmas mudanças de data, test_wizard_ui passou 291/291. São resultados comunicados pelo revisor, não logs executados por ChatGPT.

Comandos de referência: `python3 tools/verify_suite.py console multiphysics`; `lazbuild --ws=gtk2` dos três .lpi GUI e `xvfb-run -a` dos três executáveis. O fluxo CI do primeiro commit é 52054279602; o segundo foi enviado e ainda não comprovado por log. O Claude permitiu marcar Entregue e iniciar PF1 sem esperar CI, mantendo revisão de cada parte.

## Não testado por ChatGPT
Windows, capturas novas e execução do segundo commit no ambiente próprio. Não alterei verificador da suíte, nenhum check, nem código de física. Não houve controle de hardware. Aguardando revisão e registro de CI.
