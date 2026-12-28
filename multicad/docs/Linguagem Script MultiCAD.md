# Linguagem Script MultiCAD

**Manual de aprendizagem e especificação da API de modelagem — revisão 1.0 proposta**  
28 de dezembro de 2026 · MultiCAD / MultiSuite · branch `fila`

> **Estado:** a linguagem atual é Pascal Script com 27 comandos. Os exemplos marcados **ATUAL** usam essa API. As assinaturas marcadas **PROPOSTA** definem sua expansão para reproduzir as operações visuais; ainda exigem implementação e testes. Este manual não afirma que os novos comandos estejam disponíveis no executável instalado.

## 1. O que é a linguagem

O MultiCAD utiliza Pascal Script para construir peças paramétricas. Um programa cria esboços, referências e operações na mesma árvore que o usuário edita visualmente. Não se trata de desenhar triângulos isolados nem de gerar G-code. O modelo é reconstruído pelo núcleo do CAD e pode ser salvo em `.mcad` e exportado pelo aplicativo.

As medidas são em milímetros; os ângulos, em graus; os volumes, em mm³. No código, escreva decimais com ponto (`2.5`), textos entre aspas simples e comentários entre `{` e `}`. Pascal não diferencia maiúsculas de minúsculas em identificadores. Os identificadores de objetos e referências são persistentes, não índices da árvore. O mundo do MultiCAD tem Y para cima; as coordenadas do esboço são locais ao plano.

### 1.1 Primeiro programa (ATUAL)

```pascal
var
  Bloco: Integer;
begin
  NovaPeca('Meu primeiro bloco');
  Material('PLA');
  EsbocoPlano('superior');
  Retangulo(0, 0, 40, 20);
  Bloco := Extrudar(10);
  Chanfro(Bloco, 'topo', 1);
  Mostrar('Volume: ' + Numero(Volume) + ' mm3');
end.
```

O retângulo é centrado em (0,0) e tem 40 × 20 mm; a extrusão produz 10 mm de espessura. `Bloco` recebe o ID da operação, não o índice de sua malha. O chanfro de topo é de 1 mm. Esse fluxo é coberto pelo exemplo `01_primeiro_bloco.pas` do repositório.

### 1.2 Variáveis e repetição (ATUAL)

```pascal
const
  L = 60;
  A = 40;
  E = 5;
var Placa, I: Integer;
    X, Y: Double;
begin
  NovaPeca('Placa de fixacao');
  EsbocoPlano('superior');
  Retangulo(0, 0, L, A);
  Placa := Extrudar(E);
  EsbocoNaFace(Placa, 'topo');
  for I := 0 to 3 do
  begin
    X := L / 2 - 8;
    Y := A / 2 - 8;
    if (I = 1) or (I = 2) then X := -X;
    if I >= 2 then Y := -Y;
    Circulo(X, Y, FuroDePassagem('M4'));
  end;
  CortarTudo;
end.
```

O laço substitui quatro chamadas repetidas. **Atenção:** o teste atual desse exemplo executa o script, mas falha na conferência do volume dos quatro furos na CI Windows de 28/12. Não use uma peça assim para fabricar sem validar sua geometria.

## 2. Catálogo da linguagem existente (ATUAL)

`I` = Integer, `D` = Double, `S` = string. Os argumentos devem ser passados na ordem indicada. Não há sobrecargas registradas no catálogo atual.

