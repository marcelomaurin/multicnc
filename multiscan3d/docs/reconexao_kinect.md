# Encerramento e reconexão do Kinect — 30/12/2026

Alteração de ciclo de vida: a captura recebe pedido cooperativo de parada, fecha os sensores e o processo pai espera sua saída antes de abrir outra sessão. O prazo gracioso é de 8 s; somente depois ocorre parada forçada, com diagnóstico. O fechamento da janela cancela a tarefa ativa mediante confirmação e encerra a prévia. A enumeração tenta novamente até três vezes. O SDK 1 não deixa uma thread de shutdown abandonada; o supervisor pode interromper o processo se o driver não retornar.

## Medido no Kinect 360 real em 02/01/2027 (Kinect10.dll 1.7)

O usuário relatou falha na segunda varredura: `Falha ao capturar profundidade (HRESULT=0x83010001)`, que quer dizer "nenhum quadro no prazo".

| Medida | Resultado |
| --- | --- |
| Profundidade depois da cor, ao abrir | de 0,1 a 1,5 s; o programa esperava 1 s |
| `NuiShutdown` em sessão curta | de 1 a 13 s |
| `NuiShutdown` depois de uns 15 s de uso | não voltou em mais de 35 s, na thread principal ou em outra |
| Abrir com outro processo ainda fechando | `0x83010009`, sensor em uso |
| Abrir logo depois que o processo termina | funciona |

Por isso:
- `Close` espera `NuiShutdown` por 3 s. Sem resposta, `EndCaptureProcess` termina o processo de captura, e é isso que solta o sensor. A `Kinect10.dll` não é mais descarregada.
- O primeiro quadro de cada canal tem 8 s. Sem imagem, o sensor é aberto de novo uma vez.
- Sensor em uso: tenta por 20 s antes de desistir, e diz que outro programa está usando.
- No Windows, a prévia e a captura entram num grupo de processos que termina junto com a janela. Em 30/12 uma prévia sobrou aberta, provavelmente depois de um erro da janela.

Prova: 8 ciclos seguidos de prévia de 18 s e fundo, sem falha; a janela detectando de novo e reabrindo o vídeo; a janela morta à força, sem sobrar captura; e a varredura passando da contagem, onde antes falhava. Numa dessas varreduras houve 24 s sem quadro com o computador muito carregado; em 60 s de captura seguida depois, a maior espera foi de 0,34 s. `tests/integration/test_kinect_reopen` repete o defeito com uma `Kinect10.dll` simulada (`fake_kinect10.lpr`).

## Validação pendente (Windows, Kinect real)
- Detectar, ver a prévia, detectar novamente e repetir 10 vezes sem retirar o USB.
- Fechar a janela durante a prévia e durante captura; reabrir e detectar.
- Cancelar captura de fundo e scan; verificar saída do processo filho e tentar novo projeto.
- Desconectar durante captura; verificar diagnóstico e reconectar.
- Verificar no Gerenciador de Tarefas se não sobra processo multiscan3d.exe após fechar.
- Verificar o Kinect One e libfreenect também; a alteração do SDK 1 não é aplicada ao SDK 2.

Da lista acima, falta: fechar a janela e cancelar com o mouse durante a captura, desligar o USB no meio, Kinect One e libfreenect.

## Próximas melhorias solicitadas
- Referência dinâmica da mesa vazia: gravar uma volta completa, alinhar as amostras por ângulo e subtrair a profundidade da mesa na fase correspondente; rejeitar calibração incompleta e mostrar a máscara.
- Auditar a resolução efetiva (captura, voxel, malha completa vs. leve). Não confundir resolução da textura com precisão geométrica.
- Webcam auxiliar: associação automática de pontos RGB, profundidade do Kinect para escala e pose relativa, validação por erro de reprojeção e sincronização. Não exigir ajuste manual se o alinhamento automático for confiável.
