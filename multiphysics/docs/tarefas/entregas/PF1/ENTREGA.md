# PF1 — registro de implementação e validação (em andamento)

Data: 27/12/2026. Não equivale a Aceita nem a Entregue final.

## Envios

- PF1(a): CHATGPT `77516ba`, correções `16bedc0`; MultiCNC `56eb6d7`. Núcleo determinístico com unidades SI, torque, pulsos, posição real/comandada, limites e risco de queda. Claude aceitou a parte (a).
- PF1(b): MultiCNC `2d490b1`. Tipo virtual_axis e cinco etapas com .mphys. Claude aceitou (b), compilou e executou em Linux.
- PF1(c): `364c175`, gráficos e sugestão simulada de metade da velocidade; `7a3ad0f`, correção da compilação (identificador local Caption); `79af741`, cinco ajustes de interface do Claude; CHATGPT `1e00285`, cancelamento cooperativo; MultiCNC `29d589b`, sincronização; `d68c895`, thread, cancelamento/repetição e testes.
- Este envio acrescenta unidade de torque explícita, conversão centralizada para SI, testes de N cm/kgf cm, compatibilidade dos arquivos virtual_axis anteriores e documentação. Todas as novas frases possuem 11 colunas de tradução. Nenhum instalador ou equipamento foi acionado.

## Evidências já lidas

