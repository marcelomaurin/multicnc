# CAD3 — entrega parcial: tabela e regressão

28/12/2026. **Em andamento, não aceitar a ficha completa ainda.**

- Aproveitada a frente local de multicad_tol.pas e test_tol, sem alterar os arquivos locais da outra IA. Corrigidos valores de G7, F8, N7, P7, k6 e n6 na tabela de 1–500 mm; todas as 12 classes conferidas com a referência pública Calibr.PRO, tabelas 1 e 2, citada em iso286.json. Valores n6 também cotejados com Elesa-Ganter e RoyMech; divergências tipográficas são evitadas pela conferência da largura IT6/IT7/IT8.
- Lookup distingue maiúsculas/minúsculas, rejeita NaN, infinito, faixa inválida e par furo/eixo invertido. Erro de leitura JSON é reportado.
- Teste independente com 312 verificações de limites inferior e superior (12 classes × 13 faixas × 2) e regressões do desenho, ajuste e desfazer.
- Windows, Free Pascal 3.2.2: compilado test_tol.lpr com -Fu para core, sketch, features, kernel, ui, MultiSlicer, src/shared e multisuite/src/core; executado test_tol.exe: **test_tol: 337 passaram, 0 falharam** (exit 0).
- CI: execução do test_tol em Linux e Windows; etapa UI apresenta nome, tempo e código de cada teste de 200 s, continua após falha e falha ao final. Sem remover testes ou elevar timeout. Ainda não executada nesta entrega.

**Falta:** finalizar integração visual de cotas/tolerâncias/geométrica/acabamento e conferência, ligação paramétrica real à peça, testes de GUI e capturas, resolver teste Linux identificado pelo fluxo. CAD4 e CAD5 dependem da sequência; CAD6 continua com Claude. Não alterados bin, instalador ou código da CAD6.

## Segunda etapa — interface inicial

Conectados os eventos existentes de cota na folha, tolerância ISO 286, tolerância geométrica, acabamento Ra, seleção e exclusão; a anotação usa coordenadas da vista e escala real. Pontos medidos precisam estar capturados e na mesma vista ortogonal. Corrigida a geometria da linha de cota horizontal/vertical para pontos desalinhados e a captura do ponto mais próximo. A conferência não declara sobreposição/cobertura como aprovada quando não as calcula.

Windows: compilação do test_multicad_ui.lpr com FPC 3.2.2; executado test_multicad_ui.exe shots: **MultiCAD UI: 358 checks, 0 falhas; MultiCAD UI: OK**. Inclui novo gesto real em aresta, valor nominal em mm da peça, desfazer; captura 07a_cota_cad3.png conferida localmente. Não foram automatizados os diálogos de ajuste, acabamento e geométrica; não conferidos 11 idiomas, escala de tela 150%, OCCT ou Linux. A ficha permanece parcial: cotas paramétricas da peça, diâmetro/raio e agrupamento, ±/limites e escolha por uso na UI, referências perdidas, ISO 2768 selecionável, auditoria de cobertura e sobreposição pendentes. CAD4 e CAD5 não iniciadas.