| Comando | Parâmetros | Retorno / finalidade |
|---|---|---|
| NovaPeca | Nome:S | Define o nome |
| Material | Nome:S | Escolhe material da tabela |
| Mostrar | Texto:S | Mensagem no log |
| EsbocoPlano | Plano:S | I; frontal/superior/lateral |
| EsbocoAltura | Altura:D | I; plano horizontal deslocado |
| EsbocoNaFace | Operacao:I; Lado:S | I; topo ou base |
| Circulo | X,Y,Diametro:D | Desenha círculo (diâmetro, não raio) |
| Retangulo | X,Y,Largura,Altura:D | Retângulo centrado |
| Sextavado | X,Y,Chave:D | Hexágono; medida entre faces |
| Poligono | X,Y,Diametro:D; Lados:I | Polígono inscrito |
| Linha | X1,Y1,X2,Y2:D | Segmento |
| Extrudar | Altura:D | I; ressalto |
| NovoCorpo | Altura:D | I; ressalto sem mesclar |
| Cortar | Profundidade:D | I; corte cego |
| CortarTudo | — | I; corte passante ambos |
| Chanfro | Operacao:I; Lado:S; Medida:D | Chanfro de topo/base |
| Filete | Operacao:I; Lado:S; Raio:D | Arredondamento de topo, base ou `verticais` (cantos em pé). Devolve o número, para `Renomear` |
| Rosca | Operacao:I; Medida:S; Comprimento,Folga:D | Rosca modelada |
| Nominal | Medida:S | D; diâmetro nominal |
| Passo | Medida:S | D; passo |
| FuroDaRosca | Medida:S | D; diâmetro para roscar |
| FuroDePassagem | Medida:S | D; diâmetro de passagem |
| Chave | Medida:S | D; medida entre faces |
| AlturaCabeca | Medida:S | D; altura de cabeça |
| AlturaPorca | Medida:S | D; altura da porca |
| Volume | — | D; volume reconstruído |
| Numero | Valor:D | S; conversão de número para texto |

## 3. Evolução: a mesma modelagem do painel visual (PROPOSTA)

O painel visual não deve ser automatizado por cliques: seus valores são capturados em classes de operação (`TCadPlane`, `TCadExtrude`, `TCadHole` etc.). O script deve preencher essas mesmas classes, aplicar a mesma validação, reconstruir a árvore e gerar a mesma peça. Campos avançados presentes no núcleo, mas ainda não expostos no painel, também devem ser acessíveis na chamada completa, quando efetivamente suportados.

### 3.1 Regra das sobrecargas

Cada nome tem **uma a três assinaturas, nunca mais de três**. Pelo menos uma contém todos os parâmetros públicos da operação (diretamente ou em um registro completo). A forma curta usa somente os parâmetros necessários ao caso usual; a intermediária explicita opções recorrentes; a completa dá acesso a todos os campos. Operações simples podem ter apenas uma assinatura. Chamadas antigas permanecem válidas com sua semântica original. Nenhuma chamada pode inventar uma referência, dimensão ou operação omitida.

Nos exemplos seguintes, `T...` é um registro de opções. `PadraoExtrusao`, `PadraoFuro`, `PadraoRevolucao`, `PadraoEngrenagem` e demais inicializadores de opções, a implementar, devolvem registros preenchidos segundo os construtores reais. Não use registros não inicializados. Todas as assinaturas novas são propostas normativas; a declaração Pascal Script e a compatibilidade do motor ainda serão testadas.

### 3.2 Planos e referências

O painel de planos contém tipo, três referências, distância, ângulo, inversão e quantidade. A correspondência com `TCadPlane` é direta. `PlanoPadrao('superior')` devolve o ID de referência já existente (não cria um plano). Os IDs iniciais atuais são frontal=1, superior=2, lateral=3, origem=4, mas prefira a resolução por nome.

```pascal
function Plano(Base: string; Distancia: Double): Integer; overload;
function Plano(Tipo, Ref1, Ref2: string; Valor: Double): Integer; overload;
function Plano(Tipo, Ref1, Ref2, Ref3: string; Distancia, Angulo: Double;
  Inverter: Boolean; Quantidade: Integer): Integer; overload;
```

A primeira cria um deslocamento; a segunda serve a casos de duas referências, com `Valor` usado somente por deslocamento ou ângulo; a terceira contém todos os campos. `Quantidade` padrão=1; somente deslocado e em ângulo aceitam uma quantidade maior, conforme semântica real a validar no núcleo. Se o núcleo atual não criar efetivamente todos os planos, o script deve recusar quantidade maior que um até que a operação correspondente seja implementada e testada; nunca retornar IDs fictícios. O retorno é o primeiro ID criado e `PlanosCriados` fornece a lista real, se houver vários.