- Claude, PF1(b): 44/44 console, test_wizard_ui 311, test_board_ui 24, test_document_ui 17. Caso de referência: falha aos 0,0586 s, 39.315 passos perdidos. Captura: [b_resultado.png](capturas/b_resultado.png).
- CI [52056251232](https://github.com/marcelomaurin/multicnc/actions/runs/52056251232): 44 PASS do MultiPhysics; quatro projetos Lazarus OK. Outros projetos tiveram falhas fora da PF1.
- CI [52056596762](https://github.com/marcelomaurin/multicnc/actions/runs/52056596762), console job 160959743013: `PASS multiphysics/test_aimotionaxis PASS aimotionaxis: 2180 verificacoes`, `PASS multiphysics/test_virtual_axis_inputs PASS test_virtual_axis_inputs`, 44/44 do MultiPhysics. Job 160959743479 falhou ao compilar o gráfico por `Duplicate identifier "Caption"`, corrigido em 7a3ad0f; a correção ainda aguarda prova.
- CI CHATGPT Samples Linux x64 52055453720 compilou a unidade aimotionaxis, mas falhou em aidisk.pas:142 (fpStatFS); guardas Linux/Windows 52055037811 falharam por samples não classificados, antes das regressões Pascal. Fora do escopo autorizado.

## Validação pendente (não afirmar PASS)

```sh
python tools/verify_suite.py console multiphysics
lazbuild --ws=gtk2 multiphysics/src/app/multiphysics.lpi
lazbuild --ws=gtk2 multiphysics/tests/test_wizard_ui.lpi
xvfb-run -a multiphysics/tests/test_wizard_ui --shots <pasta>
```

O ambiente deste agente não dispõe de FPC/Lazarus/Xvfb local. Os envios recentes e o teste de cancelamento/unidades precisam ser compilados e executados em CI e pelo Claude. Faltam capturas 1024x768, 1360x880 e 150%, verificação de usabilidade em onze idiomas e Windows. A fidelidade permanece ESTIMATIVA, antiga API e runtimes mantidos; não se promete ensaio físico, marca de motor ou unificação que altere resultado legado. O caso de metade da velocidade é calculado, não uma garantia universal; não há sugestão numérica se a alternativa não passar.

Próxima tarefa somente após a validação da PF1: PF1.T.

## Atualização de CI

- `25c8ba6`: unidade de torque e documentação publicadas.
- [52074044808](https://github.com/marcelomaurin/multicnc/actions/runs/52074044808), [52074354441](https://github.com/marcelomaurin/multicnc/actions/runs/52074354441): 44/44 PASS console do MultiPhysics no commit de correção e no commit de interface. Build Lazarus ainda em andamento. Não são evidências do novo cancelamento/unidades.
- [52074720178](https://github.com/marcelomaurin/multicnc/actions/runs/52074720178), [52074992822](https://github.com/marcelomaurin/multicnc/actions/runs/52074992822): aguardar resultados do fluxo de thread e do mais recente.
- CHATGPT [52074460768](https://github.com/marcelomaurin/CHATGPT/actions/runs/52074460768) compilou a unidade genérica atualizada, falha externa fpStatFS repetida; [52074460757](https://github.com/marcelomaurin/CHATGPT/actions/runs/52074460757) falhou nos mesmos samples antes do teste Pascal. Cópias conferidas por SHA e conteúdo: núcleo `ebb4dc8d7a9869e076ab2b571b1fae283855c06d`; teste `d2c5766109f9221120b3cf8b8a7fa13f3a7d5d7c`.

## CI conferida — 27/12/2026

| Envio | Suite CI | Console MultiPhysics | Lazarus MultiPhysics |
| --- | --- | --- | --- |
| 7a3ad0f | [52074044808](https://github.com/marcelomaurin/multicnc/actions/runs/52074044808) | 44/44 PASS | 4 LPI OK |
| 79af741 | [52074354441](https://github.com/marcelomaurin/multicnc/actions/runs/52074354441) | 44/44 PASS | 4 LPI OK |
| 29d589b | [52074491864](https://github.com/marcelomaurin/multicnc/actions/runs/52074491864) | 44/44 PASS; 2184 verificações aimotionaxis | 4 LPI OK |
| d68c895 | [52074720178](https://github.com/marcelomaurin/multicnc/actions/runs/52074720178) | 44/44 PASS; 2184 verificações aimotionaxis | 4 LPI OK |
| 25c8ba6 | [52074992822](https://github.com/marcelomaurin/multicnc/actions/runs/52074992822) | 44/44 PASS; 2184 verificações aimotionaxis | 4 LPI OK |

No último job console, 161018218921, linhas lidas:
```
PASS multiphysics/test_aimotionaxis PASS aimotionaxis: 2184 verificacoes
PASS multiphysics/test_virtual_axis_inputs PASS test_virtual_axis_inputs
```
No job de compilação 161018218654:
```
OK multiphysics/src/app/multiphysics.lpi
OK multiphysics/tests/test_board_ui.lpi
OK multiphysics/tests/test_document_ui.lpi
OK multiphysics/tests/test_wizard_ui.lpi
```
Os jobs globais terminam com falha em outros programas (por exemplo dependências de MNote2, LaserPCB e sintaxe de MultiArm); o MultiPhysics não apresenta falha nesses registros. O workflow não executa os três testes de interface; OK significa compilado, não PASS da execução.

## Complemento de segurança visual

Risco de queda de carga agora tem precedência na frase de conclusão, inclusive no comando com deslocamento zero. O aviso permanece no texto do resultado e no relatório. Não se informa percurso curto quando não há deslocamento comandado. O teste de tela cobre o eixo vertical de 2 kg com motor de 0,020 N m, parado: alerta em destaque e no relatório, sem sugestão de velocidade e sem mensagem de percurso curto; depois restaura a configuração horizontal e confirma o resultado. Reusa uma frase já traduzida nos 11 idiomas. As cinco novas verificações de tela precisam ser executadas; D3 solicita a prova ao Claude ou autorização para incluir a etapa de CI dedicada à execução da GUI.

## Evidência do complemento `eefd75e` (27/12/2026)

- [Suite CI 52080871723](https://github.com/marcelomaurin/multicnc/actions/runs/52080871723), job console 161037048842: 44 PASS de 44 testes de console do MultiPhysics.
  - `PASS multiphysics/test_aimotionaxis PASS aimotionaxis: 2184 verificacoes`
  - `PASS multiphysics/test_virtual_axis_inputs PASS test_virtual_axis_inputs`
- Job Lazarus 161037048560: `OK multiphysics/src/app/multiphysics.lpi`, `OK multiphysics/tests/test_board_ui.lpi`, `OK multiphysics/tests/test_document_ui.lpi`, `OK multiphysics/tests/test_wizard_ui.lpi`. As cinco novas verificações estão compiladas, mas não foram executadas por esse fluxo.
- O resultado global é failure por erros em outros módulos, não pelo MultiPhysics. [Linux Packages 52080871735](https://github.com/marcelomaurin/multicnc/actions/runs/52080871735) também falha em código externo à PF1: MultiArm (amd64/arm64) e preflight do G-code (ARMv7). Sem alteração fora do escopo.
- D3 permanece **Para**: testes de tela e capturas aguardam prova do Claude ou autorização para CI dedicada. PF1(c) não está aceita nem entregue definitivamente. PF1.T/PF2 aguardam a resolução indicada pelo Claude.

## Revisão do Claude e correções da manhã de 27/12

D3 fechada pelo Claude (commit-base `1ef6a86`): console 44/44, wizard 344, board 24, document 17; núcleo genérico idêntico nos dois repositórios. PF1(c) aceita pelo Claude com quatro correções obrigatórias. O usuário confirmou a autorização D3B; dúvidas seguintes pelo AGENTS.md. A prova anterior se refere ao código antes deste envio.

1. Aplicativo Linux: `cthreads` antes de `Interfaces`; captura do executável exige resultado válido, não apenas janela aberta.
2. Área útil: tamanho inicial limitado ao monitor, mínimos compatíveis e rodapé reajustado; captura de 1024x768 para revisão.
3. Escala dos três gráficos: 10% de margem inferior e superior, linha verde de dois pixels, tracejado explícito por coordenadas; não altera séries nem dados físicos.
4. Resultado ocupa toda a área central, escondendo log vazio e divisor exclusivamente nessa etapa; desfazer/refazer/relatório alargados. Checks de UI adicionados sem retirar os antigos.

**D3B — CI:** `python3 tools/verify_suite.py gui --run` roda cada teste com compilação bem-sucedida, mesmo se projeto não relacionado falhar, preservando o erro global. Os três testes MultiPhysics têm timeout de 200 s, diretório temporário de configuração por execução, resumo PASS do próprio teste e logs; wizard/board salvam imagens por `--shots`. A captura real `--capture=virtual_axis` roda em Xvfb de 1360x880 e 1024x768, verifica exit code, PNG e dimensões. O workflow publica `multiphysics-gui-evidence` mesmo com falhas. Nenhuma alteração de lógica dos testes de outros módulos ou equipamento real.

Validação local do runner Python: `py_compile`, leitura YAML e cinco cenários simulados (todos OK, falha de compilação externa, falha de compilação do próprio teste, ausência do resumo PASS, captura maior que a tela), com retorno global 1 quando há falha. Essas verificações são do runner, não substituem execução real Lazarus. Compilador e Xvfb indisponíveis localmente; aguardar Suite CI e capturas para conferir os quatro ajustes, inclusive 150% (não medido). Próxima tarefa liberada pelo Claude: PF1.T; se CI falhar pelo envio, corrigir primeiro.
