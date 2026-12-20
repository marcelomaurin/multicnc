# MultiCAM

CAM/fatiador para CNC Router integrado ao MultiCNC.

## Fluxo
Modelo/contorno -> stock -> ferramenta -> operações -> passes Z -> toolpath -> simulação -> G-code -> MultiCNC.

## Operações alvo
- perfil externo/interno
- pocket
- furação
- faceamento
- gravação
- V-carve (evolução)
- 2.5D por camadas
- relevo 3D (evolução)

## Usinar uma peça do MultiCAD (2,5 eixos)
**Abrir peça (STL/OBJ)...** lê a malha (ou o MultiProject entrega a malha exportada ao lado do
`.mcad`) e lista o que encontrou; cada linha pode ser desmarcada antes de **Gerar percurso**:

| Encontrado na peça | Como é usinado |
|---|---|
| Contorno externo real (L, curvas, recortes) | Perfil por fora compensado pelo raio da fresa, com pontes (campo *Pontes no contorno externo*) |
| Bolsão com fundo plano | Esvaziado por anéis paralelos à parede até o fundo; bolsões com degrau saem do mais raso ao mais fundo |
| Furo passante do tamanho da fresa | Furação com alívio de cavaco no centro |
| Furo ou recorte passante pequeno (até 4× a fresa) | Esvaziado inteiro |
| Furo ou recorte passante grande | Contorno por dentro; o miolo solta no fim |
| Material mais grosso que a peça (profundidade maior que a altura) | Faceamento do excesso antes de tudo |

Ordem: faceamento, bolsões, furos e recortes, contorno externo. Os cortes passantes descem 0,2 mm
abaixo da peça. Zero: canto inferior esquerdo da caixa da peça, Z no topo do material.

Limites, avisados na tela: paredes inclinadas, superfícies curvas em 3D e rebaixos por baixo não
viram percurso; degraus no contorno externo são só avisados; furos menores que a fresa são
ignorados com aviso. A leitura fica em `src/shared/multisuite_partfeatures.pas` (reaproveitável por
outras ferramentas) e o plano em `src/mechanical/multicam_partplan.pas`. Peças de teste em
`tests/fixtures` (geradas por `gerar_pecas.py`).

## Relação com o MakeRouter
Peças de madeira, letreiros e móveis (desenho, relevo e percursos no mesmo programa) ficam no **MakeRouter** (`makerouter/`, em desenvolvimento). Ver `makerouter/docs/TAREFA.md`, decisão D1.

## Segurança
MultiCAM prepara trajetórias; MultiCNC controla a máquina. Dimensões, origem, ferramenta, profundidades, spindle e feeds devem ser conferidos antes da execução física.

### Colisoes no simulador

O simulador permite configurar ferramenta/porta-ferramenta e fixacoes, verificar
o percurso antes de reproduzir e bloquear o primeiro segmento com colisao.
Consulte [uso e limites da verificacao XYZ](docs/COLLISION_DETECTION.md).
## Estratégias modernas (multicam_hsm, multicam_feeds)
- **Trocoidal** (`THSMCAM.TrochoidalSlot`): laços circulares com avanço por volta, engajamento radial baixo e constante, usando toda a altura de corte.
- **Pocket por offsets** (`OffsetPocket`): anéis paralelos ao contorno, de dentro para fora, sem retração, com entrada helicoidal (rampa quando a hélice não cabe).
- **Perfil compensado** (`CompensatedProfile`): offset arredondado pelo raio da fresa, sobremetal, entrada em rampa de 3° ao longo do contorno, passe de acabamento e tabs.
- **Feeds & speeds** (`ComputeFeedsAndSpeeds`): rotação por Vc, avanço por dente, fator de afinamento de cavaco, MRR e potência, limitados pelo spindle.
- **Pós-processador** (`TCamGCode.BuildProgram`): saída modal, cabeçalho com ferramenta e limites, `G4` para o spindle e *arc fitting* G2/G3 (`src/shared/multisuite_arcfit`).

Convenção de sentido com `M3`: concordante = anti-horário em paredes internas e horário em contornos externos.
