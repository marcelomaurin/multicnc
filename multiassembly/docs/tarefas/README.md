# Tarefas do MultiAssembly

Fichas para a outra IA (o Claude documenta e revisa). Só comece quando o `AGENTS.md` disser que o projeto atual é o MultiAssembly. Padrão: [DOCUMENTACAO_DAS_TAREFAS.md](../../../multiproject/docs/DOCUMENTACAO_DAS_TAREFAS.md). Interface: [guia](../../../multiproject/docs/tarefas/GUIA_DE_INTERFACE.md), seções 2, 3, 6 a 9 e 12.

## O que existe, conferido no código em 27/12/2026

O [TAREFA.md](../TAREFA.md) diz que tudo está pendente, e não está mais. Ele vale pelos **requisitos** (`MA-P01` e outros) e como histórico; o andamento é este.

| Parte | Situação |
| --- | --- |
| Salvar, abrir, novo, demonstração | Pronto |
| Biblioteca com fixadores, rolamentos, motores, cabos | Pronto, de `models/components` |
| Unir por face, furo ou eixo, clicando na vista | Pronto (`multiassembly_mates`) |
| Juntas, movimento e graus de liberdade | Pronto, simples (`multiassembly_solver`) |
| Conferência elétrica, lista de materiais em CSV e JSON | Pronto |
| Manual em HTML e Markdown, com etapas | Pronto, **sem imagem** |
| Exportar para o MultiPhysics | Pronto, inicial |
| Colisão | **Enganosa:** compara caixas sem girar e grava sempre volume 1 |
| Desfazer, submontagem, manual em PDF, importar peça do MultiCAD | Falta |

![Tela de hoje](telas/hoje.png)

## Ordem

| Tarefa | Entrega | Depende de |
| --- | --- | --- |
| [AS0](AS0_ACABAMENTO.md) | Tela inteira, sem sobreposição |  |
| [AS1](AS1_DESFAZER.md) | Ctrl+Z em tudo | AS0 |
| [AS2](AS2_COLISAO.md) | Colisão e folga de verdade | AS1 |
| [AS3](AS3_PECAS_DO_MULTICAD.md) | Peça do MultiCAD e placa do MakePCB na montagem | AS1 |
| [AS4](AS4_SUBMONTAGEM.md) | Conjuntos dentro de conjuntos | AS3 |
| [AS5](AS5_MANUAL_ILUSTRADO.md) | Manual com imagens e PDF | AS2, AS4 |

## Regras

- Uma tarefa por vez, no ramo `fila`. Arquivo antigo abre igual.
- Antes de criar uma unidade, procure na biblioteca CHATGPT e em `third_party/chatgpt`. O desfazer usa `aiundohistory`.
- Texto novo já nos 11 idiomas, com teste que varre a janela, como na [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md).
- Dúvidas em "Dúvidas do outro agente", no `AGENTS.md`. Entrega em `docs/tarefas/entregas/<tarefa>/`.
- `.massembly` é lido pelo MultiPhysics e pelo MultiProject: campo novo é opcional.

## Testar

`python3 tools/verify_suite.py console multiassembly` (4 testes em 27/12/2026) e a compilação do aplicativo com `lazbuild --ws=gtk2`.
