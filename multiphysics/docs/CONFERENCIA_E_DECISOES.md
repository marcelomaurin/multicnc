# MultiPhysics: contas de conferência e decisões de projeto

O que ainda vale do plano da versão 0.2 (`TAREFA.md`, de outubro de 2026), concluído e removido em 27/12/2026. O texto completo está no histórico do git, no commit `a5a5ba2`. As marcas `MP-x.y` em comentários do código se referem àquele plano.

As tarefas atuais estão em [tarefas/README.md](tarefas/README.md).

**Pendências que vieram de lá:** comparar com o CalculiX real (antiga MP-10.3, falta instalar o programa) e calcular tensão sobre peça em STL.

## Contas de conferência (casos com resposta conhecida)

| ID | Caso | Fórmula | Tolerância |
|---|---|---|---|
| B1 | Barra 100×10×10 mm, aço, força axial 1 kN | δ = F·L/(E·A); σ = F/A | 1% (TET4 e TET10) |
| B2 | Viga em balanço 200×10×20 mm, aço, força P = 100 N na ponta | δ = P·L³/(3·E·I), I = b·h³/12; σ_max = P·L·c/I | TET10: 3%; TET4: só registrar |
| B3 | (P1) Placa com furo sob tração | Kt ≈ 3 (placa larga) | 10% |
| B4 | Parede plana 1D, T1 = 100 °C, T2 = 20 °C | T linear; q = k·ΔT/L | 0,5% |
| B5 | Aleta com convecção e ponta adiabática | θ(x)/θ₀ = cosh(m(L−x))/cosh(mL), m = √(h·P/(k·A)) | 3% |
| B6 | Barra presa nas duas pontas, ΔT = 50 K | σ = −E·α·ΔT | 2% |
| B7 | Viga em balanço, 1ª frequência | f₁ = (1,875²/(2π))·√(E·I/(ρ·A·L⁴)) | 3% (TET10) |
| B8 | Viga livre-livre 200×10×20 mm: 6 modos rígidos (~0 Hz) e 1ª flexão | f₇ = (4,730²/(2π))·√(E·I/(ρ·A·L⁴)) | 3% |
| B9 | Circuito RC, degrau | v(t) = V·(1 − e^(−t/RC)) | 0,5% |
| B10 | Motor DC a vazio | ω∞ = V/Ke (com b = 0) | 1% |

Cada benchmark vira um teste em `multiphysics/tests/` com nome `test_bench_bN_*.lpr`.

## Decisões de projeto da versão 0.2

