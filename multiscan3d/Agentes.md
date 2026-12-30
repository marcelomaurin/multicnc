# MultiScan3D — instruções e fila de trabalho (30/12/2026)

## Escopo e coordenação

Solicitações do usuário em 30/12/2026. Continuar no repositório MultiCNC, pasta `multiscan3d/`, branch principal `fila` (default no GitHub; não criar `main`). Ambiente local Windows: `C:\projetos\maurinsoft\multicnc`. Preservar o `AGENTS.md` geral, trabalhos de outras IAs e a biblioteca CHATGPT original. Antes de editar e publicar, atualizar referências e conferir status/diff. Não usar force-push, não descartar alterações de terceiros, não alterar instaladores/binários até a validação e autorização correspondentes. Este documento é específico do MultiScan3D.

## 0. Preservar a versão que o usuário já utilizou — prioridade imediata

O usuário informou que a primeira digitalização com Kinect físico funcionou, embora com resolução baixa, inclusão da mesa e falha de detecção posterior. Não significa validação integral.

- Referência de base anterior às mudanças experimentais: commit `54466ab21281dd711040bccf82938037b312b6a1` (estado 0.34 na fila).
- Criar e publicar a tag anotada `multiscan3d-base-0.34` nesse commit, antes de iniciar as novas alterações. A tag ainda não consta no GitHub; conferir localmente se já foi criada.
- Não mover uma tag existente. Se existir com outro destino, conferir e consultar o usuário.
- Manter todas as mudanças de desenvolvimento na mesma branch `fila`. Versões experimentais devem ser identificadas por outra tag, não por substituição da base.
- Após concluir, compilar e aprovar os testes, publicar uma nova tag `multiscan3d-multicamera-v1` no commit aprovado; não criá-la antecipadamente.

Comandos para o ambiente local já autenticado (PowerShell ou Git Bash, na raiz do repositório):
```sh
git status --short
git fetch origin fila --tags
git show --no-patch 54466ab21281dd711040bccf82938037b312b6a1
git tag --list multiscan3d-base-0.34
# Se a tag ainda nao existir:
git tag -a multiscan3d-base-0.34 54466ab21281dd711040bccf82938037b312b6a1 -m "MultiScan3D: base 0.34 anterior ao trabalho experimental"
git rev-list -n 1 multiscan3d-base-0.34
git push origin refs/tags/multiscan3d-base-0.34
git ls-remote --tags origin refs/tags/multiscan3d-base-0.34 "refs/tags/multiscan3d-base-0.34^{}"
```
Conferir que o commit resolvido pela tag é o identificador acima antes de publicar. Para a tag experimental, após validação, usar o SHA exato aprovado da fila. Não confundir tag anotada (objeto tag) com o commit resolvido.

## 1. Correção de encerramento e reconexão — implementada, aguardando validação

O usuário testou Kinect Xbox 360: reconheceu e digitalizou uma vez; nas sessões seguintes deixou de aparecer, como se a conexão estivesse presa. A causa em hardware ainda não foi confirmada.

Na base, `StopPreview` aguardava 1,2 s antes de encerrar o processo, enquanto o shutdown do SDK 1 aguardava até 2 s e podia abandonar uma thread. O cancelamento também encerrava processos diretamente.

Commit já publicado na fila: `3cada4f73df36e8ecabc96a542500f0b8bb92078` — "MultiScan3D: encerra capturas e conexoes antes de reabrir o Kinect". Ver `docs/reconexao_kinect.md`.

- Revisar e compilar a correção existente antes de modificações adicionais.
- Encerramento cooperativo da prévia e captura, com espera de saída dos processos filhos, liberação do Kinect, streams RGB/depth, SDK, bibliotecas, handles e demais conexões, inclusive ao sair da aplicação.
- Cancelamento e fechamento durante scan devem pedir confirmação quando houver perda de trabalho. Encerramento forçado apenas como último recurso, registrado com diagnóstico. Não reabrir sessão antes de confirmar a saída da anterior.
- Revisar comportamento se shutdown bloqueia, incluindo execução por linha de comando; nunca sinalizar liberação confirmada se o driver não respondeu.
- Detectar novamente com tentativas limitadas e logs. Mensagem clara de dispositivo ausente, ocupado, sem energia ou falha do SDK; não reiniciar Windows/driver automaticamente.
- Ensaios: abrir/fechar/detectar 10 vezes; cancelar durante prévia, fundo e scan; remover/reconectar USB; verificar processos órfãos; Kinect 360, Kinect One e libfreenect quando disponíveis. Rodar testes simulados e CI. Registrar limitações honestamente.