| Código do tipo | Referências obrigatórias | Valores |
|---|---|---|
| `offset` | plano/face | distância |
| `parallel_point` | plano/face, ponto | — |
| `angle` | plano/face, aresta/eixo/linha | ângulo |
| `mid_plane` | dois planos/faces planos | — |
| `three_points` | três pontos não colineares | — |
| `line_point` | linha/aresta, ponto | — |
| `normal_curve` | curva, ponto | — |
| `tangent` | face cilíndrica, referência compatível | — |
| `coincident` | plano/face plana | — |

O tipo `standard` pertence aos planos padrão e não deve ser criado pelo método `Plano`. Referências ausentes e tipos geométricos incompatíveis são erros.

```pascal
var P, Q: Integer;
begin
  P := Plano(RefPlano(PlanoPadrao('superior')), 20);
  Q := Plano('mid_plane', RefPlano(P),
             RefPlano(PlanoPadrao('superior')), '', 0, 0, False, 1);
end.
```

`PlanoPadrao`, `RefPlano`, `RefEixo`, `RefFace`, `RefAresta`, `RefVertice`, `RefPonto` e `RefLinha` são auxiliares novos; devem consultar e validar referências reais do documento. Para os eixos globais, a referência textual `x`, `y` ou `z` só é aceita onde o núcleo a suporta. Para `Plano('angle',...)`, use um eixo criado por `Eixo` ou uma linha selecionada do esboço. O trecho demonstra referências; em modo peça nova deve ser completado com um sólido antes de aplicar o resultado.

```pascal
function Eixo(Referencia: string): Integer; overload;
function Eixo(Tipo, Ref1, Ref2: string): Integer; overload;
```

O primeiro só aceita uma referência que possa ser classificada inequivocamente como cilindro/cônica ou aresta/linha reta. A forma completa suporta `cylinder`, `edge`, `two_planes`, `two_points`, `point_face`, com uma ou duas referências segundo o tipo. Não confundir eixo global com ID de operação.

### 3.3 Esboços, entidades e cotas

Além dos três métodos `EsbocoPlano`, `EsbocoAltura` e `EsbocoNaFace` existentes, a expansão permitirá criar em qualquer plano ou face plana válida, inclusive os planos derivados. `FinalizarEsboco` fecha a edição, mantendo o esboço independente para loft, varredura ou furos. Não significa fechar automaticamente um contorno aberto.

| Comando | Assinaturas propostas (I/D/S/B = Integer/Double/string/Boolean) |
|---|---|
| Esboco | `(Referencia:S):I`; `(Referencia,Nome:S):I` |
| FinalizarEsboco | `():I`; `(Esboco:I):I` |
| EditarEsboco | `(Esboco:I)` |
| Ponto | `(X,Y:D):I`; `(X,Y:D; Construcao:B):I` |
| Linha | `(X1,Y1,X2,Y2:D)` antiga; `(X1,Y1,X2,Y2:D; Tipo:S)` completa (`normal`, `apoio`, `centro`) |
| Circulo | `(X,Y,Diametro:D)` antiga; `(X,Y,Diametro:D; Construcao:B)` |
| Retangulo | `(X,Y,Largura,Altura:D)` antiga; `(X1,Y1,X2,Y2:D; Modo:S)` completa (`centro` ou `cantos`, conforme interpretação documentada) |
| Poligono | `(X,Y,Diametro:D; Lados:I)` antiga; `(X,Y,Diametro:D; Lados:I; AnguloInicial:D)` |
| Sextavado | `(X,Y,Chave:D)` antiga; `(X,Y,Chave,AnguloInicial:D)` |
| Arco | `(CX,CY,X1,Y1,X2,Y2:D):I`; `(CX,CY,X1,Y1,X2,Y2:D; Construcao:B):I` |
| Arco3P | `(X1,Y1,XM,YM,X2,Y2:D):I`; `(X1,Y1,XM,YM,X2,Y2:D; Construcao:B):I` |
| Ranhura | `(X1,Y1,X2,Y2,Largura:D):I` |
| Restricao | `(Tipo:S; EntA,PtA,EntB,PtB:I):I`; `(Tipo:S; EntA,PtA,EntB,PtB,EntC,PtC:I; Valor:D):I` |
| Cota | `(Tipo:S; EntA,PtA,EntB,PtB:I; Valor:D):I`; `(Tipo:S; EntA,PtA,EntB,PtB:I; Valor:D; Expressao,Nome:S; Dirigente:B; TextoX,TextoY:D; TextoManual:B):I` |
| Fixar | `(Entidade,Ponto:I):I` |
| ReferenciarPonto | `(Referencia:S):I` (projeção associativa em esboço ativo) |
| UltimaEntidade | `():I` (ID real da última entidade criada) |
| EntidadesCriadas | `():S` (lista serializada de IDs realmente criados por último) |

