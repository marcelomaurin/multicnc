# MultiCNC: regras e pendências

Só o Claude trabalha neste projeto (decisão do usuário em 22/12/2026). O usuário decide prioridades e autoriza commit, push, exclusão e publicação. O histórico das tarefas aceitas, entregas e recados está em `.claude/AGENTS-historico-2026-12-22.md` e `.claude/AGENTS-historico-2026-12-22-b.md`.

## Regras

- Trabalhe na branch `fila`. Antes de editar, veja `git status` e `git diff` e preserve alterações não commitadas que não são suas.
- Textos de tela em português, passando pela tradução (`SuiteTr` e a tabela do programa).
- Nada que mova máquina, ligue laser ou abra porta serial pode acontecer sem uma ação explícita do usuário. Os testes não usam porta real.
- Não afrouxe um teste para ele passar. Coloque a condição dentro do `Check`: um `if` que pula o bloco esconde a falha. Confira a linha `PASS` de cada teste, não só `falhas=0`.
- Em tela, olhe também as capturas.
- Diga o que não foi testado.
- Depois de aprovar uma mudança, copie o executável recompilado para `bin/`. O instalador só é gerado a pedido.
- No MultiArm valem também as regras de `multiarm/docs/tasks.md`.

Comandos (na raiz, Windows):

```
C:\lazarus\lazbuild.exe <pasta>\tests\<teste>.lpi
python tools/verify_suite.py console <modulo>     (use . para o MultiCNC)
```

Defina `FPC=C:/lazarus/fpc/3.2.2/bin/x86_64-win64/fpc.exe`. Nos testes de tela, aponte `MULTISUITE_CONFIG_DIR` para uma pasta temporária.

## Pendências

O Claude executa estas tarefas, na ordem.

### Pronto em 22/12/2026

- **R4 a R7, L2 e T5 a T8.**
- **Texto (R5):** `laserart_fontoutline.pas` usa o contorno da própria fonte. Erro máximo medido em letra de 60 mm: 0,032 mm (era 1,5). Vale para textos novos ou editados; arquivo antigo mantém o contorno salvo.
- **Objeto marcado (`TLAShape.Uid`):** operação criada com objetos selecionados vale só para eles, e figura ou texto do relevo acompanha o desenho. Use `TRAProject.MarkShape`, `AddOpForShapes` e `AddReliefComp`.
- **Ordem de saída:** relevo, rebaixo, V-Carve, gravação, furos, recorte por dentro, na linha e por fora.
- **T5 e T6:** soltar o botão de segurança, soltar a alavanca, desconectar ou trocar de janela para o braço no meio do movimento (`FJoyControl.Moving`, `JoyStop`). Provado só em simulação: falta o robô real, e o Doctor não tem parada durante o movimento (E01).
- **MultiArm, menu:** Arquivo (Abrir, Salvar, Salvar como), Configurações (Parâmetros, calibração, dispositivo, comandos, auditoria), Sobre e Sair.
- **MultiArm, calibração dos servos pela câmera:** `multiarm_gemini.pas` (API do Google, chave do usuário), `multiarm_servocal.pas` (ensaio e conta) e `multiarm_servocalform.pas` (tela). A correção por junta fica no driver serial, em `multiarm_servos.ini`, e só vale depois de Aplicar. De lado, o ângulo real sai da foto sem adivinhar (servo invertido ou longe do centro também); **Tirar foto** não envia nada, um retângulo escolhe o pedaço enviado e **Testar foto** compara o ângulo da foto com o do programa. Com a correção, ângulo que o servo não alcança é recusado. Abrir o Kinect não mexe mais no motor (`aikinectsensor.pas`, também na CHATGPT-robotica). Provado com câmera, Google e Doctor de mentira: faltam a chave, a câmera e o braço reais. Decisão do usuário (22/12/2026): calibrar os ângulos antes de rodar o script da tampa. A tampa fica **em cima da placa do carro**, que anda com o braço: o script 05 ainda supõe tampa na mesa e precisa de versão própria, com o ombro medido a partir da placa (uns 75 mm pela foto, falta a régua).
- **Script de referência:** `multiarm/samples/visao/05_tampa_azul_tchau.mpas` (pega a tampa azul, dá tchau, anda 10 cm e solta do mesmo lado). Provado só na mesa virtual, também com o braço do usuário: `multiarm/samples/perfis/doctor_bancada.json` (ombro a 85 mm da mesa = 50 da base + 35 da placa do carro, 70 e 92 mm até a ponta da garra; medidas de 22/12/2026). Porta do braço: COM11. Câmera: Kinect. Falta o usuário confirmar que os 35 mm são da placa até a mesa.
- **Posição da esteira (`POSSERVA`):** usa os mm por passo informados, a mesma escala dos comandos; a proporção do curso só vale sem eles.
- `bin/multiarm.exe` traz tudo isso e também as mudanças não commitadas do outro programa em `multiarm/` (menus, câmera, driver serial, auditoria), que foram lidas e passam nos testes. `multiarm/projects/` é só documentação e fotos. `bin/multiarmc.exe` foi apagado por outro programa e continua assim: dá para recuperar do git.
- **T7:** o ajuste de velocidade vale para toda linha com F, menos `$...` e `G38`.
- **T8:** o erro era do teste, que dependia da ordem dos grupos e da pasta atual.
- Rode `test_multiarm_pascal` sem `MULTISUITE_CONFIG_DIR`: ele confere a pasta padrão.