## 2. Referência do fundo giratório — a fazer (alta prioridade)

Problema observado: fundo fixo foi removido corretamente, mas a mesa giratória entrou no modelo como se fosse a peça. Hoje a captura de fundo em `multiscan3d_job.pas` usa mediana de três quadros estáticos. A subtração em `airgbdscan.pas` compara profundidade por pixel. Já há detecção de fita de marcadores e plano do tampo quando a fita é reconhecida; isso não substitui referência dinâmica.

Requisito do usuário: na própria etapa de fundo, com a mesa vazia, deixá-la girar uma volta e aprender sua aparência e profundidade em movimento. Quando a peça for colocada, excluir o movimento esperado da mesa e preservar apenas diferenças atribuíveis à peça.

Implementação proposta:
1. Manter câmera fixa, capturar fundo RGB-D em uma volta vazia, medir ângulo real por marcadores (preferido) ou estimativa confiável, persistir frames, ângulos, intrínsecos e estatísticas de ruído. Não assumir giro uniforme quando não for comprovado.
2. Construir referência por posição angular, com amostras suficientes, interpolação quando válida, máscara de profundidade confiável e cobertura de 360 graus. Detectar quadro inválido, ângulo incerto e calibração incompleta.
3. Durante scan, localizar a posição angular correspondente e comparar profundidade atual contra referência. Usar diferença maior que tolerância baseada no ruído medido. Tratar pixels sem profundidade como desconhecidos, não automaticamente como peça.
4. Usar plano do tampo e geometria da mesa para excluir suporte, borda, fita, ruído e reflexos sem apagar indiscriminadamente a face inferior do objeto. Preservar pontos da peça próximos ao tampo acima do limite de incerteza.
5. Exibir vídeo, referência angular, máscara da peça e progresso da cobertura na própria interface em tempo real. Avisar se câmera/mesa mudou, se faltam ângulos ou se a separação falha. Permitir recalcular a partir de capturas antigas quando houver referência dinâmica; projetos antigos continuam legíveis.
6. Testes sintéticos com mesa irregular, ruído, giro com paradas, peça assimétrica e simétrica e quadros perdidos; comparação com mesa vazia deve produzir máscara vazia dentro de tolerância. Validar com peça real e mesa real, não apenas simulação.

## 3. Resolução e qualidade da reconstrução — a fazer (alta prioridade)

Relato: modelo 3D gerado com baixa resolução. Antes de mudar parâmetros, comparar os detalhes do sensor, número/qualidade dos frames, cobertura angular, máscara, tamanho efetivo do voxel, TSDF e número de triângulos exportados. Verificar se o usuário está olhando `modelo-leve.stl` ou `modelo.mcad` (importa a malha leve) em vez do `modelo.stl` completo.

- Em `multiscan3d_surface.pas`, `DefaultVoxel` calcula resolução com base na distância e foco, e o limite de memória pode aumentar o voxel. Registrar tamanho solicitado e efetivo em mm.
- Em `SaveModel`, há malha completa e simplificada; manter ambas e permitir escolher a versão completa no MultiCAD (com aviso de custo).
- Criar perfis de resolução/qualidade: automático, rápido, alta qualidade; detectar parâmetros quando possível, sem exigir valores manuais para o fluxo normal.
- Melhorar integração de múltiplos frames por ângulo, redução de ruído, cobertura e fusão; preservar detalhes reais e não inventar precisão a partir de interpolação.
- Mostrar métricas de número de frames válidos, cobertura angular, voxel, triângulos, erros, custo de CPU/memória e regiões não observadas. Exportar geometria completa e leve separadamente.
- Testar peça real de dimensões conhecidas, comparar erro e repetibilidade; textura de alta resolução não prova precisão geométrica.