Os comandos antigos mantêm `procedure`, por isso os novos exemplos usam `UltimaEntidade` e `EntidadesCriadas` quando precisam guardar IDs. O motor usa o esboço ativo; comandos que aceitam ID explícito nunca escolhem o último esboço por conveniência. Ponto 0 referencia a entidade inteira; 1, 2, 3 são os pontos conforme tipo; `-1` é a origem do esboço; ponto 4 só é referência projetada para meio de reta quando o núcleo suporta. Não deduza IDs por posição. A forma completa de `Cota` cobre valor, equação, nome, condição dirigente/dirigida e posição do texto.

Tipos de restrição: `coincident`, `horizontal`, `vertical`, `parallel`, `perpendicular`, `tangent`, `equal`, `concentric`, `midpoint`, `fixed`, `symmetric`. Cotas: `distance`, `horizontal_distance`, `vertical_distance`, `radius`, `diameter`, `angle`. Os códigos públicos propostos devem mapear explicitamente os enums reais, sem usar ordinal do tipo Pascal. A restrição fixa deriva suas coordenadas da entidade; operações especializadas (`Fixar`, `Restricao` com terceiro elemento) aplicam as funções existentes. Edição, apagar, conversão, deslocamento, aparar, espelho e padrões de esboço são detalhados na referência de IA; devem replicar as ferramentas da sessão de esboço e o histórico, não manipular malhas.

### 3.4 Extrusão e corte: grupo mais importante

No painel visual aparecem início, direção 1, condição final, inversão, profundidade, alvo, deslocamento, inclinação, direção 2, recurso fino e mesclar/inverter lado do corte. O modelo persistente possui parâmetros adicionais (por exemplo, `DirRef`, `OffsetReverse`, `TranslateSurface`, `CapEnds`, contornos e escopo). Todos constam no registro da chamada completa.

```pascal
function Extrudar(Altura: Double): Integer; overload;               { atual }
function Extrudar(Esboco: Integer; Altura: Double; Inverter: Boolean): Integer; overload;
function Extrudar(Esboco: Integer; Op: TExtrusao): Integer; overload;

function Cortar(Profundidade: Double): Integer; overload;           { atual }
function Cortar(Esboco: Integer; Profundidade: Double; Inverter: Boolean): Integer; overload;
function Cortar(Esboco: Integer; Op: TExtrusao): Integer; overload;
```

`NovoCorpo` preserva sua forma de um argumento; tem as formas de 3 e 2 argumentos equivalentes à extrusão, mas exige `Mesclar=False`. `CortarTudo` preserva a forma zero argumento; pode receber `(Esboco:Integer)` ou `(Esboco:Integer; Op:TExtrusao)`; a última exige condição `through_all_both` e rejeita parâmetros contraditórios. Assim cada método tem no máximo três assinaturas.

**Registro `TDirecaoExtrusao`:** `Condicao:S`, `Profundidade:D`, `Expressao:S`, `Inverter:B`, `ReferenciaDirecao:S`, `Alvo:S`, `Deslocamento:D`, `InverterDeslocamento:B`, `TransladarSuperficie:B`, `Inclinacao:D`, `InclinacaoParaFora:B`.