### Conhecido e ainda não corrigido

- O instalador 0.25 tem a versão do RouterArt anterior às correções de R2 a R7: não serve para cortar relevo.
- As mensagens de erro do cálculo do RouterArt aparecem só em português.
- P2 (vigia de pessoa do MultiArm): falta ensaiar com webcam ou Kinect e com o Doctor de verdade.

## Referência

### RouterArt: arte e peças de madeira na CNC Router

Objetivo do usuário (22/12/2026): preparar peças de madeira e gerar o G-code. **Quem usina é o MultiCNC**: o RouterArt não abre porta serial nem move a máquina. Referências de fluxo: Vectric VCarve/Aspire, ArtCAM e Carveco (preparar o material, desenhar, criar o relevo, escolher ferramentas e percursos, simular, gerar), com o editor do LaserArt. Não copie marca, ícone nem arte desses programas.

Prioridades do usuário: **transformar imagem em relevo já na primeira entrega**; desenhos, figuras e textos são obrigatórios; interface no padrão do MultiCNC.

O que já existe e deve ser **usado, não copiado** (coloque as pastas no `OtherUnitFiles`):

| Necessidade | Onde está |
| --- | --- |
| Desenho, figuras, texto, imagem, caneta, seleção, zoom | `laserart/src/core/laserart_model.pas`, `laserart_geom.pas`, `laserart_imaging.pas`, `laserart/src/ui/laserart_editor.pas` (`TLAEditor`) |
| Importar SVG / DXF | `laserart_svgimport.pas` / `makerouter/src/geom/makerouter_import.pas` |
| Material, zero virtual, ferramentas, percursos | `makerouter/src/core/makerouter_types.pas`, `makerouter_project.pas` (`TMRProject`) |
| Perfil com pontes, bolsão com ilhas, furação, gravação, V-Carve | `makerouter/src/cam/makerouter_cam.pas` (`MRGenerateAll`) |
| G-code no contrato da suíte | `makerouter/src/export/makerouter_gcode.pas` (`MRBuildPrograms`) |
| Simulação por mapa de alturas | `makerouter/src/sim/makerouter_sim.pas` (`TMRStock`) |

Regras do RouterArt:

- Este arquivo vale mais que `routerart/docs/ATIVIDADES.md`, `ROUTERART_PLANO.md` e `AI_GUIDE.md`.
- Interface: `TSuiteHeader`, `TSuiteButton`, `TSuiteSectionTitle`, cores `clSuite...` e ícones `sik...` de `multisuite/src/core`, com seletor de idioma no cabeçalho, como no LaserArt e no MakeRouter. Nada de `TButton` ou `TBitBtn` crus. Todo texto por `SuiteTr`, com `routeart_i18n.txt` gerado por `tools/gen_app_i18n.py`.
- Z = 0 no topo do material e cortes em Z negativo é o padrão. A opção "Z na mesa" já existe em `TMRMaterial.DatumZ`; não crie outro campo.
- A primeira linha do programa é `; RouterArt -> MultiCNC (CNC Router)`, seguida das linhas `; MS-...` de `docs/CONTRATO_GCODE.md`. Só `; RouterArt` não é reconhecido pelo MultiCNC.
- Toda saída passa por `SuiteCheckGCode` e respeita `MULTICNC_MAX_PROGRAM_BYTES`. Com erro, nenhum arquivo é gravado.
- Nos testes, coloque a condição dentro do `Check`. Um `if` que pula o bloco esconde a falha.