## 4. Webcam auxiliar e autocalibração integrada ao fundo — experimental, a fazer

Pedido: usar Kinect e webcam simultaneamente, em ângulos distintos. Não criar etapa manual de calibração/tabuleiro como exigência. Aprender a associação das imagens durante a própria captura do fundo vazio. Identificar pontos de referência em comum e triangular por meio do ângulo/posição relativos.

Tecnicamente isso é autocalibração: estimar intrínsecos/distorção e pose relativa automaticamente com validação. A profundidade do Kinect dá referência métrica. Uma webcam RGB comum, sozinha, não fornece profundidade; o modo Kinect existente deve permanecer totalmente funcional sem webcam.

- Detectar webcam opcional, selecionar dispositivos e mostrar ambos os vídeos, sem quebrar o fluxo Kinect-only. Usar APIs apropriadas para Windows/Linux; manter Object Pascal/Lazarus e dependências opcionais separadas.
- Capturar frames com timestamps e estimar latência/desfasamento. Usar pontos estáticos compartilhados do fundo para pose relativa; para a mesa em movimento, comparar quadros sincronizados e/ou ângulo conhecido. Não confundir movimento do objeto com mudança de câmera.
- Extrair características nas imagens (ex. ORB/SIFT conforme biblioteca/licença), correspondência robusta e rejeição de outliers. Obter coordenadas 3D métricas dos pontos RGB-D do Kinect e posições 2D correspondentes na webcam. Estimar pose da webcam via PnP/RANSAC com intrínsecos conhecidos ou estimados, refinar reprojeção; usar correspondência 2D-2D/triangulação apenas quando a geometria, escala e parâmetros necessários estiverem identificáveis.
- Validar número/distribuição de inliers, erro de reprojeção, estabilidade da pose, sobreposição de campo de visão, distância entre câmeras e condicionamento. Não aceitar autocalibração degenerada, cena sem textura, pontos insuficientes, ângulo inadequado ou câmera deslocada. Se necessário, pedir ajuste físico da câmera ou iluminação sem impor calibração manual separada; continuar somente com Kinect.
- Projetar textura da webcam no modelo do Kinect com tratamento de visibilidade, oclusão, distorção, balanço de cor. Usar triangulação de pontos verificáveis e fusão de geometria quando confiáveis. Não afirmar que a webcam aumenta a exatidão apenas por ter mais pixels.
- Salvar pose e intrínsecos estimados, qualidade, unidade mm e referência utilizada, associação temporal e dados de reprojeção. Invalidar automaticamente se uma câmera mudar de posição.
- Fechar todas as conexões Kinect/webcam e liberar processos e buffers em qualquer saída, também em falha de uma câmera.
- Testar Kinect-only sem regressão, webcam ausente/desconectada, ângulos distintos, baixo e alto conteúdo visual, cena plana/degenerada, movimento, sincronismo, textura e pontos 3D sintetizados, e comparar precisão com peça real.

## Ordem de execução e critérios de entrega

| Ordem | Atividade | Estado |
|---|---|---|
| 0 | Publicar etiqueta da base 0.34 | Pendente |
| 1 | Revisar e testar encerramento/reconexão | Código na fila, validação pendente |
| 2 | Fundo giratório dinâmico | A fazer |
| 3 | Resolução e qualidade, sem regressão | A fazer |
| 4 | Webcam + Kinect e autocalibração integrada ao fundo | A fazer |
| 5 | Validar integração, testes reais e etiqueta experimental | A fazer |

Cada atividade deve ter teste e diagnóstico de falhas, atualizar a documentação e informar o avanço. Ver testes do módulo em `tests/`, `docs/testes.md` e o fluxo existente `multiscan3d-ci.yml`. Preservar as verificações existentes, adicionar regressões e não declarar sucesso físico sem evidência. Antes de alterar o executável/instalador, apresentar resultados e confirmar com o usuário.