**Registro `TExtrusao`:** `Inicio:S`, `ReferenciaInicio:S`, `DeslocamentoInicio:D`, `InverterInicio:B`, `Direcao1,Direcao2:TDirecaoExtrusao`, `UsarDirecao2:B`, `Fino:B`, `TipoFino:S`, `Espessura1,Espessura2:D`, `InverterFino:B`, `TamparExtremidades:B`, `EspessuraTampa:D`, `Contornos:S`, `Mesclar:B`, `InverterLadoCorte:B`, `EscopoTodos,EscopoAutomatico:B`, `Corpos:S`. Listas `S` usam referências estáveis separadas por `;` sem itens vazios; IDs numéricos em listas usam decimal inteiro. Uma lista vazia só significa todos quando definido pelo núcleo (como contornos da extrusão).

| Início | Condições finais |
|---|---|
| `sketch_plane`, `surface`, `vertex`, `offset` | `blind`, `through_all`, `through_all_both`, `up_to_next`, `up_to_vertex`, `up_to_surface`, `offset_from_surface`, `up_to_body`, `mid_plane` |

`through_all/through_all_both` são para corte; as demais condições devem passar por `CadEndAllowed`. Plano médio usa profundidade total, sem direção 2. Fino usa `one_direction`, `mid_plane` ou `two_directions`. Direção do corte segue o núcleo (`TCadExtrudeCut`); não inverter duas vezes. `Expressao` não vazia deve ser avaliada por `TCadDocument.Eval`/reconstrução e persistida. Não substitua equação por número sem avisar.

```pascal
var E, Corpo: Integer;
    Op: TExtrusao;
begin
  E := Esboco(RefPlano(PlanoPadrao('superior')), 'Perfil');
  Retangulo(0, 0, 40, 20);
  FinalizarEsboco(E);
  Op := PadraoExtrusao(False);
  Op.Direcao1.Condicao := 'mid_plane';
  Op.Direcao1.Profundidade := 10;
  Op.Mesclar := True;
  Corpo := Extrudar(E, Op);
end.
```

A chamada completa declara sem ambiguidade qual perfil, condição e direção usar. O resultado deve equivaler à operação visual de plano médio de 10 mm (5 mm a cada lado). A sintaxe acima é proposta e não foi executada.

### 3.5 Furo (Assistente de furo visual)

O furo recebe as posições de um esboço (pontos, ou centros de círculos na ausência deles). Não confundir furo roscado cosmético do assistente com a operação Rosca real.

```pascal
function Furo(Esboco: Integer; Diametro: Double): Integer; overload;
function Furo(Esboco: Integer; Diametro, Profundidade: Double): Integer; overload;
function Furo(Op: TFuro): Integer; overload;
```

Primeira: simples passante; segunda: simples cego, ponta conforme padrão explícito documentado; terceira: todos os campos. As três aridades são diferentes para evitar ambiguidades no compilador. `TFuro` contém `Esboco:I`, `Tipo:S`, `Medida:S`, `Ajuste:S`, `PassoFino:B`, `Diametro:D`, `Condicao:S`, `Profundidade:D`, `PontaBroca:B`, `Inverter:B`, `ComprimentoRosca:D`. Tipos `simple`, `clearance`, `tapped`, `counterbore`, `countersink`; condição `blind` ou `through_all`. Tamanho, broca e ajuste ISO vêm das tabelas reais.

### 3.6 Demais operações mecânicas

As assinaturas abaixo são propostas. `Op` é o registro completo da operação. Todos os resultados `I` são IDs persistentes de features; a forma simples chama exatamente a mesma implementação da completa. `S` em listas de IDs ou referências é serialização estável separada por `;`.