| Data | Decisão | Motivo |
|---|---|---|
| 18/10/2026 | Malhador estruturado por primitiva em vez de Delaunay 3D genérico | As peças do MultiAssembly já são primitivas (`box`, `cyl`, `prism`); dá malha válida e determinística com muito menos código. STL genérico fica para 0.3 (MP-3.8). |
| 18/10/2026 | Contato colado por amarração (tie/MPC), sem atrito | Atende S5 com solver linear; contato com atrito exige solver não linear (fora da 0.2). |
| 18/10/2026 | Solver próprio é o padrão; CalculiX é opcional e de comparação | O setup não distribui o ccx; o app precisa resolver sem dependências externas. |
| 18/10/2026 | Sem `.lpi` por teste (MP-0.1) | `tools/verify_suite.py` já compila todo `tests/*.lpr` com todas as pastas `src/` no caminho; `tests/run_all.ps1` chama esse script. Testes usam `multiphysics_check` (em `src/testing`). |
| 18/10/2026 | Integrais dos elementos exatas por monômios baricêntricos | Elementos de lados retos: as tabelas saem da fórmula fechada, sem tabelas de Gauss para errar. |
| 18/10/2026 | Solver direto (Cholesky em perfil com RCM) como padrão; PCG quando o envelope passa de `MaxEnvelope` | O modal resolve o sistema dezenas de vezes; o direto fatora uma vez. B2: 10.935 graus em 0,7 s. |
| 18/10/2026 | B8 trocado por viga livre-livre | O modo axial da barra fica no meio de muitos modos de flexão e torção; a viga livre-livre testa o deslocamento espectral e os 6 modos rígidos. |
| 18/10/2026 | Sem `TLoadCase` separado (MP-1.1) | O caso de carga é o conjunto de CCs do projeto + a análise escolhida (`TAnalysisKind`); várias combinações ficam para quando a interface pedir. |
| 18/10/2026 | `.mphys` grava o material completo da peça (MP-1.4) | Mais simples e robusto que gravar só a diferença; o arquivo continua legível. |
| 18/10/2026 | Convergência compara malha h com 1,5h (MP-4.9) | O resultado mostrado é o da malha mais fina pedida pelo usuário; a malha extra é mais barata. |
| 18/10/2026 | Interface com 10 etapas em vez de 12 (MP-6.1) | Contatos ficam em Montagem e Degradação em Ambiente; 12 botões não cabem na lateral junto da árvore. |
| 18/10/2026 | Circuito por netlist de texto (MP-7.15) | Editor de desenho de esquema é trabalho do MakePCB; a netlist cobre os casos de teste sem duplicar o esquema. |
| 18/10/2026 | `--capture=modo arquivo.png` no executável | Permite conferir as telas sem clicar (e gerar imagens para a documentação). |
| 18/10/2026 | Contato colado por penalidade local (1e3 x diagonal dos nós da amarração), nos dois sentidos | Penalidade pela diagonal global estragava a precisão em montagens com elementos de tamanhos muito diferentes; amarrar só num sentido deixava um disco largo sobre uma haste fina girar em torno do nó central. |
| 18/10/2026 | Primitivas da mesma peça são corpos separados, sempre colados entre si | O MultiAssembly monta peças com primitivas sobrepostas (corpo + eixo); colar por volume (nó dentro do tetraedro) e por face cobre os dois casos. |
| 18/10/2026 | Importação usa o núcleo do MultiAssembly (`multiassembly/src/core`) | Mesma leitura, mesma geometria padrão por tipo e mesma transformação (escala para o tamanho, giro Z·Y·X no centro) da vista do MultiAssembly. |
| 18/10/2026 | Linhas fixas (Dirichlet) mantêm a própria rigidez na diagonal | Com 1 na diagonal o pivô ficava minúsculo perto das penalidades e o Cholesky recusava. |
| 18/10/2026 | `.frd` de teste escrito à mão no formato do ccx (MP-5.3) | O ccx não está instalado nesta máquina. **Pendente:** com o ccx, rodar `test_ccx` (comparação B2) e conferir se o valor do bloco `100CL` no modal é a frequência em Hz; se não for, corrigir `ReadFRD`. |
| 18/10/2026 | Contatos para o ccx como `*EQUATION` (cada nó dependente uma vez, nunca fixo) | Reproduz as amarrações do solver próprio; `*TIE` não cobre volumes sobrepostos. |
| 18/10/2026 | **Nunca `Max(0, x)` / `Min(1, x)` com `x` real**: usar `Max(0.0, x)` | Com literal inteiro o FPC escolhe a versão `Single` de `Max`/`Min` e o valor perde precisão (a bateria errava 0,007% e o acoplamento runtime → FEM no 7º dígito). Corrigido em todo o MultiPhysics. |
| 18/10/2026 | Seção de prisma por Delaunay (contorno + grade hexagonal), com verificação e volta à subdivisão uniforme | O perfil em L caiu de 39.984 para 4.131 elementos com forma melhor; a subdivisão uniforme refinava tudo pela diagonal mais longa. |
| 19/10/2026 | Direto só abaixo de um custo estimado (4e9 operações no estático/térmico, 4e10 no modal); acima, PCG | Num bloco 3D compacto de 16 mil nós o Cholesky levou 333 s e o PCG 10 s; o modal reaproveita o fator, por isso aceita um custo maior. |
| 18/10/2026 | TET10 padrão no estrutural | TET4 trava em flexão (B2 com erro grande); TET10 atinge 3% com malha moderada. |
