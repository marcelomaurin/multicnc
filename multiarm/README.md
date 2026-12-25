# MultiArm — automação com braços robóticos

> **Estado (22/12/2026):** ensina, salva e reproduz sequências em simulação, executa scripts Pascal (`.mpas`) com visão (câmera, calibração, áreas e trajetória) e tem os drivers seriais do **Doctor** e de **braços com tradutor de comandos** (ainda não ensaiados na placa real). Padrão de comandos em [docs/PADRAO_COMANDOS.md](docs/PADRAO_COMANDOS.md). Interface nos 11 idiomas da suíte.
> A visão só foi testada com imagens de arquivo e sintéticas. Ainda não existem simulador 3D com colisão nem
> identificação de peças por IA; a fila completa está em [docs/tasks.md](docs/tasks.md).

## Usar

1. **Robô**: escolha no catálogo. O braço **Doctor** (3 servos e pinça no servo 4, como no firmware) e os perfis didáticos
   **articulado de 6 eixos**, **SCARA** e **cartesiano** podem ser simulados; o **delta**
   aparece só como descrição. **Esteira**: eixo linear opcional sob o braço (o carro do
   módulo de transporte do Doctor). Vem ligada no Doctor, com 450 mm de curso, e pode ser
   ligada ou desligada em qualquer robô; os passos já ensinados são ajustados.
   **Curso pelo firmware Doctor**: escolha a porta serial e use "Ler curso" (`POSFIMSERVA`)
   ou "Calibrar e ler" (`CALIBRACAO`, o carro vai aos dois fins de curso). Com "mm por passo"
   vazio, o MultiArm calcula mm/passo = curso ÷ passos; preenchido, calcula o curso. Abrir a
   porta costuma reiniciar a placa, que leva o carro ao início e zera o curso medido. Perfis `CHATGPT.RobotProfile` e JSON do `TAI_Arm_robot`
   podem ser importados.
2. **Conexão**: só equipamentos reais — **Doctor** (protocolo nativo, 9600 bps) ou **braço por
   porta serial com tradutor** (escolha o protocolo). No Doctor, **Conectar** pede confirmação
   antes de abrir a porta (a placa pode reiniciar e mover os servos na hora para 1°, garra fechada);
   a pose inicial segue as linhas `BRACO:eixo=ângulo`, **Habilitar** aguarda o fim da partida
   (`MAN para ajuda` ou prazo) e pede a confirmação do operador (válida até desconectar). A
   velocidade da tela não vale para os servos do Doctor (passo fixo no firmware). Para ensaiar sem
   equipamento, marque **Simulação (sem equipamento)** na lateral.
3. **Manual**: ajuste o alvo de cada junta e da garra; **Mover para o alvo** envia; com
   **Mover ao soltar** cada ajuste é enviado. **Gravar posição**, **Gravar garra** e
   **Gravar espera** acrescentam passos depois do passo selecionado.
4. **Sequência**: edite nome, velocidade, curso e espera de cada passo; suba, desça, duplique
   ou exclua. **Executar** (com repetições) ou **Passo a passo**; **Pausar**, **Seguir** e
   **Parar**. A sequência inteira é validada (limites, garra, velocidade e número de juntas)
   antes do primeiro movimento.
5. **Script**: editor de comandos no padrão MultiArm (sintaxe do Doctor), **Da sequência** /
   **Para a sequência**, abrir e salvar `.mas`, **Traduzir** para o protocolo de outro braço e
   **Editor de comandos...** (protocolos dos braços e comandos do usuário). Abaixo, a sequência convertida
   em programa `.mpas` ([docs/LINGUAGEM.md](docs/LINGUAGEM.md)).
6. **Visão**: cadastro de câmeras (arquivo, webcam ou Kinect), calibração da mesa (4+ pontos), mesa vazia e áreas (`Areas.Definir`), ensino de objetos por retângulo, teste de detecção e prévia de trajetória no braço. Os exemplos prontos ficam em `samples/visao/` (`01_testar_deteccao.mpas` a `05_tampa_azul_tchau.mpas`) e são copiados junto com o aplicativo no instalador.

**Menu**: Arquivo (Abrir, Salvar, Salvar como), Configurações (Parâmetros, calibração dos servos, dispositivo,
editor de comandos e auditoria), Sobre e Sair.