| Método | Assinaturas (máximo 3) | Opções completas |
|---|---|---|
| Revolver | `(Esboco:I; Angulo:D):I`; `(Esboco:I; Eixo:S; Angulo:D):I`; `(Op:TRevolucao):I` | esboço, eixo, condição (`blind`/`mid_plane`), ângulo, inversão, usar direção 2, ângulo 2, contornos, mesclar, inverter lado corte |
| CortarRevolucao | mesmas de Revolver | mesmos campos, corte |
| Varrer | `(Perfil,Caminho:I):I`; `(Perfil,Caminho:I; Mesclar:B):I`; `(Op:TVarredura):I` | perfil, caminho, circular, diâmetro externo/interno, contornos, mesclar, inverter lado corte |
| CortarVarredura | `(Perfil,Caminho:I):I`; `(Op:TVarredura):I` | mesmos campos; corte; circular pela forma completa |
| Loft | `(Secoes:S):I`; `(Secoes:S; Mesclar:B):I` | esboços em ordem e mesclar; 2 ou mais perfis |
| Nervura | `(Esboco:I; Espessura:D):I`; `(Esboco:I; Espessura:D; Inverter:B):I` | todos os campos; esboço aberto |
| Inclinacao | `(Neutral,Faces:S; Angulo:D):I`; `(Neutral,Faces:S; Angulo:D; Inverter:B):I` | plano neutro, faces, ângulo, inversão; OCCT necessário |
| Filete | `(Operacao:I; Lado:S; Raio:D)` antiga; `(Arestas:S; Raio:D)` completa | referências de arestas/faces e raio |
| Chanfro | `(Operacao:I; Lado:S; Medida:D)` antiga; `(Arestas:S; Distancia:D)`; `(Arestas,Modo:S; D1,D2,Angulo:D; Inverter:B)` | `distance`, `distance_distance`, `distance_angle`; distâncias, ângulo, inversão |
| Casca | `(Espessura:D):I`; `(Faces:S; Espessura:D):I`; `(Faces:S; Espessura:D; ParaFora:B):I` | faces abertas (vazio=oco fechado), espessura, para fora |
| Rosca | `(Operacao:I; Medida:S; Comprimento,Folga:D)` antiga; `(Face,Medida:S; Comprimento:D)`; `(Op:TRosca)` | face cilíndrica, medida (vazio=auto, `custom`), passo fino, diâmetro e passo personalizados, comprimento, deslocamento, inverter início, esquerda, folga radial |
| Engrenagem | `(Modulo:D; Dentes:I; Largura:D):I`; `(Tipo,DentesTipo:S; Modulo:D; Dentes:I; Largura:D):I`; `(Op:TEngrenagem):I` | tipo externa/interna/cremalheira; dentes retos/helicoidais/espinha de peixe; módulo, dentes, pressão, hélice, esquerda, largura, correção, folga, furo, chaveta largura/profundidade, diâmetro externo anel, altura cremalheira, tolerância de corda, referência do plano/centro, giro, inversão, deslocamento, mesclar |
| PadraoLinear | `(Semente:I; Direcao:S; Espacamento:D; Quantidade:I):I`; `(Sementes:S; Direcao:S; Espacamento:D; Quantidade:I; Inverter:B):I`; `(Op:TPadraoLinear):I` | sementes, direção/espaçamento/quantidade/inversão 1 e 2, usar direção 2 |
| PadraoCircular | `(Semente:I; Eixo:S; Quantidade:I):I`; `(Sementes:S; Eixo:S; Quantidade:I; Angulo:D; Igual:B; Inverter:B):I` | sementes, eixo, número, ângulo total ou passo, igualdade, inversão |
| Espelhar | `(Semente:I; Plano:S):I`; `(Op:TEspelho):I` | sementes e plano/face plana |
| Redimensionar | `(Corpo:S; Fator:D):I`; `(Corpo:S; X,Y,Z:D):I`; `(Corpo,Modo:S; X,Y,Z:D):I` | corpo alvo, modo `proportional`/`axes`, fatores |

