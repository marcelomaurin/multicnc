# Encerramento e reconexão do Kinect — 30/12/2026

Alteração de ciclo de vida: a captura recebe pedido cooperativo de parada, fecha os sensores e o processo pai espera sua saída antes de abrir outra sessão. O prazo gracioso é de 8 s; somente depois ocorre parada forçada, com diagnóstico. O fechamento da janela cancela a tarefa ativa mediante confirmação e encerra a prévia. A enumeração tenta novamente até três vezes. O SDK 1 não deixa uma thread de shutdown abandonada; o supervisor pode interromper o processo se o driver não retornar.

## Validação pendente (Windows, Kinect real)
- Detectar, ver a prévia, detectar novamente e repetir 10 vezes sem retirar o USB.
- Fechar a janela durante a prévia e durante captura; reabrir e detectar.
- Cancelar captura de fundo e scan; verificar saída do processo filho e tentar novo projeto.
- Desconectar durante captura; verificar diagnóstico e reconectar.
- Verificar no Gerenciador de Tarefas se não sobra processo multiscan3d.exe após fechar.
- Verificar o Kinect One e libfreenect também; a alteração do SDK 1 não é aplicada ao SDK 2.

A compilação e a prova com equipamento físico não foram executadas neste ambiente, que não dispõe de FPC/Lazarus nem do Kinect.

## Próximas melhorias solicitadas
- Referência dinâmica da mesa vazia: gravar uma volta completa, alinhar as amostras por ângulo e subtrair a profundidade da mesa na fase correspondente; rejeitar calibração incompleta e mostrar a máscara.
- Auditar a resolução efetiva (captura, voxel, malha completa vs. leve). Não confundir resolução da textura com precisão geométrica.
- Webcam auxiliar: associação automática de pontos RGB, profundidade do Kinect para escala e pose relativa, validação por erro de reprojeção e sincronização. Não exigir ajuste manual se o alinhamento automático for confiável.