### Objetivo do usuário: transferir tudo de uma área para outra

O braço leva para a área de saída tudo o que estiver na área de entrada, com webcam ou Kinect. Decisão do usuário em 21/12/2026: **nada pode ser fixo**. Quem manda é um programa em linguagem com a estrutura do Object Pascal, com comandos a mais para câmera, detecção, posição, trajetória e áreas de entrada e saída.

A linguagem está em `multiarm/docs/LINGUAGEM.md`, os exemplos em `multiarm/samples/visao/*.mpas` e o protótipo do Claude em `multiarm/tools/proto_linguagem.lpr`. Não mude a especificação sem perguntar ao usuário.

Regras da biblioteca:

- Trabalhe em `C:\projetos\maurinsoft\CHATGPT-robotica`, ramo `feat/multiarm-robotica`.
- Não altere `C:\projetos\maurinsoft\CHATGPT`: ela está em outro ramo, com trabalho da impressora.
- Unidades novas sem tela, com teste em `tests/` incluído em `run_pascal_regressions.py`. Depois, copie as unidades para `third_party/chatgpt` no MultiCNC.

### MNote2 como IDE do MultiArm

O usuário decidiu em 21/12/2026 que os programas `.mpas` são escritos no MNote2, com realce, autocompletar e integração com o MultiArm. A especificação é `multiarm/docs/INTEGRACAO_IDE.md`. O projeto fica em `C:\projetos\maurinsoft\MNote2`, ramo `master`, e já tem alterações não commitadas em cerca de 20 arquivos: preserve todas, não troque de ramo e não faça commit. Lá valem as mesmas regras fixas deste arquivo.

## O que falta no MultiArm e depende do usuário

A fila completa está em `multiarm/docs/tasks.md`. Não comece estes itens sem a decisão indicada.

| Falta | Tarefas da fila | Depende de |
| --- | --- | --- |
| Detectar colisão | parte de L05 e L08 | C1 |
| Simulador 3D com bancada e peças | S01, S02 | C1 |
| Script Pascal com condições, laços e sensores | L07, A02 | C5 |
| Várias câmeras ao mesmo tempo, identificar a peça por IA e montagem | V04 a V06, A03, A04 | C8 |
| Drivers de braços comerciais (UR, ABB, KUKA, FANUC, Yaskawa, Dobot, UFACTORY) | E02 a E08 | escolher qual marca vem primeiro |
| Firmware do Doctor com parada durante o movimento | E01 | T4 e uma placa para compilar e testar |
| Ensaio na placa real | Q03 | o usuário presente na bancada |

O usuário autorizou em 21/12/2026 alterar a biblioteca CHATGPT. 

## Fila de espera dos outros programas

- Tabela de idiomas do MakePCB.
- Impressora de resina no SimuCNC.
- Fluxo RouterArt -> MakeRouter -> MultiCNC (anotado em 22/12/2026 após projeto prático `projects/face_cristo/`):
  - `MakeRouter.ImportRouterArt`: importar também material, datum, ferramentas e operações (hoje importa só as formas vetoriais);
  - Relevo 3D e texto com contorno de fonte no MakeRouter (Fase 6 / paridade com `laserart_fontoutline.pas`);
  - Padronizar extensão de G-code (`.nc` no RouterArt vs `.gcode` no MakeRouter);
  - MultiCNC (`CONTRATO_GCODE.md`): desenho do ponto de zero, uso de `MS-BOUNDS` no Frame/soft limits e aviso de troca de ferramenta (`MS-TOOL`, `MS-STAGE`) entre arquivos;
  - Modo `--export` sem GUI no `routeart.exe` e `makerouter.exe`.
