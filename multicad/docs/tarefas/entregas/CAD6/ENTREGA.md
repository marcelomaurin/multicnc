# CAD6: entrega

O MultiCAD recebe a tarefa do MultiProject, pede à IA a lista de operações, confere, desenha, mede e devolve. **Falta o ensaio com uma IA real**: tudo abaixo usou uma IA de mentira.

## O que mudou

| Arquivo | O que é |
| --- | --- |
| `multicad/src/features/multicad_agentops.pas` | A lista de operações, a origem de cada medida, o desenho e a medição. Sem tela |
| `multicad/src/features/multicad_agentplan.pas` | Do pedido à resposta: estados, retomada, pausa. Sem tela |
| `multicad/src/app/multicad_agentbar.pas` | A faixa, a permissão de envio e a chamada da IA |
| `multicad_main.pas`, `multicad.lpr`, `multicad.lpi` | Só a ligação com a faixa |
| `multicad_view3d.pas` | `SavePicture`: a vista num PNG |
| `multicad_textai.pas` | O tamanho máximo da resposta virou parâmetro; o padrão continua 4096 |
| `multicad_i18n.pas` | 38 textos nos 11 idiomas |

## Como funciona

1. **Nenhuma medida é um número solto.** Os números da ficha viram M1, M2, e a lista da IA só aceita contas com eles ("M1/2 - M3"). "5" é recusado.
2. **A lista é executada antes num documento à parte.** Se falhar, ou se o sólido medir diferente da ficha, volta para a IA com o motivo, até três correções. A peça aberta só é tocada depois que tudo passa.
3. **Medida que falta vira pergunta**, e nada é desenhado antes da resposta. Assunto já respondido não chega de novo à pessoa, e são no máximo cinco perguntas por pedido.
4. **As medidas entregues saem do sólido pronto.** O que não dá para medir fica de fora.
5. Aberto só com `--task`, sem pedido, a faixa oferece "Desenhar com IA" e as perguntas são respondidas ali mesmo.

## Diferenças da ficha

- Esboço e extrusão são uma operação só na lista. Entraram **esfera** e **revolução**, porque o primeiro caso do usuário é uma esfera com suporte.
- O `multicad_modelscript` não foi usado: as operações chamam direto o documento do MultiCAD, que é o que ele também faz.
- Falha da IA não vira `question`: a faixa mostra o motivo e "Tentar de novo", e o MultiProject recebe um `status`. Motivo: o usuário reclamou de pergunta demais.
- "Assumir a peça" ganhou "Entregar ao MultiProject", que mede e entrega o que a pessoa terminou à mão.

## Testes

| Comando | Resultado em 28/12/2026 |
| --- | --- |
| `multicad/tests/test_agentops` | 61, falhas 0, com OpenCascade e só com o núcleo Pascal |
| `multicad/tests/test_agentplan` | 43, falhas 0, nos dois núcleos |
| `xvfb-run -s "-screen 0 1600x1000x24" ./test_agent_ui [pasta]` | 29, falhas 0 |
| `multiproject/tests/test_agent_cycle MULTICAD IA` | 17, falhas 0 no Linux, e 17, falhas 0 com os executáveis de Windows no Wine, por HTTP |
| `test_multicad_ui`, `test_extrude_ui`, `test_plane_cancel_ui`, `test_smart_dimension_ui` | passam |

O último ensaio abre o `multicad` de verdade: a placa de quatro furos vai do pedido ao aceite; o raio que está num requisito é respondido pelo MultiProject sozinho; uma medida que ninguém disse vira dúvida; e o programa derrubado no meio termina com as mesmas operações.

## O que não foi testado

- **IA real**, nenhuma. A qualidade da lista depende do modelo escolhido.
- Windows de verdade: só o Wine.
- `test_selection_ui` não termina na máquina usada, com e sem esta mudança. Os outros testes de tela do MultiCAD não foram rodados aqui; rodam no CI.
- Sem o `mcad_occt.dll`, o núcleo Pascal demora minutos para juntar ou cortar uma esfera na malha fina, e a janela fica parada nesse tempo.
- Os motivos de recusa e o texto do andamento saem só em português.

## Capturas

Oferece: ![](oferece.png)
Pergunta aqui mesmo: ![](pergunta.png)
Desenhando: ![](desenhando.png)
Pronto: ![](pronto.png)
Esperando o MultiProject: ![](espera.png)
Pausado: ![](pausado.png)
A IA falhou: ![](falhou.png)
Sem IA configurada: ![](sem_ia.png)
