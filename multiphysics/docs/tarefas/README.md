# Tarefas do MultiPhysics

Fichas para outra IA executar, refeitas em 27/12/2026 no padrão de [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Substituem a tabela curta que estava no `AGENTS.md` e o antigo `multiphysics/docs/TAREFA.md`, removido.

## Leia antes

1. Este arquivo e `AGENTS.md`, na raiz.
2. [GUIA_DE_INTERFACE.md](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md): princípios, textos, estados, aparência, acesso e teclado valem aqui. As partes sobre conversa e fases são só do MultiProject.
3. [ROADMAP_ROBOTICA_CNC_2026.md](../ROADMAP_ROBOTICA_CNC_2026.md) e [CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md](../CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md): o que o usuário quer.
4. [CONFERENCIA_E_DECISOES.md](../CONFERENCIA_E_DECISOES.md): casos com resposta conhecida e decisões já tomadas.
5. A ficha da vez.

## O programa hoje (0.2.2)

Programa instalado, Lazarus/Free Pascal, montado em código (`src/app/multiphysics_main.pas`, 4.580 linhas). Abre **sem opções**; **Novo teste** mostra 13 tipos e, depois, só as etapas do tipo escolhido. Tem cálculo próprio por elementos finitos, térmica, vibração, escoamento estimado, flutuação, motor, G-code, placa e circuito. Um cálculo já roda em segundo plano (`TSolveThread`); outros cinco pontos ainda travam a tela com `crHourGlass`.

## Tarefas, na ordem

| Tarefa | O que entrega | Depende de |
| --- | --- | --- |
| [PF0](PF0_LEVANTAMENTO.md) Levantamento | O que existe, testado e mapeado | |
| [PF1.0](PF1_0_TESTES_NO_LINUX.md) Testes no Linux | Testes de placa e de tela passando | PF0 |
| [PF1](PF1_EIXO_VIRTUAL.md) Eixo virtual | Motor de passo com massa, torque e perda de passo | PF0 |
| [PF1.T](PF1_T_TRADUCAO.md) Tradução | O programa inteiro nos 11 idiomas | PF1 |
| [PF2](PF2_CNC_TRES_EIXOS.md) CNC de três eixos | G-code seguido no tempo | PF1 |
| [PF5](PF5_BRACO_ROBOTICO.md) Braço robótico | Juntas, alcance e torque | PF1 |
| [PF3](PF3_OPERACAO_NO_TEMPO.md) Operação no tempo | O movimento inteiro, com diagnóstico | PF5 |
| [PF4](PF4_CONTRATO_MULTIPROJECT.md) Pedido e resposta do MultiProject | Simular a pedido, com resultado rastreável | PF3 |
| [PF6](PF6_AGENTE_LOCAL.md) Agente local | O MultiPhysics executa uma ficha | PF4 e a MA11 do MultiProject |

A [PF7](PF7_COMUNICACAO_EMULADA.md), que emula a comunicação serial a partir do firmware, é feita junto com o projeto do MNote2.

**Situação em 27/12/2026, à tarde:** PF0, PF1.0 e PF1 aceitas. O projeto está **parado** até o `AGENTS.md` dizer que voltou; a próxima é a PF1.T. A PF5 em diante espera o usuário.

Uma por vez. A PF5 vem antes da PF3 porque o usuário escolheu o **braço robótico** como primeira referência: o braço do projeto Doctor, descrito em `projects/samples/robo/01_braco_doctor/README.md`. Ele pediu para fazer esse exemplo só depois das pendências atuais: a PF5 constrói a capacidade e não começa o projeto do braço.

## Regras

- **Não refaça o que funciona.** Os 13 tipos e os arquivos `.mphys` continuam abrindo com o mesmo resultado.
- **Biblioteca CHATGPT primeiro.** O que servir a outros programas (motor de passo, perfil de velocidade, linha do tempo, gráfico de séries) nasce lá, com teste, e é copiado idêntico para `third_party/chatgpt`. Pelo GitHub, use o ramo `main` da biblioteca. No computador do usuário, a robótica fica em `C:\projetos\maurinsoft\CHATGPT-robotica`; não mexa em `C:\projetos\maurinsoft\CHATGPT`.
- **Nunca comanda máquina,** porta serial ou laser.
- **Fidelidade sempre à vista:** ESTIMATIVA, ENGENHARIA ou VALIDADO. VALIDADO só com comparação independente. O resultado herda a pior fidelidade dos dados que usou.
- **Faltou dado, diga qual.** Nada de padrão silencioso. "Inconclusivo" nunca aparece como aprovado.
- Unidades internas SI; a tela mostra mm e as unidades de costume. A conversão fica em `multiphysics_units.pas`.
- Cada conta tem a equação e as unidades num comentário curto e um teste com resposta conhecida e tolerância escrita.
- Mesma entrada, mesmo resultado.
- Campo novo de etapa entra com `Reg(...)`, para ser salvo no `.mphys`.
- Trabalhe no ramo `fila`. O envio ao GitHub segue o `AGENTS.md`: com o projeto liberado, envie por partes. Preserve o que não é seu.

## Interface: o que vale para todas

1. **A conclusão vem primeiro.** O topo do resultado diz, em uma frase, o que aconteceu: "O eixo perde passo aos 0,059 s". Gráfico é a prova, e não a resposta.
2. **Normal fica quieto, problema aparece.** Grandezas dentro do limite viram uma linha: "6 grandezas dentro do limite. Ver todas".
3. **Todo problema diz o que resolveria,** com um botão para testar a saída na hora.
4. **Tudo ligado pelo tempo.** Clicar num problema leva o gráfico, o desenho e o cursor ao mesmo instante.
5. **Dizer o que não foi simulado,** sempre, no mesmo lugar.
6. **Entrada com ajuda.** Cada campo tem unidade, faixa de costume e de onde tirar o valor. Vazio obrigatório é apontado no lugar, e não numa janela.
7. Conta que passa de 1 s roda em segundo plano, com andamento e **Cancelar**.
8. Comandado e real nunca se distinguem só pela cor: um é linha cheia, o outro é tracejada.

## Compilar e testar

```
C:\lazarus\lazbuild.exe --cpu=x86_64 --os=win64 --ws=win32 multiphysics\src\app\multiphysics.lpi
python tools/verify_suite.py console multiphysics
```

No Linux: `bash tests/run_all.sh multiphysics`, e os testes de tela (`test_wizard_ui`, `test_board_ui`, `test_document_ui`) com `lazbuild --ws=gtk2` e `xvfb-run`. `--capture=modo arquivo.png` gera imagem de uma tela sem clicar.

## Entrega

Em `multiphysics/docs/tarefas/entregas/<tarefa>/`: `ENTREGA.md` com o que mudou, os comandos e as linhas `PASS`, o que não foi testado e as diferenças da ficha; e as capturas dos estados pedidos, em 1024 x 768, 1360 x 880 e a 150%. Atualize `MANUAL.md` e `AI_GUIDE.md`. No Windows, recompile `bin/multiphysics.exe`.

Preencha também a linha em **Entregas e revisão do MultiPhysics**, no `AGENTS.md`. Não espere a revisão para seguir, a menos que o `AGENTS.md` diga; se algo for devolvido, corrija antes da parte seguinte.

## Quando parar e perguntar

Escreva em **Dúvidas do outro agente**, no `AGENTS.md`, do jeito explicado lá. O Claude responde no mesmo lugar.

Pare quando houver: teste atual que falha sem você ter mexido; ficha em contradição com outro documento; dado físico que só o usuário tem; mudança que alteraria resultado de projeto existente.

**Decisões do usuário ainda em aberto** (não escolha por ele): cenário dentro do `.mphys` ou em arquivo separado (PF4); quais ensaios reais servirão de comparação.

As telas em [telas/](telas/) são desenhos propostos, com dados ilustrativos.