**Notas de uso:** `Revolver` sem eixo explícito usa a linha de centro do perfil, se houver exatamente uma referência inequívoca. `Varrer` com registro circular exige caminho válido, externo positivo e interno menor que externo. `Loft` não inventa seções intermediárias. `PadraoCircular` simples significa volta completa com espaçamento igual. `Espelhar` e padrões reproduzem features, não malhas independentes. `Casca` curta fecha todas as faces (oco fechado), não escolhe arbitrariamente uma face aberta. `Engrenagem` curta torna explícitos no manual os valores padrão derivados de `CadGearDefaults`; furo central e hélice não devem ficar ocultos ao usuário: na forma curta proposta o furo central é zero e a engrenagem é reta externa, com pressão default do núcleo, plano frontal, sem mesclar. A forma completa aceita `ChordTol` mesmo sem controle para ele no PropertyManager; não promete precisão superior ao núcleo escolhido.

### 3.7 Trabalhando com referências e parâmetros editáveis

As funções auxiliares propostas permitem consultar o que realmente foi criado, ao invés de presumir nomes de faces ou posições de corpos: `PlanoPadrao(Nome):I`, `RefPlano(Id):S`, `RefEixo(Id):S`, `RefFace(Operacao,NomeLocal):S`, `RefAresta(FaceA,FaceB):S`, `RefVertice(Referencia):S`, `RefPonto(Esboco,Entidade,Ponto):S`, `RefLinha(Esboco,Entidade):S`, `CorpoDaOperacao(Id):S`, `ListarFaces(Id):S`, `ListarCorpos():S`, `UltimaOperacao():I`, `NomeOperacao(Id):S`, `Renomear(Id,Nome)`, `Parametro(Id,Chave,Expressao)`, `MedirVolume():D`. Cada uma tem uma assinatura completa. `Parametro` só aceita chave registrada da classe, usa `SetNumParam`/expressões e reconstrução; não altera campos arbitrários.

Faces devem ser referenciadas por nomes estáveis, e arestas são pares de faces reais. Uma topologia que muda pode tornar uma referência inválida; o script para e aponta a operação, em vez de escolher a primeira face parecida.

## 4. Editor e execução do script (PROPOSTA)

O comando de interface deve estar em **Ferramentas → Modelagem por script Pascal**. O editor terá abrir/salvar `.pas`, modelos de exemplo, lista com assinatura/ajuda de todos os comandos, sugestões de campos, compilar, executar, cancelar, desfazer e saída com linha/coluna. Na execução, a peça aparece como operações normais na árvore e o modelo pode ser editado manualmente após confirmação. A execução padrão começa em documento de trabalho novo; a edição/injeção em peça já aberta é um modo explícito, sobre cópia, jamais substituição silenciosa.

Fluxo: escrever → verificar sintaxe e referências → prévia em cópia → reconstruir → medir → aplicar → salvar `.mcad`. Uma execução que falha deixa o documento original intacto. O script não abre máquina, não gera G-code, não acessa rede/arquivos diretamente. A edição manual continua possível nos mesmos painéis. Cada operação aplicada deve poder ser desfeita; cancelar a execução ou não aplicar descarta a cópia inteira. 

## 5. Limites e verificação

O interpretador atual tem limite de 65.536 unidades de string de fonte e 500 passos de feature, proteção para laços e mensagens de erro com linha e coluna. O `test_model_script` mais recente registrou 17 aprovações e 3 falhas (volume de placa, porca e parafuso com rosca no núcleo Pascal). O núcleo OpenCascade oferece operações que não são equivalentes ao fallback Pascal em todas as situações. O programa deve avisar quando um núcleo não suporta a opção; não substitua um sólido exato por malha aproximada sem informação explícita.

### Exercícios

1. **ATUAL:** altere o primeiro bloco para 80 × 40 × 6 mm sem chanfro; confirme volume esperado 19.200 mm³.
2. **ATUAL:** crie três corpos independentes com `NovoCorpo`; confira a árvore e as dimensões.
3. **PROPOSTA:** crie plano 20 mm deslocado, esboço e extrusão de 10 mm em plano médio. Compare com a mesma peça criada pelo painel.
4. **PROPOSTA:** crie furo passante e cego utilizando posições no esboço; compare volume, profundidade e aparência.
5. **PROPOSTA:** crie dois esboços em planos deslocados e aplique `Loft`; edite uma seção manualmente e confirme reconstrução.
6. **PROPOSTA:** teste um parâmetro incompatível (plano médio com direção 2) e confirme rejeição sem mudança no documento.

