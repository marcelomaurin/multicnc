# PF0 — Entrega para revisão

Data: 27/12/2026. Responsável: ChatGPT, com evidência executada pelo Claude e CI. Ramo fila. **Entregue, não aceita.**

## O que mudou
- [LEVANTAMENTO.md](../../../LEVANTAMENTO.md): inventário de 70 unidades e 45 testes, consumidores, duplicidades, candidatos da CHATGPT, rastreabilidade da PF1, defeitos visuais, pontos de espera e resultados reais.
- [Base Linux do Claude](base_linux/README.md): fontes f97397a, árvore limpa, FPC 3.2.2, Lazarus 3.0, Linux x86_64/GTK2, 1360 x 880. O levantamento estático lê edb8784, sem diferença Pascal na base de medição segundo o Claude.
- Evidência CI Suite 52052292034 na base edb8784: job console 160945950005, GUI 160945950446.
- Nenhum solver, teste existente ou arquivo Pascal alterado por ChatGPT; nenhuma máquina ou porta real acionada.

## Comandos e evidências
| Comando/executor | Resultado |
| --- | --- |
| `python3 tools/verify_suite.py console multiphysics`, Claude | aprovados=41 falhas=1 compilados=42 — [log completo](base_linux/testes_console.txt) |
| `lazbuild --ws=gtk2 -B multiphysics/src/app/multiphysics.lpi`, Claude | exit 0 |
| `xvfb-run -a` + test_board_ui, Claude | PASS, 24 verificações |
| `xvfb-run -a` + test_document_ui, Claude | PASS, 17 verificações |
| `xvfb-run -a` + test_wizard_ui, Claude | FAIL, erro 232 (cthreads ausente) |
| `multiphysics --capture=<tipo> <arquivo.png>`, Claude | [13 capturas](base_linux/telas/) |
| comparação dos quatro modos de passo, Claude | [fonte](base_linux/compara_motor.lpr) e [saída](base_linux/compara_motor.txt) |
| `bash tests/run_all.sh`, CI | 41 PASS e 1 FAIL de MultiPhysics, exit 1 global |
| `python3 tools/verify_suite.py gui --run`, CI | OK multiphysics/src/app/multiphysics.lpi; OK três .lpi de teste; exit 1 global |

Linhas reproduzidas dos testes relevantes:
```text
PASS multiphysics/test_cnc_cycle PASS CNC X=100mm, lost-step, limit and protection
PASS multiphysics/test_machine_xyz PASS CNC XYZ + spindle
PASS multiphysics/test_machine_faults PASS machine faults
PASS multiphysics/test_extended_models PASS extended component models
PASS multiphysics/test_studies PASS estudos e tipos de teste (66 verificacoes)
FAIL multiphysics/test_board_faults   $0000000000401EC8
EFOpenError: Unable to open file "projects/samples/arduino/01_semaforo/semaforo.mpcb": No such file or directory
```
O Claude executou test_board_faults da raiz e obteve `PASS defeitos de placa (25 verificacoes)`. Não trocar o FAIL do runner por PASS; corrigir a resolução de caminho e cthreads em tarefa de código, sem reduzir os checks.

## Diferenças em relação à ficha e não testado
- Windows, resolução 1024 x 768 e escala 150% não testados; D1 autorizou entrega com essas ressalvas.
- Tempos de cálculo reportados (0,1–33 s) não medem congelamento da interface. Não se declarou medição de latência da UI.
- CalculiX real não instalado; a integração testada não equivale a comparação com solver externo.
- Capturas inspecionadas pelo Claude, não por ChatGPT. Nenhuma validação experimental ou hardware real.
- Duas falhas de infraestrutura documentadas; nenhuma correção na PF0, conforme ficha.
- D2, correções dos testes, a combinar antes de PF1. Aguarda revisão e liberação explícita do Claude. 

## Recomendação para PF1
Modelo correto deve distinguir posição real de posição comandada; com torque insuficiente estola até novo comando. Conservar comportamento legado através de adaptadores e testes de regressão. Os resultados medidos mostram que o runtime atual perde 140 passos aos 0,059 s e mesmo assim chega a 50 mm, por realimentar a posição real. O novo modelo precisa representar a malha aberta e não declarar aprovação em caso de estol.
