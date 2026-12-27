# CM2: salvar o trabalho e gerar uma saída reconhecida

**1. Contexto.** Fechar o programa perde tudo. E o cabeçalho `; MultiCAM -> MultiCNC` não diz a máquina, então o MultiCNC não seleciona a router (BUG-004).

**2. Finalidade.** Voltar amanhã ao mesmo ponto, e abrir no MultiCNC já na máquina certa.

**3. Requisitos atendidos.** BUG-002 e BUG-004, em `docs/bugs.md`.

**4. Entradas.** CM1; `src/shared/multisuite_gcode_writer.pas`; `docs/CONTRATO_GCODE.md`; `aiundohistory`.

**5. Especificação.**

- Arquivo `.mcam` em JSON: peça com caminho relativo e SHA-256, material, fresa, operações marcadas, avanços. Desfazer e refazer.
- Saída pelo **emissor comum**: `; MultiCAM -> MultiCNC (CNC Router)` e as linhas `MS-...`, um arquivo por ferramenta.
- `SuiteCheckGCode` antes de gravar; com erro, nenhum arquivo.
- **Abrir no MultiCNC** pelo lançador.
- Aberto pela suíte com um arquivo, abre o arquivo, e não só põe o nome no título.

**Interface.** Etapa 5: arquivos que vão sair, tempo, tamanho do corte, zero, e a lista de conferência: "Prenda a peça", "Zere X e Y no canto inferior esquerdo". Novo, Abrir e Salvar como nos outros.

**Estados:** sem nome; alterado; peça mudou no MultiCAD (refazer ou manter); peça não encontrada; saída com erro, no campo que causou; pronta.

**6. Interfaces.** O cabeçalho antigo continua sendo lido pelo MultiCNC.

**7. Procedimento.** Formato com teste; saída; abertura; tela.

**8. Decisões.** Emissor comum: um só lugar para acertar.

**9. Proibido.** Gravar com erro. Mudar o emissor sem avisar: ele é de todos.

**10. Riscos.** Números com vírgula no G-code.

**11. Resultado esperado.** Formato, saída e testes.

**12. Pronto quando.**

- ida e volta do `.mcam` idêntica;
- o MultiCNC abre a saída já em CNC Router, provado pela função que reconhece o cabeçalho;
- avanço vazio impede a saída e leva ao campo;
- `--file` abre STL e `.mcam`.

**13. Parar e perguntar.** Se o contrato precisar de campo novo.

**14. Referências.** `makerouter_gcode.pas`.
