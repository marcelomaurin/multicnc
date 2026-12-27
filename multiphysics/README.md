# MultiPhysics 0.2.2
Ferramenta da suite MultiSuite para simular fisicamente uma montagem proveniente do MultiAssembly.
Manual do usuario: [manual ilustrado (PDF)](../docs/Manuals/Manual_do_Usuario_MultiPhysics_0.2.0.0_PT-BR.pdf) · [resumo tecnico](docs/MANUAL.md). Tarefas atuais: [docs/tarefas](docs/tarefas/README.md); casos de conferência e decisões: [docs/CONFERENCIA_E_DECISOES.md](docs/CONFERENCIA_E_DECISOES.md).
Exemplos: [models/multiphysics](../models/multiphysics/README.md).

## O que faz (e com que fidelidade)
| Area | Como | Fidelidade |
|---|---|---|
| Estrutural estatica linear | FEM proprio TET4/TET10, fixacao, deslocamento, forca, pressao, gravidade | ENGENHARIA com convergencia < 5% |
| Termica permanente | conducao, temperatura, fluxo, conveccao, potencia dissipada | ENGENHARIA com convergencia < 5% |
| Termomecanica | campo termico como carga de dilatacao | ENGENHARIA com convergencia < 5% |
| Modal | iteracao em subespaco, frequencias, formas, massa efetiva | ENGENHARIA com convergencia < 5% |
| Contato | colado (sem atrito/separacao) entre pecas e entre primitivas | idem a analise |
| CalculiX (opcional) | mesmo modelo em .inp, executa o ccx, le o .frd | ENGENHARIA (externo) |
| Sistema eletromecanico | fonte, PWM, motor DC com indutancia, carga, sensor, PI | ESTIMATIVA |
| CNC virtual | G-code conferido no curso, velocidade e torque; rampa, estol, homing, falhas | ESTIMATIVA |
| Circuitos | netlist SPICE sobre MNA Newton-Raphson, transitorio | ENGENHARIA nos casos conferidos (RC) |
| Escoamento externo 3D (CFD) | Lattice Boltzmann D3Q19 + Smagorinsky em grade em volta da malha: trajetorias, cortes, pressao na superficie, forca e Cd | ESTIMATIVA |
| Fadiga e corrosao | curva S-N, Goodman, Miner e perda de espessura | ESTIMATIVA |
| Fluido, atmosfera, flutuacao | arrasto/empuxo reduzidos, ISA, calado, GM e curva de estabilidade pela malha | ESTIMATIVA |

## Novo teste
O programa abre sem opcoes. **Novo teste** mostra os 13 tipos; depois de data, descricao e arquivos, aparecem so as etapas daquele tipo (tabela no [manual](docs/MANUAL.md)).

## Placa com programa (teste Placa eletronica)

Abre a placa do MakePCB (`.mpcb`) ou do LaserPCB (`.lpcb` com circuito), por **Abrir placa...**, `--file` ou pelo menu **Exportar > MultiPhysics** daqueles programas.

- **Analise das ligacoes:** curto na alimentacao, VCC ou GND solto, trilha que falta, folga, terminal solto, componente em curto, diferenca entre o esquema e a placa e eletrolitico invertido. Rodando, tambem avisa pino acima de 40 mA, LED acima de 30 mA, resistor de 1/4 W sobrecarregado e botao que fecha curto. Escolher um item mostra o lugar na placa.
- **Programa:** abre o `.hex` do ATmega328P (chip DIP ou TQFP, Arduino Nano e Pro Mini) ou o `firmware.msfw.json` do MNote2, e executa as instrucoes contando os ciclos. Timers, PWM, A/D, interrupcoes, serial e EEPROM funcionam.
- **Entradas:** botao (clique no desenho), potenciometro, LDR e tensao aplicada em qualquer pino. **Saidas:** LEDs, buzzer, tensao dos pinos e serial.
- **Limites:** o circuito e resolvido em regime permanente, entao capacitor conta como aberto (sem filtro RC nem debounce) e indutor como fio. CIs fora da lista nao tem modelo e aparecem como nota. SPI e I2C rodam sem nenhum dispositivo respondendo. ESP32, ARM e PIC ainda nao rodam. Uma ligacao sem trilha conta como feita na simulacao, mas sai como erro na analise. Nada e gravado em placa e nenhuma porta serial e aberta.

