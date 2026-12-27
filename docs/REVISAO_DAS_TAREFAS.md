# Revisão das tarefas dos programas (27/12/2026)

Pedido do usuário: ver se as tarefas dos outros programas estão rasas. Ficaram fora o MultiProject e o MultiPhysics, que já têm fichas novas. Comparação dos documentos com o código do ramo `fila` e com os testes de quatro programas, no Linux. Nada foi programado.

**Conclusão:** quase todas estão rasas para passar a outra IA: dizem o que fazer, mas não descrevem a tela, os estados, os números, a prova e quando parar. Pior que isso, **várias estão velhas** e pedem o que já existe. A régua é a de [DOCUMENTACAO_DAS_TAREFAS.md](../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md).

| Programa | Documento | Raso? | Velho? | O que se achou |
| --- | --- | --- | --- | --- |
| MultiAssembly | `multiassembly/docs/TAREFA.md` | Em parte: requisitos bons, fases em uma linha | **Muito** | Diz que tudo está pendente. O código já tem salvar e abrir, biblioteca, união de peças, solver, interferência, lista de materiais e manual em HTML e Markdown, com botões na tela. Não achei desfazer, submontagem nem manual em PDF. |
| MultiCAD | `multicad/docs/TAREFA.md` | Sim, na fase 7 | **Sim** | Desenho 2D consta como pendente, mas já há folha A4/A3, quatro vistas, cotas gerais, DXF e SVG. Faltam linhas ocultas, seção, tolerâncias e PDF. A 3E ainda lista desfazer, converter e deslocar entidades, que existem. |
| MakeRouter | `makerouter/docs/TAREFA.md` | Sim: fase 6 em quatro linhas | Em parte | Caixas das fases prontas continuam desmarcadas. Faltam de verdade: desfazer, soldar e subtrair na tela, texto com fonte e relevo 3D, que o RouterArt já faz. |
| MultiSlicer | `PLANO_TAREFAS.md` e `PLANO_FRAGMENTACAO_3D.md` | Etapas 0 a 9 boas; fragmentação e elevação da mesa rasas | Em parte | O topo da fragmentação diz "não implementado", e há uma primeira versão, sem teste próprio. A elevação da mesa também não tem teste. |
| MultiArm | `multiarm/docs/tasks.md` | **Sim**: cada tarefa em uma linha, sem tela | Em parte | L03, L07, V01 a V03 e A02 constam como não feitas, mas o aplicativo já tem driver, linguagem Pascal, visão e calibração próprios. Falta dizer o que resta de cada uma. |
| RouterPCB | `routerpcb/docs/TAREFA.md` | Não | Não | Pronto. Falta só o ensaio na máquina e trocar o emissor próprio pelo comum. |
| LaserArt | `laserart/docs/LASERART_PLANO.md` | Sim: ideias em uma linha | Pouco | Faltam girar imagem, soldar formas, texto em curva, cópias em grade e compensação do corte. |
| LaserPCB, MakePCB | `docs/PENDENCIAS.md` | Sim: uma frase por item | Sim | O LaserPCB já lista arquivo de projeto `.lpcb`; é preciso conferir quanto ele guarda. No MakePCB falta a tabela de idiomas. |
| MultiCAM | Nenhum | **Não existe lista** | | O cabeçalho do G-code ainda não diz a máquina (parte do BUG-004). |
| MultiCNC, SimuCNC | `docs/bugs.md` | Não: bem escrito | Em parte | A "Prioridade atual" ainda pede os BUG-001 e 003, corrigidos em 24/12. Impressora de resina no SimuCNC é só um título. |
| MultiSuite | `docs/PENDENCIAS.md` | Sim | Sim | Diz que a tela não salva `.msuite` e que dois testes estão fora do catálogo. As duas coisas já existem. |
| RouterArt | `AGENTS.md` | Aceitável | Corrigido agora | A importação no MakeRouter e a saída sem tela já existiam e saíram da fila. |

## Testes rodados (Linux, só os de console)

| Programa | Aprovados | Falhas |
| --- | --- | --- |
| MultiAssembly | 4 | 0 |
| MakeRouter | 1 | 0 |
| MultiSlicer | 9 | `test_fdm_catalog` |
| MultiCAD | 12 | `test_multicad`, `test_sketch_tools`, `test_sketch_trim` |

`test_draft` do MultiCAD conta como aprovado, mas foi pulado por falta do OpenCascade. Não rodei no Windows, nem os testes de tela, nem os dos outros programas.

**Causas, achadas em 27/12/2026.** Nenhuma é defeito do programa; são dos testes no Linux. Quem corrige é a outra IA.

| Teste | Causa | Conserto, provado numa cópia |
| --- | --- | --- |
| Os três do MultiCAD | Programa sem janela no Linux relê os acentos do JSON em dobro | [CAD0](../multicad/docs/tarefas/CAD0_TESTES_NO_LINUX.md) |
| `test_fdm_catalog` do MultiSlicer, linha 40 | Compara `2.85` exato; no Linux a constante tem mais precisão que o campo `Double` | `Abs(C[...].FilamentDia-2.85)<1E-9` |

## Ordem sugerida para refazer

**Feito em 27/12/2026:** todos os programas têm fichas novas em `<programa>/docs/tarefas/README.md`; as do MultiCNC e do SimuCNC estão em [docs/tarefas](tarefas/README.md). A ordem de execução está no `AGENTS.md`. A lista abaixo fica como registro.

1. **MultiCAD:** feito em 27/12/2026, em [multicad/docs/tarefas](../multicad/docs/tarefas/README.md).
2. **MultiAssembly:** refazer a lista a partir do que existe; é a mais enganosa hoje.
3. **MultiArm:** dizer o que resta de cada tarefa e descrever as telas.
4. **MakeRouter e LaserArt:** juntos, porque pedem as mesmas ferramentas de desenho.
5. **MultiSlicer:** fragmentação e elevação da mesa.
6. **MultiCAM, MakePCB, LaserPCB, MultiSuite e SimuCNC:** listas curtas, uma por programa, esvaziando `docs/PENDENCIAS.md`.

As fichas do MultiAssembly já usam o prefixo MA nos requisitos (`MA-P01`), parecido com o das fichas do MultiProject (`MA00`): use outro prefixo ao refazer.