## 6. Fontes técnicas

- [Interpretador existente — multicad_modelscript.pas](https://github.com/marcelomaurin/multicnc/blob/fila/multicad/src/features/multicad_modelscript.pas)
- [Painel visual — multicad_propman.pas](https://github.com/marcelomaurin/multicnc/blob/fila/multicad/src/ui/multicad_propman.pas), rotinas Build/Read; [janela principal](https://github.com/marcelomaurin/multicnc/blob/fila/multicad/src/app/multicad_main.pas).
- [Arquitetura](https://github.com/marcelomaurin/multicnc/blob/fila/multicad/docs/ARCHITECTURE.md); [exemplos atuais](https://github.com/marcelomaurin/multicnc/tree/fila/projects/samples/multicad).
- Capturas locais do manual: `imgs/manual_multicad_0_0_8_4/13_extrusao_painel.png`, `14_furo_painel.png`, `17_plano_painel.png` (observadas; referência histórica, confirmada pelo código atual).
- [CI Windows 28/12/2026](https://github.com/marcelomaurin/multicnc/actions/runs/52277469989/job/161669166860).
- Referência complementar: **Linguagem Script MultiCAD - Guia para IA.md**, contrato de implementação e testes.


## Estado da implementação (28/12/2026)

A frente isolada `multicad-script-v1` implementou um subconjunto experimental, identificado pelo catálogo `0.1-overloads`. O inventário em `--script-capabilities novo.json` é a fonte de verdade: 38 nomes e 53 assinaturas registradas. As tabelas de especificação 1.0 deste documento **não implicam que todos os comandos e todos os controles já foram implementados**.

- Plano, eixo, esboço, extrusão, corte e furo com sobrecargas; registros completos TExtrusao, TDirecaoExtrusao e TFuro. Máximo três assinaturas por nome registrado. Plano com quantidade superior a 1 é rejeitado.
- Novo teste de integração: 34 verificações aprovadas, zero falhas, FPC Windows com kernel Pascal. Inclui volume, malha fechada, opções completas, linha de erro e variável legada chamada furo. A suíte histórica ainda precisa ser reexecutada integralmente após a correção: antes dela foram 17 aprovados/3 falhas, incluindo rosca e placa.
- CLI: `multicad --script arquivo.mcscript --result novo.json --output nova.mcad --mode new`. Sem output é verificação em documento temporário; não modifica documento aberto nem sobrescreve saídas. Injeção em documento existente e conversão completa da árvore visual em script estão pendentes.
- Unidade de menu Script MultiCAD compilada no Windows: criar, abrir MNote2 e gerar proposta de script pela IA de texto configurada. Antes de gravar a resposta, interpreta em documento temporário, valida malhas e exige confirmação. Ainda não foi testada a interface completa ou uma chamada real ao provedor de IA.
- MNote2: extensão .mcscript, realce sintático Pascal, autocomplete com assinaturas agrupadas e execução pelo CLI do CAD. `MNOTE_MULTICAD_EXE` define o caminho do MultiCAD, `MNOTE_MULTICAD_CATALOG` pode indicar catálogo JSON; `MULTICAD_MNOTE2_EXE` define o MNote2 a abrir. Módulo do editor testado por console gerando peça de 8000 mm³.
- A IA do MNote2 recebe o guia operacional e o catálogo no chat e nas ações de código, especialmente com arquivo .mcscript ativo. Documento operacional em `mnote2/docs/MultiCAD Script - Comandos para IA.md` e no repositório independente MNote2, master. A integração completa da GUI/IA, ferramentas específicas da linguagem, edição de peça existente, cobertura visual integral, sincronização geral de todas as funcionalidades do MNote2 e testes OCCT/Linux ainda precisam de homologação.
