# Requisitos funcionais — MultiArm
Decisões do proprietário em 20/12/2026. Todos são requisitos de implementação, não funcionalidades já entregues.

| ID | Requisito | Critério de aceite |
|---|---|---|
| R01 | Portar a ferramenta independente Robo01 do Doctor, preservando sua autoria e referência, para MultiArm; portar também fonte de firmware e arquivos do projeto mecânico de referência. | Fontes rastreáveis, projeto Lazarus compilável e exemplo Doctor independente do módulo laboratorial. |
| R02 | Controle genérico, não limitado ao Doctor: escolher fabricante, modelo e protocolo, com classe específica por equipamento. | Trocar o equipamento sem reescrever a automação; informar capacidades não suportadas. |
| R03 | Catálogo de robôs articulados (vários eixos), SCARA, cartesianos, cilíndricos, polares, paralelos/delta; cobots como categoria de aplicação. | Perfis versionados com geometria, juntas rotativas/prismáticas, limites, ferramenta, comunicação e capacidades reais. |
| R04 | Ensinar movimentos manualmente e registrar sequências reproduzíveis, como no Doctor; salvar, abrir, editar, executar passo a passo, repetir e interromper. | Gravar e carregar a sequência sem perder posições, parâmetros, ordem e temporização. |
| R05 | Editor e executor de scripts Pascal para automação; leitura de sensores/câmeras, espera, operações de garra, condições, repetição e eventos. | Script usa API controlada e resulta no mesmo processo em simulador e dispositivo suportado. |
| R06 | Visão e IA detectam presença, identidade, posição e orientação da peça; se ela estiver deslocada, corrigem movimento nominal para pegá-la e continuam a sequência. | Cenário pick-and-place com peça nominal e deslocada, ambos dentro de tolerâncias; ausência/ambiguidade/fora de alcance interrompe de modo seguro. |
| R07 | Conferir peça agarrada e colocada, orientação e montagem final; falhas registradas e tratadas. | Comparação com resultado esperado, rastreabilidade e política de recuperação limitada. |
| R08 | Múltiplas câmeras configuráveis: escolher ponto e orientação de cada uma, fixa na bancada ou vinculada à articulação, com calibração individual. | Selecionar uma câmera no script; combinar observações sincronizadas e transformadas para uma referência comum quando necessário; reproduzir as câmeras no simulador. |
| R09 | Simulador 3D independente como Cockpit Drone: bancada, robô, peças, ferramentas, câmeras, colisões e telemetria. | Mesmo script e contrato de driver em modo simulado, sem conexão involuntária ao robô físico. |
| R10 | Componentes reutilizáveis na biblioteca CHATGPT, especialmente automação industrial, visão, entradas e scripts; aplicação MultiArm consome a biblioteca. | Nenhuma duplicação injustificada; testes da biblioteca independentes da aplicação. |
| R11 | Controle manual de juntas por interface e joystick, estados e erros; comunicação assíncrona, perfis persistentes e supervisão. | Interface permanece responsiva; limites e perdas de comunicação são tratados. |
| R12 | Segurança física e validação: bloqueio por padrão, limites, parada, confirmação de operação, falha segura, logs e ensaios. | Nenhum movimento físico sem autorização e configuração válidas; parada física independente; testes simulados e físicos diferenciados. |

## Fluxo principal
1. Selecionar robô, ferramenta, ambiente e câmeras; calibrar câmera, base, bancada e TCP.
2. Ensinar e salvar a trajetória nominal A→B, incluindo aproximação, pega, transporte, colocação, retirada.
3. Executar no simulador; deslocar a peça para testar adaptação.
4. Em cada passo visual, verificar identidade, pose e confiança. Calcular diferença entre pose nominal e real, no referencial da base. Replanejar apenas passos dependentes da peça dentro das tolerâncias autorizadas.
5. Validar cinemática, velocidades, limites, colisão, estado da garra e autorização. Executar a trajetória validada.
6. Inspecionar após agarrar e após depositar. Registrar evidências e métricas. Falta de confiança, peça ausente ou condições inseguras exigem pausa/parada, não movimento inventado.
 
A IA não substitui o controlador de segurança nem a programação do processo. O objetivo não é apenas inspecionar, mas adaptar a execução ao ambiente real. A orientação e a posição 3D só podem ser inferidas dentro das capacidades dos sensores e de uma calibração válida.