**Ajustar o braço pela foto** (Configurações > Calibrar servos pela câmera): com o braço parado, três fotos de lado dão o
ângulo de todos os segmentos (ombro e cotovelo no Doctor). **Aplicar correção** desloca os ângulos do programa até
baterem com a foto; nada se move. Uma pose só corrige o deslocamento: erro que cresce com o ângulo pede o ensaio abaixo.

**Calibrar servos pela câmera** (Configurações): move uma junta por vez em algumas posições, manda as fotos à API
do Google com a chave do operador, compara o ângulo da foto com o pedido e mostra o erro. A correção (escala e
ajuste por junta) só vale depois de **Aplicar correção** e fica no driver: serve para manual, sequência e script.
Ombro e cotovelo pedem câmera de lado; a base, câmera de cima com o braço esticado.

**PARAR (Esc)** interrompe a sequência e o envio de comandos (no Doctor não há comando de parada:
o movimento em andamento termina na placa). Ele não substitui a parada de emergência física do
equipamento. **Demo** abre um pegar e colocar com o braço Doctor.

Arquivos: sequência `.marm` (JSON `MultiArm.Program`, versão 1, com o perfil do robô dentro),
aberta com `multiarm --file <arquivo.marm>` ou pela bandeja da MultiSuite.

## Segurança

- O robô começa desconectado e desabilitado.
- Apenas o perfil do Doctor libera movimento físico (`ramPhysicalAllowed`, exigindo autorização
  explícita do operador ao habilitar); os drivers reais (`doctor` e `tradutor`) estão registrados
  além do modo simulação.
- Comandos inválidos são recusados antes de transmitir (`TAIRobotSafety`). Um passo só avança
  quando o driver informa **concluído**: recebido não basta. Rejeição, falha, cancelamento ou
  perda de comunicação interrompem a sequência. A falha precisa ser reconhecida, e o robô volta
  desabilitado.
- **Vigia de pessoa (ajuda visual):** opcional na etapa Visão, vigia uma área cadastrada (com mesa
  calibrada e foto da mesa vazia), interrompe o movimento ao detectar mudança na zona ou perda de
  imagem (`sem detector de corpo`) e divide movimentos no Doctor em trechos de até 10° na ordem
  das juntas; só libera por clique explícito do operador. Braço que entra na zona também dispara.
  O operador escolhe a área: nenhuma vem escolhida. A vigia não liga com o robô em movimento, e
  câmera simulada ou foto não serve para o robô real. Com a imagem atrasada, o envio espera; depois
  de 1 s, a vigia dispara. Abrir a porta do Doctor (conectar, detectar, ler ou calibrar a esteira)
  também depende da zona livre.
  **Não é proteção de segurança:** a câmera erra e atrasa; corte de energia físico e distância
  segura continuam obrigatórios.

## Desenvolvimento

| Pasta | Conteúdo |
|---|---|
| `src/core` | `multiarm_catalog`, `multiarm_program`, `multiarm_runner`, `multiarm_guard` (vigia de pessoa) |
| `src/view` | `multiarm_view` (vista ortográfica do braço no Canvas) |
| `src/app` | `multiarm.lpi` e a tela no padrão da suíte (`multiarm_main`) |
| `samples/visao` | exemplos `.mpas` de detecção, transferência, esvaziamento de área e separação por tipo |
| `tests` | `test_multiarm_core`, `test_multiarm_ide`, `test_multiarm_pascal`, `test_multiarm_vision` (console) e `test_multiarm_ui` (interface, `--shots <pasta>` grava capturas) |
| `docs` | requisitos, arquitetura, referências e a fila de tarefas |

O modelo do robô, o contrato de driver, o driver de teste e a validação são da biblioteca
CHATGPT (`pacote/AI Industrial/airobot_*`). O projeto procura primeiro a biblioteca externa e
usa a cópia `third_party/chatgpt/AIRobot` quando ela não tem essas units.

```
lazbuild multiarm/src/app/multiarm.lpi
python tools/verify_suite.py console multiarm
lazbuild multiarm/tests/test_multiarm_ui.lpi && multiarm/tests/test_multiarm_ui
```
