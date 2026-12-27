# Tarefas do LaserArt

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o LaserArt. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

Editor completo: SVG, texto com contorno de fonte, imagem, formas, engrenagem, caixa com encaixe, 30 camadas, desfazer, teste de material, prévia e envio ao MultiCNC. Faltam poucas coisas, listadas como ideias em [LASERART_PLANO.md](../LASERART_PLANO.md).

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [LA0](LA0_ESTIMATIVA_DE_POTENCIA.md) | Potência sugerida que acerta (relato do usuário); junto com a LP0 |  |
| [LA1](LA1_ACABAMENTO_E_IMAGEM.md) | Tela que cabe e imagem girada |  |
| [MR2](../../../makerouter/docs/tarefas/MR2_FERRAMENTAS_DE_DESENHO.md) | Soldar, subtrair, afastar, repetir e compensar o corte | feita junto com o MakeRouter |
| [LA2](LA2_TEXTO_EM_CURVA.md) | Texto em arco e em contorno | MR2 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- O LaserArt prepara e não liga o laser. Camada nova começa com velocidade e potência zeradas, e continua assim.

## Testar

`python3 tools/verify_suite.py console laserart` e os testes de tela com `xvfb-run -a`.
