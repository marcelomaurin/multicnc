# Tarefas do LaserPCB

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o LaserPCB. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

Importação, camadas, trilhas, componentes, furação, laser, prévia 3D, tradução com 747 textos e **projeto salvo inteiro** em `.lpcb` (`laserpcb_projectfile.pas`). `docs/PENDENCIAS.md` ainda dizia que a sessão não era salva: está corrigido.

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [LP0](LP0_ESTIMATIVA_DE_POTENCIA.md) | Potência sugerida que acerta (relato do usuário); feita com a LA0 |  |
| [LP1](LP1_ACABAMENTO.md) | Textos e campos no padrão |  |
| [LP2](LP2_ENCAIXE_POR_FORMA.md) | Várias placas no material, pela forma real | LP1 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- O LaserPCB prepara e não liga o laser. Parâmetro de material sem ensaio é dito "não ensaiado".
- Câmera física fica fora até o usuário pedir.

## Testar

`python3 tools/verify_suite.py console laserpcb` e os testes de tela.