## Arquitetura
`src/geometry` (primitivas, importacao do MultiAssembly) -> `src/mesh` (malha tetraedrica, contato) ->
`src/fem` (matrizes esparsas, Cholesky/PCG, elementos, analise) e `src/ccx` (CalculiX); `src/ui` (vista 3D,
grafico) e `src/app` (janela). O programa nao inventa resultado: sem malha, material ou fixacao o calculo e
recusado com a mensagem do que falta.

## Limites
Lados retos (cilindros poligonais), material linear, pequenos deslocamentos, contato so colado, geometria por
primitivas (STL ainda nao), sem FSI. O escoamento e incompressivel (Mach < 0,3), nao resolve a camada
limite e, com ar ou agua reais, simula um Reynolds menor que o fisico (o resumo mostra os dois).

## Ambientes fisicos
O projeto possui presets Ar, Agua e Vacuo, alem da arquitetura para ambiente personalizado. Cada ambiente carrega temperatura, pressao, densidade, viscosidade dinamica, gravidade e vetor de escoamento.

## Barcos
A camada preliminar calcula velocidade relativa, pressao dinamica, arrasto aproximado e empuxo hidrostatico. Estes valores sao ESTIMATIVAS, nao substituem CFD. Evolucoes: centro de empuxo, estabilidade, superficie livre, ondas, casco, heave/pitch/roll e FSI.

## Aeroespacial
O preset Ar permite cargas preliminares de escoamento. Para foguetes, resultados de alta velocidade nao devem usar a aproximacao incompressivel como resultado final. Evolucoes: atmosfera por altitude, Mach, compressibilidade, choque, aquecimento aerodinamico, massa variavel, propulsao, 6-DOF e acoplamento estrutural/termico.

## Fidelidade
ESTIMATIVA = formulas reduzidas/pre-dimensionamento.
ENGENHARIA = solver numerico com malha, convergencia e condicoes documentadas.
VALIDADO = modelo comparado com referencia analitica, experimental ou benchmark aceito.

## Melhorias 0.2.2

- **Escoamento externo 3D** (tunel de vento virtual): estudo "Escoamento externo (CFD)" na etapa
  Resolver ou botao na etapa Ambiente. Lattice Boltzmann D3Q19 com turbulencia de submalha
  Smagorinsky, em varias threads, numa grade uniforme em volta da malha; usa o fluido (Ar, Agua, ISA)
  e a velocidade da etapa Ambiente, em +-X, +-Y ou +-Z. Graficos: trajetorias coloridas por
  velocidade ou pressao, corte em plano (velocidade ou pressao) e pressao na superficie; resumo com
  forca, Cd, bloqueio da caixa e os Reynolds fisico e da grade; VTK da grade para o ParaView.
  Sempre ESTIMATIVA (teste `test_cfd`: unidades, voxelizacao, vazao conservada, estagnacao,
  esteira, Cd de um cubo, trajetorias, determinismo e cancelamento).
- **Graficos de resultado no estilo dos programas de CAE**: cabecalho com modelo, estudo, tipo de
  grafico e escala de deformacao; legenda com 11 valores; setas verdes nas fixacoes e vermelhas nas
  cargas; contorno tracejado da forma original sob a deformada; deslocamentos UX, UY e UZ alem do
  resultante (URES).

## Melhorias 0.2.1

- Desfazer/refazer do documento (botoes, Ctrl+Z/Ctrl+Y fora dos editores de texto).
- Contexto `--new destino.mphys`, `--file projeto.mphys` ou montagem `.massembly`/`.massembly`.
- Inspecao STL ASCII/binario em mm: preview separado do FEM, volume somente para
  superficies fechadas e orientadas; massa estimada por densidade uniforme.
- CalculiX gerenciado: descoberta automatica, instalacao/atualizacao em segundo
  plano, selecao automatica da ultima versao **aprovada** no catalogo, manifesto
  manual como alternativa e restauracao com benchmark antes da ativacao.
- O catalogo distribuido ainda nao tem pacotes homologados. Os testes com executavel
  sintetico verificam o gerenciador, nao validam o solver CalculiX real.

Detalhes, verificacoes e pendencias: [entrega 0.2.1](docs/ENTREGA_0.2.1.md).
