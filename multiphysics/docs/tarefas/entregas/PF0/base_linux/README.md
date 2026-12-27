# PF0: base medida pelo Claude no Linux (27/12/2026)

Responde à dúvida D1 do `AGENTS.md`. Só mede: nenhum arquivo Pascal do MultiPhysics mudou.

- **Fontes:** commit `f97397a`, árvore limpa (`8ee4785` e `6290901` só mudaram documentos).
- **Ambiente:** Linux x86_64, FPC 3.2.2, Lazarus 3.0, GTK2 em tela virtual de 1360 x 880, sem CalculiX.
- **Não feito:** Windows, 1024 x 768 e 150%. `--capture` fixa a janela em 1360 x 880.

## Resultado

| Comando, na raiz | Resultado |
| --- | --- |
| `python3 tools/verify_suite.py console multiphysics` | 41 aprovados, 1 falha ([linhas](testes_console.txt)) |
| `lazbuild --ws=gtk2 -B multiphysics/src/app/multiphysics.lpi` | compilou, saída 0 |
| `test_board_ui`, com `xvfb-run -a` | PASS, 24 verificações |
| `test_document_ui`, com `xvfb-run -a` | PASS, 17 verificações |
| `test_wizard_ui`, com `xvfb-run -a` | **parou**, erro 232 |
| `multiphysics --capture=<tipo> <arquivo.png>`, 13 tipos | 13 imagens em [telas/](telas/) |

## As duas falhas são dos testes no Linux

1. **`test_board_faults`** abre `projects/samples/...` a partir da pasta atual, e o verificador roda na pasta do teste. Chamado da raiz, passa: "PASS defeitos de placa (25 verificacoes)".
2. **`test_wizard_ui`** não liga as threads do Unix e para ao resolver a primeira análise (`SolveClick`). Falta `{$IFDEF UNIX}cthreads,{$ENDIF}` antes de `Interfaces`. O conserto não foi testado.

São correções de teste, para uma tarefa de código. A PF0 só registra.

## Contas repetidas, com a mesma entrada

[Programa](compara_motor.lpr) e [saída](compara_motor.txt). Motor de 1,2 N·m, 80 passos/mm, torque zero a 100 mm/s, alvo de 75 mm/s, aceleração de 1.000 mm/s², percurso de 50 mm.

| Modelo | Carga 0,5 N·m | Carga 0,2 N·m |
| --- | --- | --- |
| `ExecuteSteps(10)` | faz 10, perde 0: não considera a velocidade | faz 10, perde 0 |
| `StepperPulse` x 10 | 0,0785398 rad = 0,125 mm: não usa a carga | igual |
| `TMachineRuntime` | perde 140 passos, o primeiro aos 0,059 s, **e mesmo assim chega aos 50 mm** | chega, sem perda |
| `RunCNCProgram` | acusa a perda na linha 3 e segue até 50 mm, em 0,742 s | sem perda, 0,742 s |

**O que isso mostra:** nenhum dos quatro responde "onde o eixo parou". O `TMachineRuntime` enxerga a posição real e repete os passos, como se houvesse um sensor de posição. Um motor de passo sem sensor não faz isso. A PF1 precisa separar a posição comandada da real.

## Defeitos vistos nas telas

| Onde | Defeito |
| --- | --- |
| Todas | Textos sem acento: "Relatorio", "Resistencia de peca", "Termica", "Maquina CNC" |
| Todas | "Desfa..." cortado; a árvore da esquerda corta os nomes |
| Peças e escoamento | "Escala (0 =" e "VTK (ParaVi..." cortados |
| Termomecânica | "4 Calor, fixacoes e car..." cortado. Fator de segurança 0,70, e nada na tela diz que a peça **não atende** |
| Motor | "Perdas -> ter..." cortado; o selo diz "Sem resultado" com o ensaio pronto |
| Placa | "Reinic..." cortado; resultados sem conclusão |
| Motor, vida útil, flutuação, arrasto | O gráfico junta grandezas de unidades diferentes sem escala no eixo |
| Peças | Reação aparece como "-2.73E-09", que é zero |
| CNC | Barra de cores contínua, de 0 a 2, para três situações: corte, rápido e erro |
| Resultados | A conclusão nunca vem primeiro; é preciso ler a lista |

## Tempos mostrados pelo programa, nos exemplos

Estática 0,6 s; montagem 2,6 s; térmica 0,1 s; termomecânica 0,7 s; vibração 1,8 s; escoamento 33 s. São tempos do cálculo, e não de quanto a tela fica parada.
