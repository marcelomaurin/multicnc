unit multicad_modelscript;

{ MultiCAD - Pascal Script que cria pecas.

  Cada comando do script cria uma operacao normal da arvore (esboco, extrusao,
  furo, chanfro, rosca...), que continua editavel depois. A peca e reconstruida
  a cada comando: o erro aparece na linha do script que o causou.

  O manual para quem esta comecando e projects/samples/multicad/LIVRO.md. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, multicad_types, multicad_document, multicad_rebuild;

type
  TCadScriptStep = procedure(const AText: string; ALine: Integer) of object;

  TCadScriptResult = record
    Ok: Boolean;
    Error: string;       { mensagem para mostrar }
    Line, Col: Integer;  { 0 = sem posicao }
    Steps: Integer;      { operacoes criadas }
  end;

  TCadScriptCommand = record
    Name: string;
    Decl: string;        { declaracao Pascal }
    Help: string;        { uma frase }
    Snippet: string;     { o que o botao escreve no programa }
  end;

const
  CAD_SCRIPT_MAX_SOURCE = 65536;
  CAD_SCRIPT_MAX_STEPS = 500;

{ Executa o script numa peca nova em ADoc (o conteudo anterior e substituido).
  Use um documento de trabalho: com erro, ADoc fica com o que foi feito ate ali. }
function CadRunModelScript(const ASource: string; ADoc: TCadDocument; ARB: TCadRebuilder;
  ALog: TStrings; AOnStep: TCadScriptStep = nil): TCadScriptResult;

function CadScriptCommandCount: Integer;
function CadScriptCommand(I: Integer): TCadScriptCommand;

{ Medidas da cabeca sextavada (ISO 4014/4032). False se a medida nao existe. }
function CadHexSizes(const ASize: string; out AKey, AHead, ANut: Double): Boolean;

implementation

uses
  Math, uPSCompiler, uPSRuntime, uPSDebugger, uPSUtils, multicad_feature,
  multicad_sketch, multicad_extrude, multicad_refgeom, multicad_mesh,
  multicad_blend, multicad_threads, multicad_threadop, multicad_materials, multicad_script_resolver, multicad_hole, multicad_revolve;

const
  COMMANDS: array[0..28] of TCadScriptCommand = (
    (Name: 'NovaPeca'; Decl: 'procedure NovaPeca(Nome: string);';
      Help: 'Dá nome à peça.'; Snippet: 'NovaPeca(''Minha peça'');'),
    (Name: 'Material'; Decl: 'procedure Material(Nome: string);';
      Help: 'Escolhe o material: ''Aço 1020'', ''PLA'', ''PETG''...'; Snippet: 'Material(''PLA'');'),
    (Name: 'Mostrar'; Decl: 'procedure Mostrar(Texto: string);';
      Help: 'Escreve uma mensagem embaixo do programa.'; Snippet: 'Mostrar(''Pronto'');'),
    (Name: 'EsbocoPlano'; Decl: 'function EsbocoPlano(Plano: string): Integer;';
      Help: 'Começa um desenho num plano: ''superior'', ''frontal'' ou ''lateral''.'; Snippet: 'EsbocoPlano(''superior'');'),
    (Name: 'EsbocoAltura'; Decl: 'function EsbocoAltura(Altura: Double): Integer;';
      Help: 'Começa um desenho num plano deitado, na altura dada.'; Snippet: 'EsbocoAltura(10);'),
    (Name: 'EsbocoNaFace'; Decl: 'function EsbocoNaFace(Operacao: Integer; Lado: string): Integer;';
      Help: 'Começa um desenho no ''topo'' ou na ''base'' de um sólido.'; Snippet: 'EsbocoNaFace(corpo, ''topo'');'),
    (Name: 'Circulo'; Decl: 'procedure Circulo(X: Double; Y: Double; Diametro: Double);';
      Help: 'Círculo: centro X, Y e diâmetro.'; Snippet: 'Circulo(0, 0, 10);'),
    (Name: 'Retangulo'; Decl: 'procedure Retangulo(X: Double; Y: Double; Largura: Double; Altura: Double);';
      Help: 'Retângulo: centro X, Y, largura e altura.'; Snippet: 'Retangulo(0, 0, 30, 20);'),
    (Name: 'Sextavado'; Decl: 'procedure Sextavado(X: Double; Y: Double; Chave: Double);';
      Help: 'Hexágono: centro X, Y e medida da chave (entre faces).'; Snippet: 'Sextavado(0, 0, 13);'),
    (Name: 'Poligono'; Decl: 'procedure Poligono(X: Double; Y: Double; Diametro: Double; Lados: Integer);';
      Help: 'Polígono regular dentro de um círculo.'; Snippet: 'Poligono(0, 0, 20, 5);'),
    (Name: 'Linha'; Decl: 'procedure Linha(X1: Double; Y1: Double; X2: Double; Y2: Double);';
      Help: 'Linha de um ponto a outro. O contorno precisa fechar.'; Snippet: 'Linha(0, 0, 10, 0);'),
    (Name: 'Arco'; Decl: 'function Arco(CX: Double; CY: Double; X1: Double; Y1: Double; X2: Double; Y2: Double): Integer;';
      Help: 'Arco: centro, começo e fim, no sentido contrário ao do relógio.'; Snippet: 'Arco(0, 0, 0, -10, 0, 10);'),
    (Name: 'Renomear'; Decl: 'procedure Renomear(Operacao: Integer; Nome: string);';
      Help: 'Dá nome a uma operação da árvore.'; Snippet: 'Renomear(corpo, ''Base'');'),
    (Name: 'Extrudar'; Decl: 'function Extrudar(Altura: Double): Integer;';
      Help: 'Levanta o desenho e vira sólido.'; Snippet: 'corpo := Extrudar(10);'),
    (Name: 'NovoCorpo'; Decl: 'function NovoCorpo(Altura: Double): Integer;';
      Help: 'Levanta o desenho como uma peça separada.'; Snippet: 'outro := NovoCorpo(10);'),
    (Name: 'Cortar'; Decl: 'function Cortar(Profundidade: Double): Integer;';
      Help: 'Corta o sólido com o desenho, até a profundidade dada.'; Snippet: 'corte := Cortar(5);'),
    (Name: 'CortarTudo'; Decl: 'function CortarTudo: Integer;';
      Help: 'Corta o sólido de lado a lado com o desenho.'; Snippet: 'furo := CortarTudo;'),
    (Name: 'Chanfro'; Decl: 'function Chanfro(Operacao: Integer; Lado: string; Medida: Double): Integer;';
      Help: 'Quebra a quina do ''topo'', da ''base'' ou os cantos em pé, ''verticais'' (45 graus).'; Snippet: 'Chanfro(corpo, ''topo'', 1);'),
    (Name: 'Filete'; Decl: 'function Filete(Operacao: Integer; Lado: string; Raio: Double): Integer;';
      Help: 'Arredonda a quina do ''topo'', da ''base'' ou os cantos em pé, ''verticais''.'; Snippet: 'Filete(corpo, ''topo'', 1);'),
    (Name: 'Rosca'; Decl: 'procedure Rosca(Operacao: Integer; Medida: string; Comprimento: Double; Folga: Double);';
      Help: 'Rosca de verdade num pino ou num furo. Comprimento 0 = inteiro.'; Snippet: 'Rosca(corpo, ''M8'', 0, 0.15);'),
    (Name: 'Nominal'; Decl: 'function Nominal(Medida: string): Double;';
      Help: 'Diâmetro do pino da rosca: Nominal(''M8'') = 8.'; Snippet: 'Nominal(''M8'')'),
    (Name: 'Passo'; Decl: 'function Passo(Medida: string): Double;';
      Help: 'Quanto a rosca avança em uma volta.'; Snippet: 'Passo(''M8'')'),
    (Name: 'FuroDaRosca'; Decl: 'function FuroDaRosca(Medida: string): Double;';
      Help: 'Diâmetro do furo antes de abrir a rosca.'; Snippet: 'FuroDaRosca(''M8'')'),
    (Name: 'FuroDePassagem'; Decl: 'function FuroDePassagem(Medida: string): Double;';
      Help: 'Diâmetro do furo por onde o parafuso passa solto.'; Snippet: 'FuroDePassagem(''M8'')'),
    (Name: 'Chave'; Decl: 'function Chave(Medida: string): Double;';
      Help: 'Medida da chave (entre faces do sextavado).'; Snippet: 'Chave(''M8'')'),
    (Name: 'AlturaCabeca'; Decl: 'function AlturaCabeca(Medida: string): Double;';
      Help: 'Altura da cabeça do parafuso.'; Snippet: 'AlturaCabeca(''M8'')'),
    (Name: 'AlturaPorca'; Decl: 'function AlturaPorca(Medida: string): Double;';
      Help: 'Altura da porca.'; Snippet: 'AlturaPorca(''M8'')'),
    (Name: 'Volume'; Decl: 'function Volume: Double;';
      Help: 'Volume da peça até aqui, em mm³.'; Snippet: 'Volume'),
    (Name: 'Numero'; Decl: 'function Numero(Valor: Double): string;';
      Help: 'Transforma um número em texto, para usar em Mostrar.'; Snippet: 'Numero(Volume)')
  );


const
  ROUTES: array[0..32] of TCadScriptRoute = (
    (PublicName:'Plano'; Symbol:'MC001'; Arity:2),
    (PublicName:'Plano'; Symbol:'MC002'; Arity:4),
    (PublicName:'Plano'; Symbol:'MC003'; Arity:8),
    (PublicName:'Eixo'; Symbol:'MC04'; Arity:1),
    (PublicName:'Eixo'; Symbol:'MC05'; Arity:3),
    (PublicName:'Esboco'; Symbol:'MC0006'; Arity:1),
    (PublicName:'Esboco'; Symbol:'MC0007'; Arity:2),
    (PublicName:'FinalizarEsboco'; Symbol:'MC0000000000008'; Arity:0),
    (PublicName:'FinalizarEsboco'; Symbol:'MC0000000000009'; Arity:1),
    (PublicName:'Extrudar'; Symbol:'Extrudar'; Arity:1),
    (PublicName:'Extrudar'; Symbol:'MC000011'; Arity:2),
    (PublicName:'Extrudar'; Symbol:'MC000012'; Arity:3),
    (PublicName:'Cortar'; Symbol:'Cortar'; Arity:1),
    (PublicName:'Cortar'; Symbol:'MC0014'; Arity:2),
    (PublicName:'Cortar'; Symbol:'MC0015'; Arity:3),
    (PublicName:'NovoCorpo'; Symbol:'NovoCorpo'; Arity:1),
    (PublicName:'NovoCorpo'; Symbol:'MC0000017'; Arity:2),
    (PublicName:'NovoCorpo'; Symbol:'MC0000018'; Arity:3),
    (PublicName:'CortarTudo'; Symbol:'CortarTudo'; Arity:0),
    (PublicName:'CortarTudo'; Symbol:'MC00000020'; Arity:1),
    (PublicName:'CortarTudo'; Symbol:'MC00000021'; Arity:2),
    (PublicName:'Furo'; Symbol:'MC22'; Arity:1),
    (PublicName:'Furo'; Symbol:'MC23'; Arity:2),
    (PublicName:'Furo'; Symbol:'MC24'; Arity:3),
    (PublicName:'Linha'; Symbol:'Linha'; Arity:4),
    (PublicName:'Linha'; Symbol:'MC025'; Arity:5),
    (PublicName:'Revolver'; Symbol:'MC000026'; Arity:1),
    (PublicName:'Revolver'; Symbol:'MC000027'; Arity:2),
    (PublicName:'Revolver'; Symbol:'MC000028'; Arity:3),
    (PublicName:'CortarRevolucao'; Symbol:'MC0000000000029'; Arity:1),
    (PublicName:'CortarRevolucao'; Symbol:'MC0000000000030'; Arity:2),
    (PublicName:'CortarRevolucao'; Symbol:'MC0000000000031'; Arity:3),
    (PublicName:'Arco'; Symbol:'Arco'; Arity:6));
  HIDDEN: array[0..15] of string = ('MCRawPlane', 'MCRawAxis', 'MCRawSketch', 'MCRawFinish', 'MCRawExtBegin', 'MCRawExtStart', 'MCRawExtDir', 'MCRawExtThin', 'MCRawExtScope', 'MCRawExtCommit', 'MCRawHole', 'MCApplyExt', 'MCApplyHole', 'MCRawLine', 'MCRawRevolve', 'MCApplyRev');
  RAW_COMMANDS: array[0..16] of TCadScriptCommand = (
    (Name:'PlanoPadrao'; Decl:'function PlanoPadrao(Nome:string):Integer;'; Help:''; Snippet:''),
    (Name:'RefPlano'; Decl:'function RefPlano(Id:Integer):string;'; Help:''; Snippet:''),
    (Name:'RefEixo'; Decl:'function RefEixo(Id:Integer):string;'; Help:''; Snippet:''),
    (Name:'MCRawPlane'; Decl:'function MCRawPlane(Tipo,R1,R2,R3:string; Distancia,Angulo:Double; Inverter:Boolean; Quantidade:Integer):Integer;'; Help:''; Snippet:''),
    (Name:'MCRawAxis'; Decl:'function MCRawAxis(Tipo,R1,R2:string):Integer;'; Help:''; Snippet:''),
    (Name:'MCRawSketch'; Decl:'function MCRawSketch(Referencia,Nome:string):Integer;'; Help:''; Snippet:''),
    (Name:'MCRawFinish'; Decl:'function MCRawFinish(Id:Integer):Integer;'; Help:''; Snippet:''),
    (Name:'Ponto'; Decl:'function Ponto(X,Y:Double):Integer;'; Help:''; Snippet:''),
    (Name:'MCRawExtBegin'; Decl:'procedure MCRawExtBegin(Id,Modo:Integer);'; Help:''; Snippet:''),
    (Name:'MCRawExtStart'; Decl:'procedure MCRawExtStart(Inicio,Referencia:string; Deslocamento:Double; Inverter:Boolean);'; Help:''; Snippet:''),
    (Name:'MCRawExtDir'; Decl:'procedure MCRawExtDir(N:Integer; Condicao: string; Profundidade: Double; Expressao: string; Inverter: Boolean; ReferenciaDirecao: string; Alvo: string; Deslocamento: Double; InverterDeslocamento: Boolean; TransladarSuperficie: Boolean; Inclinacao: Double; InclinacaoParaFora: Boolean);'; Help:''; Snippet:''),
    (Name:'MCRawExtThin'; Decl:'procedure MCRawExtThin(UsarDir2,Fino:Boolean; TipoFino:string; E1,E2:Double; Inv,Tampar:Boolean; Tampa:Double);'; Help:''; Snippet:''),
    (Name:'MCRawExtScope'; Decl:'procedure MCRawExtScope(Contornos:string; Mesclar,Flip,Todos,Auto:Boolean; Corpos:string);'; Help:''; Snippet:''),
    (Name:'MCRawExtCommit'; Decl:'function MCRawExtCommit:Integer;'; Help:''; Snippet:''),
    (Name:'MCRawHole'; Decl:'function MCRawHole(Esboco: Integer; Tipo: string; Medida: string; Ajuste: string; PassoFino: Boolean; Diametro: Double; Condicao: string; Profundidade: Double; PontaBroca: Boolean; Inverter: Boolean; ComprimentoRosca: Double):Integer;'; Help:''; Snippet:''),
    (Name:'MCRawLine'; Decl:'procedure MCRawLine(X1,Y1,X2,Y2:Double; Tipo:string);'; Help:''; Snippet:''),
    (Name:'MCRawRevolve'; Decl:'function MCRawRevolve(Corte:Boolean; Esboco:Integer; Eixo,Condicao:string; Angulo:Double; Inverter,UsarDirecao2:Boolean; Angulo2:Double; Contornos:string; Mesclar,InverterLadoCorte:Boolean):Integer;'; Help:''; Snippet:''));
  PUBLIC_EXTRA: array[0..33] of TCadScriptCommand = (
    (Name:'Plano'; Decl:'function Plano(Base:string; Distancia:Double):Integer;'; Help:'Plano deslocado'; Snippet:''),
    (Name:'Plano'; Decl:'function Plano(Tipo,R1,R2:string; Valor:Double):Integer;'; Help:'Plano por tipo e referencias'; Snippet:''),
    (Name:'Plano'; Decl:'function Plano(Tipo,R1,R2,R3:string; Distancia,Angulo:Double; Inverter:Boolean; Quantidade:Integer):Integer;'; Help:'Plano completo'; Snippet:''),
    (Name:'Eixo'; Decl:'function Eixo(Referencia:string):Integer;'; Help:'Eixo por referencia'; Snippet:''),
    (Name:'Eixo'; Decl:'function Eixo(Tipo,R1,R2:string):Integer;'; Help:'Eixo completo'; Snippet:''),
    (Name:'Esboco'; Decl:'function Esboco(Referencia:string):Integer;'; Help:'Esboco por referencia'; Snippet:''),
    (Name:'Esboco'; Decl:'function Esboco(Referencia,Nome:string):Integer;'; Help:'Esboco com nome'; Snippet:''),
    (Name:'FinalizarEsboco'; Decl:'function FinalizarEsboco:Integer;'; Help:'Finaliza esboco ativo'; Snippet:''),
    (Name:'FinalizarEsboco'; Decl:'function FinalizarEsboco(Esboco:Integer):Integer;'; Help:'Finaliza esboco especificado'; Snippet:''),
    (Name:'Extrudar'; Decl:'function Extrudar(Esboco:Integer; Op:TExtrusao):Integer;'; Help:'Extrudar completo'; Snippet:''),
    (Name:'Extrudar'; Decl:'function Extrudar(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer;'; Help:'Extrudar com esboco e direcao'; Snippet:''),
    (Name:'Cortar'; Decl:'function Cortar(Esboco:Integer; Op:TExtrusao):Integer;'; Help:'Cortar completo'; Snippet:''),
    (Name:'Cortar'; Decl:'function Cortar(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer;'; Help:'Cortar com esboco e direcao'; Snippet:''),
    (Name:'NovoCorpo'; Decl:'function NovoCorpo(Esboco:Integer; Op:TExtrusao):Integer;'; Help:'NovoCorpo completo'; Snippet:''),
    (Name:'NovoCorpo'; Decl:'function NovoCorpo(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer;'; Help:'NovoCorpo com esboco e direcao'; Snippet:''),
    (Name:'CortarTudo'; Decl:'function CortarTudo(Esboco:Integer):Integer;'; Help:'Corte passante por esboco'; Snippet:''),
    (Name:'CortarTudo'; Decl:'function CortarTudo(Esboco:Integer; Op:TExtrusao):Integer;'; Help:'Corte passante completo'; Snippet:''),
    (Name:'Furo'; Decl:'function Furo(Op:TFuro):Integer;'; Help:'Furo completo'; Snippet:''),
    (Name:'Furo'; Decl:'function Furo(Esboco:Integer; Diametro:Double):Integer;'; Help:'Furo simples passante'; Snippet:''),
    (Name:'Furo'; Decl:'function Furo(Esboco:Integer; Diametro,Profundidade:Double):Integer;'; Help:'Furo simples cego'; Snippet:''),
    (Name:'PlanoPadrao'; Decl:'function PlanoPadrao(Nome:string):Integer;'; Help:'PlanoPadrao'; Snippet:''),
    (Name:'RefPlano'; Decl:'function RefPlano(Id:Integer):string;'; Help:'RefPlano'; Snippet:''),
    (Name:'RefEixo'; Decl:'function RefEixo(Id:Integer):string;'; Help:'RefEixo'; Snippet:''),
    (Name:'Ponto'; Decl:'function Ponto(X,Y:Double):Integer;'; Help:'Ponto'; Snippet:''),
    (Name:'PadraoExtrusao'; Decl:'function PadraoExtrusao(Corte:Boolean):TExtrusao;'; Help:'Opcoes padrao'; Snippet:''),
    (Name:'PadraoFuro'; Decl:'function PadraoFuro:TFuro;'; Help:'Opcoes padrao de furo'; Snippet:''),
    (Name:'Linha'; Decl:'procedure Linha(X1,Y1,X2,Y2:Double; Tipo:string);'; Help:'Tipo: normal, apoio ou centro. A linha de centro e o eixo da revolucao'; Snippet:''),
    (Name:'Revolver'; Decl:'function Revolver(Esboco:Integer; Angulo:Double):Integer;'; Help:'Gira o desenho em torno da linha de centro dele. 360 = volta inteira'; Snippet:''),
    (Name:'Revolver'; Decl:'function Revolver(Esboco:Integer; Eixo:string; Angulo:Double):Integer;'; Help:'Gira em torno de um eixo: RefEixo(id)'; Snippet:''),
    (Name:'Revolver'; Decl:'function Revolver(Op:TRevolucao):Integer;'; Help:'Revolucao completa'; Snippet:''),
    (Name:'CortarRevolucao'; Decl:'function CortarRevolucao(Esboco:Integer; Angulo:Double):Integer;'; Help:'Tira material girando o desenho'; Snippet:''),
    (Name:'CortarRevolucao'; Decl:'function CortarRevolucao(Esboco:Integer; Eixo:string; Angulo:Double):Integer;'; Help:'Tira material em torno de um eixo'; Snippet:''),
    (Name:'CortarRevolucao'; Decl:'function CortarRevolucao(Op:TRevolucao):Integer;'; Help:'Corte por revolucao completo'; Snippet:''),
    (Name:'PadraoRevolucao'; Decl:'function PadraoRevolucao(Corte:Boolean):TRevolucao;'; Help:'Opcoes padrao de revolucao'; Snippet:''));
  SCRIPT_HEADER =
    'function PadraoExtrusao(Corte:Boolean):TExtrusao; begin Result.Inicio:=''sketch_plane''; Result.ReferenciaInicio:=''''; Result.DeslocamentoInicio:=0; Result.InverterInicio:=False; Result.UsarDirecao2:=False; Result.Fino:=False; Result.TipoFino:=''one_direction''; Result.Espessura1:=1; Result.Espessura2:=1; Result.InverterFino:=False; Result.TamparExtremidades:=False; Result.EspessuraTampa:=1; Result.Contornos:=''''; Result.Mesclar:=True; Result.InverterLadoCorte:=False; Result.EscopoTodos:=True; Result.EscopoAutomatico:=True; Result.Corpos:=''''; Result.Direcao1.Condicao:=''blind''; Result.Direcao1.Profundidade:=10; Result.Direcao1.Expressao:=''''; Result.Direcao1.Inverter:=False; Result.Direcao1.ReferenciaDirecao:=''''; Result.Direcao1.Alvo:=''''; Result.Direcao1.Deslocamento:=0; Result.Direcao1.InverterDeslocamento:=False; Result.Direcao1.TransladarSuperficie:=False; Result.Direcao1.Inclinacao:=0; Result.Direcao1.InclinacaoParaFora:=False; Result.Direcao2.Condicao:=''blind''; Result.Direcao2.Profundidade:=10; Result.Direcao2.Expressao:=''''; Result.Direcao2.Inverter:=False; Result.Direcao2.ReferenciaDirecao:=''''; Result.Direcao2.Alvo:=''''; Result.Direcao2.Deslocamento:=0; Result.Direcao2.InverterDeslocamento:=False; Result.Direcao2.TransladarSuperficie:=False; Result.Direcao2.Inclinacao:=0; Result.Direcao2.InclinacaoParaFora:=False; end;' + #10 +
    'function PadraoFuro:TFuro; begin Result.Esboco:=0; Result.Tipo:=''clearance''; Result.Medida:=''M6''; Result.Ajuste:=''normal''; Result.PassoFino:=False; Result.Diametro:=6; Result.Condicao:=''through_all''; Result.Profundidade:=10; Result.PontaBroca:=True; Result.Inverter:=False; Result.ComprimentoRosca:=0; end;' + #10 +
    'function MCApplyExt(E,Modo:Integer; O:TExtrusao):Integer; begin MCRawExtBegin(E,Modo); MCRawExtStart(O.Inicio,O.ReferenciaInicio,O.DeslocamentoInicio,O.InverterInicio); MCRawExtDir(1,O.Direcao1.Condicao,O.Direcao1.Profundidade,O.Direcao1.Expressao,O.Direcao1.Inverter,O.Direcao1.ReferenciaDirecao,O.Direcao1.Alvo,O.Direcao1.Deslocamento,O.Direcao1.InverterDeslocamento,O.Direcao1.TransladarSuperficie,O.Direcao1.Inclinacao,O.Direcao1.InclinacaoParaFora); MCRawExtDir(2,O.Direcao2.Condicao,O.Direcao2.Profundidade,O.Direcao2.Expressao,O.Direcao2.Inverter,O.Direcao2.ReferenciaDirecao,O.Direcao2.Alvo,O.Direcao2.Deslocamento,O.Direcao2.InverterDeslocamento,O.Direcao2.TransladarSuperficie,O.Direcao2.Inclinacao,O.Direcao2.InclinacaoParaFora); MCRawExtThin(O.UsarDirecao2,O.Fino,O.TipoFino,O.Espessura1,O.Espessura2,O.InverterFino,O.TamparExtremidades,O.EspessuraTampa); MCRawExtScope(O.Contornos,O.Mesclar,O.InverterLadoCorte,O.EscopoTodos,O.EscopoAutomatico,O.Corpos); Result:=MCRawExtCommit; end;' + #10 +
    'function MCApplyHole(O:TFuro):Integer; begin Result:=MCRawHole(O.Esboco,O.Tipo,O.Medida,O.Ajuste,O.PassoFino,O.Diametro,O.Condicao,O.Profundidade,O.PontaBroca,O.Inverter,O.ComprimentoRosca); end;' + #10 +
    'function MC001(Base:string; Distancia:Double):Integer; begin Result:=MCRawPlane(''offset'',Base,'''','''',Abs(Distancia),0,Distancia<0,1); end;' + #10 +
    'function MC002(Tipo,R1,R2:string; Valor:Double):Integer; begin if Tipo=''angle'' then Result:=MCRawPlane(Tipo,R1,R2,'''',0,Valor,False,1) else Result:=MCRawPlane(Tipo,R1,R2,'''',Valor,0,False,1); end;' + #10 +
    'function MC003(Tipo,R1,R2,R3:string; Distancia,Angulo:Double; Inverter:Boolean; Quantidade:Integer):Integer; begin Result:=MCRawPlane(Tipo,R1,R2,R3,Distancia,Angulo,Inverter,Quantidade);end;' + #10 +
    'function MC04(Referencia:string):Integer; begin if Copy(Referencia,1,5)=''face:'' then Result:=MCRawAxis(''cylinder'',Referencia,'''') else Result:=MCRawAxis(''edge'',Referencia,'''');end;' + #10 +
    'function MC05(Tipo,R1,R2:string):Integer; begin Result:=MCRawAxis(Tipo,R1,R2);end;' + #10 +
    'function MC0006(Referencia:string):Integer; begin Result:=MCRawSketch(Referencia,'''');end;' + #10 +
    'function MC0007(Referencia,Nome:string):Integer; begin Result:=MCRawSketch(Referencia,Nome);end;' + #10 +
    'function MC0000000000008:Integer; begin Result:=MCRawFinish(0);end;' + #10 +
    'function MC0000000000009(Esboco:Integer):Integer; begin Result:=MCRawFinish(Esboco);end;' + #10 +
    'function MC000011(Esboco:Integer; Op:TExtrusao):Integer; begin Result:=MCApplyExt(Esboco,0,Op);end;' + #10 +
    'function MC000012(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer; var O:TExtrusao; begin O:=PadraoExtrusao(False); O.Direcao1.Profundidade:=Altura; O.Direcao1.Inverter:=Inverter; O.Mesclar:=True; Result:=MCApplyExt(Esboco,0,O);end;' + #10 +
    'function MC0014(Esboco:Integer; Op:TExtrusao):Integer; begin Result:=MCApplyExt(Esboco,1,Op);end;' + #10 +
    'function MC0015(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer; var O:TExtrusao; begin O:=PadraoExtrusao(True); O.Direcao1.Profundidade:=Altura; O.Direcao1.Inverter:=Inverter; O.Mesclar:=True; Result:=MCApplyExt(Esboco,1,O);end;' + #10 +
    'function MC0000017(Esboco:Integer; Op:TExtrusao):Integer; begin Result:=MCApplyExt(Esboco,2,Op);end;' + #10 +
    'function MC0000018(Esboco:Integer; Altura:Double; Inverter:Boolean):Integer; var O:TExtrusao; begin O:=PadraoExtrusao(False); O.Direcao1.Profundidade:=Altura; O.Direcao1.Inverter:=Inverter; O.Mesclar:=False; Result:=MCApplyExt(Esboco,2,O);end;' + #10 +
    'function MC00000020(Esboco:Integer):Integer; var O:TExtrusao;begin O:=PadraoExtrusao(True);O.Direcao1.Condicao:=''through_all_both'';Result:=MCApplyExt(Esboco,3,O);end;' + #10 +
    'function MC00000021(Esboco:Integer; Op:TExtrusao):Integer; begin Result:=MCApplyExt(Esboco,3,Op);end;' + #10 +
    'function MC22(Op:TFuro):Integer; begin Result:=MCApplyHole(Op);end;' + #10 +
    'function MC23(Esboco:Integer; Diametro:Double):Integer; var O:TFuro;begin O:=PadraoFuro;O.Esboco:=Esboco;O.Tipo:=''simple'';O.Diametro:=Diametro;Result:=MCApplyHole(O);end;' + #10 +
    'function MC24(Esboco:Integer; Diametro,Profundidade:Double):Integer; var O:TFuro;begin O:=PadraoFuro;O.Esboco:=Esboco;O.Tipo:=''simple'';O.Diametro:=Diametro;O.Condicao:=''blind'';O.Profundidade:=Profundidade;Result:=MCApplyHole(O);end;' + #10 +
    'procedure MC025(X1,Y1,X2,Y2:Double; Tipo:string); begin MCRawLine(X1,Y1,X2,Y2,Tipo);end;' + #10 +
    'function PadraoRevolucao(Corte:Boolean):TRevolucao; begin Result.Esboco:=0; Result.Eixo:=''''; Result.Condicao:=''blind''; Result.Angulo:=360; Result.Inverter:=False; Result.UsarDirecao2:=False; Result.Angulo2:=0; Result.Contornos:=''''; Result.Mesclar:=not Corte; Result.InverterLadoCorte:=False; end;' + #10 +
    'function MCApplyRev(C:Boolean; O:TRevolucao):Integer; begin Result:=MCRawRevolve(C,O.Esboco,O.Eixo,O.Condicao,O.Angulo,O.Inverter,O.UsarDirecao2,O.Angulo2,O.Contornos,O.Mesclar,O.InverterLadoCorte); end;' + #10 +
    'function MC000026(Op:TRevolucao):Integer; begin Result:=MCApplyRev(False,Op);end;' + #10 +
    'function MC000027(Esboco:Integer; Angulo:Double):Integer; begin Result:=MCRawRevolve(False,Esboco,'''',''blind'',Angulo,False,False,0,'''',True,False);end;' + #10 +
    'function MC000028(Esboco:Integer; Eixo:string; Angulo:Double):Integer; begin Result:=MCRawRevolve(False,Esboco,Eixo,''blind'',Angulo,False,False,0,'''',True,False);end;' + #10 +
    'function MC0000000000029(Op:TRevolucao):Integer; begin Result:=MCApplyRev(True,Op);end;' + #10 +
    'function MC0000000000030(Esboco:Integer; Angulo:Double):Integer; begin Result:=MCRawRevolve(True,Esboco,'''',''blind'',Angulo,False,False,0,'''',False,False);end;' + #10 +
    'function MC0000000000031(Esboco:Integer; Eixo:string; Angulo:Double):Integer; begin Result:=MCRawRevolve(True,Esboco,Eixo,''blind'',Angulo,False,False,0,'''',False,False);end;' + #10;
  HEADER_LINES = 33;

type
  TCadScriptSide = (ssTop, ssBase, ssVertical);

  {$M+}
  TCadModelAPI = class
  public
    Doc: TCadDocument;
    RB: TCadRebuilder;
    Log: TStrings;
    OnStep: TCadScriptStep;
    Exec: TPSDebugExec;
    Failure: string;
    FailLine, FailCol: Integer;
    Row, Col, Steps, Budget: Integer;
    SketchId: Integer;      { desenho aberto; 0 = nenhum }
    PendingExtrude: TCadExtrude;
    PendingMode: Integer;
    CurrentBody: string;    { corpo que recebe os cortes }
    destructor Destroy; override;
    { Uma excecao nao pode atravessar o PascalScript no Win64: o Windows
      encerraria o programa. O primeiro erro fica guardado e o script para. }
    procedure Fail(const AMessage: string);
    procedure Step(const AText: string);
    function Op(AId: Integer): TCadExtrude;
    function Sketch: TCadSketch;
    function OpenSketch(const APlane: string): Integer;
    function Build(F: TCadFeature; const AText: string): Integer;
    function MakeSolid(AHeight: Double; ACut, AThrough, ANewBody: Boolean): Integer;
    function UpDir(X: TCadExtrude): TCadVec3;
    function SideOf(const S: string): TCadScriptSide;
    function CapFace(X: TCadExtrude; ASide: TCadScriptSide): string;
    function SideEdges(X: TCadExtrude; ASide: TCadScriptSide): TCadStrArray;
    function Blend(AOp: Integer; const ASide: string; ASize: Double; AFillet: Boolean): Integer;
    function Thread(const ASize: string): TCadThread;
    procedure Hex(const ASize: string; out K, H, N: Double);
    procedure Positive(AValue: Double; const AName: string);
  published
    function PlanoPadrao(Nome:string):Integer;
    function RefPlano(Id:Integer):string;
    function RefEixo(Id:Integer):string;
    function MCRawPlane(Tipo,R1,R2,R3:string; Distancia,Angulo:Double; Inverter:Boolean; Quantidade:Integer):Integer;
    function MCRawAxis(Tipo,R1,R2:string):Integer;
    function MCRawSketch(Referencia,Nome:string):Integer;
    function MCRawFinish(Id:Integer):Integer;
    function Ponto(X,Y:Double):Integer;
    procedure MCRawExtBegin(Id,Modo:Integer);
    procedure MCRawExtStart(Inicio,Referencia:string; Deslocamento:Double; Inverter:Boolean);
    procedure MCRawExtDir(N:Integer; Condicao: string; Profundidade: Double; Expressao: string; Inverter: Boolean; ReferenciaDirecao: string; Alvo: string; Deslocamento: Double; InverterDeslocamento: Boolean; TransladarSuperficie: Boolean; Inclinacao: Double; InclinacaoParaFora: Boolean);
    procedure MCRawExtThin(UsarDir2,Fino:Boolean; TipoFino:string; E1,E2:Double; Inv,Tampar:Boolean; Tampa:Double);
    procedure MCRawExtScope(Contornos:string; Mesclar,Flip,Todos,Auto:Boolean; Corpos:string);
    function MCRawExtCommit:Integer;
    function MCRawHole(Esboco: Integer; Tipo: string; Medida: string; Ajuste: string; PassoFino: Boolean; Diametro: Double; Condicao: string; Profundidade: Double; PontaBroca: Boolean; Inverter: Boolean; ComprimentoRosca: Double):Integer;
    procedure MCRawLine(X1,Y1,X2,Y2:Double; Tipo:string);
    function MCRawRevolve(Corte:Boolean; Esboco:Integer; Eixo,Condicao:string; Angulo:Double; Inverter,UsarDirecao2:Boolean; Angulo2:Double; Contornos:string; Mesclar,InverterLadoCorte:Boolean):Integer;
    procedure Renomear(Operacao: Integer; Nome: string);
    function Arco(CX: Double; CY: Double; X1: Double; Y1: Double; X2: Double; Y2: Double): Integer;
    procedure NovaPeca(Nome: string);
    procedure Material(Nome: string);
    procedure Mostrar(Texto: string);
    function EsbocoPlano(Plano: string): Integer;
    function EsbocoAltura(Altura: Double): Integer;
    function EsbocoNaFace(Operacao: Integer; Lado: string): Integer;
    procedure Circulo(X: Double; Y: Double; Diametro: Double);
    procedure Retangulo(X: Double; Y: Double; Largura: Double; Altura: Double);
    procedure Sextavado(X: Double; Y: Double; Chave_: Double);
    procedure Poligono(X: Double; Y: Double; Diametro: Double; Lados: Integer);
    procedure Linha(X1: Double; Y1: Double; X2: Double; Y2: Double);
    function Extrudar(Altura: Double): Integer;
    function NovoCorpo(Altura: Double): Integer;
    function Cortar(Profundidade: Double): Integer;
    function CortarTudo: Integer;
    function Chanfro(Operacao: Integer; Lado: string; Medida: Double): Integer;
    function Filete(Operacao: Integer; Lado: string; Raio: Double): Integer;
    procedure Rosca(Operacao: Integer; Medida: string; Comprimento: Double; Folga: Double);
    function Nominal(Medida: string): Double;
    function Passo(Medida: string): Double;
    function FuroDaRosca(Medida: string): Double;
    function FuroDePassagem(Medida: string): Double;
    function Chave(Medida: string): Double;
    function AlturaCabeca(Medida: string): Double;
    function AlturaPorca(Medida: string): Double;
    function Volume: Double;
    function Numero(Valor: Double): string;
  end;
  {$M-}

function CadScriptCommandCount: Integer;
begin
  Result := Length(COMMANDS)+Length(PUBLIC_EXTRA);
end;

function CadScriptCommand(I: Integer): TCadScriptCommand;
begin
  if I<Length(COMMANDS) then Result:=COMMANDS[I] else Result:=PUBLIC_EXTRA[I-Length(COMMANDS)];
end;

function CadHexSizes(const ASize: string; out AKey, AHead, ANut: Double): Boolean;
type
  TRow = record S: string; K, H, N: Double; end;
const
  { chave e porca: ISO 4032; cabeca: ISO 4014 }
  ROWS: array[0..12] of TRow = (
    (S: 'M2'; K: 4; H: 1.4; N: 1.6), (S: 'M2.5'; K: 5; H: 1.7; N: 2),
    (S: 'M3'; K: 5.5; H: 2; N: 2.4), (S: 'M4'; K: 7; H: 2.8; N: 3.2),
    (S: 'M5'; K: 8; H: 3.5; N: 4.7), (S: 'M6'; K: 10; H: 4; N: 5.2),
    (S: 'M8'; K: 13; H: 5.3; N: 6.8), (S: 'M10'; K: 16; H: 6.4; N: 8.4),
    (S: 'M12'; K: 18; H: 7.5; N: 10.8), (S: 'M14'; K: 21; H: 8.8; N: 12.8),
    (S: 'M16'; K: 24; H: 10; N: 14.8), (S: 'M20'; K: 30; H: 12.5; N: 18),
    (S: 'M24'; K: 36; H: 15; N: 21.5));
var
  I: Integer;
begin
  for I := 0 to High(ROWS) do
    if SameText(ROWS[I].S, Trim(ASize)) then
    begin
      AKey := ROWS[I].K; AHead := ROWS[I].H; ANut := ROWS[I].N;
      Exit(True);
    end;
  AKey := 0; AHead := 0; ANut := 0;
  Result := False;
end;

function Mm(V: Double): string;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FormatFloat('0.###', V, FS);
end;

{ ---- apoio ---- }

procedure TCadModelAPI.Fail(const AMessage: string);
begin
  if Failure = '' then
  begin
    Failure := AMessage;
    FailLine := Row;
    FailCol := Col;
  end;
  if Exec <> nil then Exec.Stop;
end;

procedure TCadModelAPI.Step(const AText: string);
begin
  if Log <> nil then Log.Add(Format('Linha %d: %s', [Row, AText]));
  if Assigned(OnStep) then OnStep(AText, Row);
end;

procedure TCadModelAPI.Positive(AValue: Double; const AName: string);
begin
  if IsNan(AValue) or IsInfinite(AValue) or (AValue <= 0) or (AValue > 100000) then
    raise Exception.Create(AName + ' precisa ser maior que zero (mm).');
end;

function TCadModelAPI.Op(AId: Integer): TCadExtrude;
var F: TCadFeature;
begin
  F := Doc.FindById(AId);
  if not (F is TCadExtrude) then
    raise Exception.Create('Este número não é de um sólido nem de um corte. Guarde o resultado: corpo := Extrudar(10);');
  Result := TCadExtrude(F);
end;

function TCadModelAPI.Sketch: TCadSketch;
begin
  if SketchId = 0 then
    raise Exception.Create('Comece um desenho antes: EsbocoPlano(''superior'');');
  Result := TCadSketch(Doc.FindById(SketchId));
end;

function TCadModelAPI.OpenSketch(const APlane: string): Integer;
var S: TCadSketch;
begin
  if SketchId <> 0 then
  begin
    S := Sketch;
    if S.EntityCount = 0 then
      raise Exception.Create('O desenho anterior ficou vazio. Desenhe algo ou apague a linha que o criou.');
    raise Exception.Create('O desenho anterior ainda não virou sólido. Use Extrudar ou Cortar antes de começar outro.');
  end;
  S := Doc.AddSketch(APlane);
  SketchId := S.Id;
  Result := S.Id;
end;

function TCadModelAPI.Build(F: TCadFeature; const AText: string): Integer;
var I: Integer;
begin
  Inc(Steps);
  if Steps > CAD_SCRIPT_MAX_STEPS then
    raise Exception.CreateFmt('O programa criou mais de %d operações. Confira se há uma repetição sem fim.', [CAD_SCRIPT_MAX_STEPS]);
  Step(AText);
  RB.Rebuild;
  for I := 0 to Doc.Count - 1 do
    if Doc.Feature(I).State = fsError then
      raise Exception.Create(Doc.Feature(I).Name + ': ' + Doc.Feature(I).Message);
  if (F.State = fsWarning) and (F.Message <> '') and (Log <> nil) then
    Log.Add('  Aviso: ' + F.Message);
  Result := F.Id;
end;

function TCadModelAPI.UpDir(X: TCadExtrude): TCadVec3;
var Fr: TCadFrame; Err: string; M: Double;
begin
  { "topo" e sempre o lado positivo do eixo do mundo, qualquer que seja a
    face em que o desenho foi feito }
  if not RB.SketchFrame(TCadSketch(Doc.FindById(X.SketchId)), Fr, Err) then
    raise Exception.Create(Err);
  Result := VNorm(Fr.Normal);
  M := Max(Abs(Result.X), Max(Abs(Result.Y), Abs(Result.Z)));
  if ((Abs(Result.X) = M) and (Result.X < 0)) or ((Abs(Result.Y) = M) and (Result.Y < 0)) or
     ((Abs(Result.Z) = M) and (Result.Z < 0)) then
    Result := VNeg(Result);
end;

function TCadModelAPI.SideOf(const S: string): TCadScriptSide;
begin
  if SameText(Trim(S), 'topo') then Result := ssTop
  else if SameText(Trim(S), 'base') then Result := ssBase
  else if SameText(Trim(S), 'verticais') then Result := ssVertical
  else raise Exception.Create('Lado desconhecido: ''' + S + '''. Use ''topo'' ou ''base''. Em Filete e Chanfro, também ''verticais''.');
end;

function TCadModelAPI.CapFace(X: TCadExtrude; ASide: TCadScriptSide): string;
var
  B, F: Integer;
  D: TCadVec3;
  Info: TCadFaceInfo;
begin
  if ASide = ssVertical then raise Exception.Create('Use ''topo'' ou ''base'': ''verticais'' vale só em Filete e Chanfro.');
  D := UpDir(X);
  if ASide = ssBase then D := VNeg(D);
  for B := 0 to RB.BodyCount - 1 do
    for F := 0 to RB.Body(B).Mesh.FaceCount - 1 do
    begin
      Info := RB.Body(B).Mesh.Faces[F];
      if (Info.Surf = skPlane) and (Pos(X.Name + '/', Info.Name) = 1) and
         (VDot(VNorm(Info.Axis), D) > 0.999) and (RB.Body(B).Mesh.FaceTriCount(F) > 0) then
        Exit(Info.Name);
    end;
  raise Exception.Create('Não achei a face plana desse lado em ' + X.Name + '.');
end;

function TCadModelAPI.SideEdges(X: TCadExtrude; ASide: TCadScriptSide): TCadStrArray;
var
  B, F, I, K, G, N: Integer;
  M: TCadMesh;
  D: TCadVec3;
  T: TCadTri;
  V: array[0..2] of Integer;
  Edges, Seen: TStringList;
  Lateral: array of Boolean;
  Ref: string;
begin
  Result := nil;
  N := 0;
  D := UpDir(X);
  if ASide = ssBase then D := VNeg(D);
  Edges := TStringList.Create;
  Seen := TStringList.Create;
  try
    Edges.Sorted := True; Edges.Duplicates := dupIgnore;
    Seen.Sorted := True; Seen.Duplicates := dupIgnore;
    for B := 0 to RB.BodyCount - 1 do
    begin
      M := RB.Body(B).Mesh;
      Edges.Clear;
      Lateral := nil;
      SetLength(Lateral, M.FaceCount);
      for F := 0 to M.FaceCount - 1 do
        Lateral[F] := (Pos(X.Name + '/', M.Faces[F].Name) = 1) and
          not ((M.Faces[F].Surf = skPlane) and (Abs(VDot(VNorm(M.Faces[F].Axis), D)) > 0.999));
      for I := 0 to M.TriCount - 1 do
      begin
        T := M.Tris[I];
        if not Lateral[T.Face] then Continue;
        V[0] := T.A; V[1] := T.B; V[2] := T.C;
        for K := 0 to 2 do
          Edges.AddObject(IntToStr(V[K]) + '_' + IntToStr(V[(K + 1) mod 3]), TObject(PtrInt(T.Face)));
      end;
      for I := 0 to M.TriCount - 1 do
      begin
        T := M.Tris[I];
        if M.Faces[T.Face].Surf <> skPlane then Continue;
        { cantos em pe: entre duas laterais planas }
        if ASide = ssVertical then begin if not Lateral[T.Face] then Continue; end
        else if VDot(VNorm(M.Faces[T.Face].Axis), D) < 0.999 then Continue;
        V[0] := T.A; V[1] := T.B; V[2] := T.C;
        for K := 0 to 2 do
        begin
          G := Edges.IndexOf(IntToStr(V[(K + 1) mod 3]) + '_' + IntToStr(V[K]));
          if G < 0 then Continue;
          if (ASide = ssVertical) and ((PtrInt(Edges.Objects[G]) <= T.Face) or (M.Faces[PtrInt(Edges.Objects[G])].Surf <> skPlane)) then Continue;
          Ref := CadEdgeRef(M.Faces[T.Face].Name, M.Faces[PtrInt(Edges.Objects[G])].Name);
          if Seen.IndexOf(Ref) >= 0 then Continue;
          Seen.Add(Ref);
          SetLength(Result, N + 1);
          Result[N] := Ref;
          Inc(N);
        end;
      end;
    end;
  finally
    Seen.Free;
    Edges.Free;
  end;
  if N = 0 then
    raise Exception.Create('Não achei quina para mexer desse lado de ' + X.Name + '. Ela já tem chanfro, filete ou rosca?');
end;

function TCadModelAPI.MakeSolid(AHeight: Double; ACut, AThrough, ANewBody: Boolean): Integer;
var
  X: TCadExtrude;
  V0: Double;
  Txt: string;
begin
  if Sketch.EntityCount = 0 then
    raise Exception.Create('O desenho está vazio. Use Circulo, Retangulo, Sextavado...');
  if not AThrough then
    if ACut then Positive(AHeight, 'A profundidade') else Positive(AHeight, 'A altura');
  if ACut and (RB.BodyCount = 0) then
    raise Exception.Create('Ainda não há sólido para cortar. Use Extrudar primeiro.');
  V0 := RB.TotalVolume;
  X := Doc.AddExtrude(SketchId, Max(AHeight, 1), ACut);
  if AThrough then X.Dir1.EndCond := ecThroughAllBoth;
  if ANewBody then X.Merge := False;
  if not ANewBody and (RB.BodyCount > 1) then
  begin
    X.ScopeAll := False;
    X.ScopeAuto := False;
    SetLength(X.ScopeBodies, 1);
    X.ScopeBodies[0] := 'body:' + CurrentBody;
  end;
  SketchId := 0;
  if AThrough then Txt := 'corte de lado a lado'
  else if ACut then Txt := 'corte de ' + Mm(AHeight) + ' mm'
  else if ANewBody then Txt := 'corpo novo de ' + Mm(AHeight) + ' mm'
  else Txt := 'sólido de ' + Mm(AHeight) + ' mm';
  Result := Build(X, Txt);
  if ACut and (RB.TotalVolume > V0 - 1E-6) then
    raise Exception.Create('O corte não tirou material. Confira a posição do desenho.');
  if not ACut and (ANewBody or (CurrentBody = '') or (RB.FindBody(CurrentBody) = nil)) then
    CurrentBody := RB.Body(RB.BodyCount - 1).Name;
end;

function TCadModelAPI.Blend(AOp: Integer; const ASide: string; ASize: Double; AFillet: Boolean): Integer;
var
  E: TCadStrArray;
  F: TCadBlendBase;
begin
  Positive(ASize, 'A medida');
  E := SideEdges(Op(AOp), SideOf(ASide));
  if AFillet then
  begin
    F := TCadFillet3D.Create;
    TCadFillet3D(F).Radius := ASize;
  end
  else
  begin
    F := TCadChamfer3D.Create;
    TCadChamfer3D(F).Mode := cmDistance;
    TCadChamfer3D(F).Distance := ASize;
  end;
  F.Edges := E;
  Doc.AddFeature(F);
  if AFillet then Result := Build(F, 'filete de ' + Mm(ASize) + ' mm')
  else Result := Build(F, 'chanfro de ' + Mm(ASize) + ' mm');
end;

function TCadModelAPI.Thread(const ASize: string): TCadThread;
begin
  if not CadFindThread(ASize, Result) then
    raise Exception.Create('Medida de rosca desconhecida: ''' + ASize +
      '''. Use M2, M2.5, M3, M4, M5, M6, M8, M10, M12, M14, M16, M20 ou M24.');
end;

procedure TCadModelAPI.Hex(const ASize: string; out K, H, N: Double);
begin
  Thread(ASize);
  if not CadHexSizes(ASize, K, H, N) then
    raise Exception.Create('Sem medida de sextavado para ' + ASize + '.');
end;

{ ---- comandos ---- }

procedure TCadModelAPI.NovaPeca(Nome: string);
begin
  try
    if Trim(Nome) = '' then raise Exception.Create('Dê um nome para a peça.');
    Doc.Name := Trim(Nome);
  except on X: Exception do Fail(X.Message); end;
end;

procedure TCadModelAPI.Material(Nome: string);
var M: TCadMaterial;
begin
  try
    if not CadFindMaterial(Nome, M) then
      raise Exception.Create('Material desconhecido: ''' + Nome + '''. Exemplos: ''Aço 1020'', ''PLA'', ''PETG''.');
    Doc.Material := M.Name;
  except on X: Exception do Fail(X.Message); end;
end;

procedure TCadModelAPI.Mostrar(Texto: string);
begin
  try
    if (Log <> nil) and (Log.Count < 2000) then Log.Add(Texto);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.EsbocoPlano(Plano: string): Integer;
begin
  Result := 0;
  try
    if SameText(Trim(Plano), 'superior') then Result := OpenSketch('plane:' + IntToStr(MCAD_ID_SUPERIOR))
    else if SameText(Trim(Plano), 'frontal') then Result := OpenSketch('plane:' + IntToStr(MCAD_ID_FRONTAL))
    else if SameText(Trim(Plano), 'lateral') then Result := OpenSketch('plane:' + IntToStr(MCAD_ID_LATERAL))
    else raise Exception.Create('Plano desconhecido: ''' + Plano + '''. Use ''superior'', ''frontal'' ou ''lateral''.');
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.EsbocoAltura(Altura: Double): Integer;
var P: TCadPlane;
begin
  Result := 0;
  try
    if IsNan(Altura) or (Abs(Altura) > 100000) then raise Exception.Create('Altura inválida.');
    if Abs(Altura) < 1E-9 then
      Exit(OpenSketch('plane:' + IntToStr(MCAD_ID_SUPERIOR)));
    if SketchId <> 0 then OpenSketch(''); { mesma recusa dos outros }
    P := Doc.AddPlane(ptOffset, ['plane:' + IntToStr(MCAD_ID_SUPERIOR)], Abs(Altura));
    P.Flip := Altura < 0;
    Build(P, 'plano a ' + Mm(Altura) + ' mm');
    Result := OpenSketch('plane:' + IntToStr(P.Id));
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.EsbocoNaFace(Operacao: Integer; Lado: string): Integer;
begin
  Result := 0;
  try
    Result := OpenSketch('face:' + CapFace(Op(Operacao), SideOf(Lado)));
  except on X: Exception do Fail(X.Message); end;
end;

procedure TCadModelAPI.Circulo(X: Double; Y: Double; Diametro: Double);
begin
  try
    Positive(Diametro, 'O diâmetro');
    Sketch.AddCircle(X, Y, Diametro / 2);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.Retangulo(X: Double; Y: Double; Largura: Double; Altura: Double);
begin
  try
    Positive(Largura, 'A largura');
    Positive(Altura, 'A altura');
    Sketch.AddRectangle(X - Largura / 2, Y - Altura / 2, X + Largura / 2, Y + Altura / 2);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.Sextavado(X: Double; Y: Double; Chave_: Double);
begin
  try
    Positive(Chave_, 'A medida da chave');
    Sketch.AddPolygon(X, Y, Chave_ / Sqrt(3), 6, 90);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.Poligono(X: Double; Y: Double; Diametro: Double; Lados: Integer);
begin
  try
    Positive(Diametro, 'O diâmetro');
    if (Lados < 3) or (Lados > 100) then raise Exception.Create('O polígono precisa ter de 3 a 100 lados.');
    Sketch.AddPolygon(X, Y, Diametro / 2, Lados, 90);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.Linha(X1: Double; Y1: Double; X2: Double; Y2: Double);
begin
  try
    if Sqrt(Sqr(X2 - X1) + Sqr(Y2 - Y1)) < 1E-6 then
      raise Exception.Create('A linha começa e termina no mesmo ponto.');
    Sketch.AddLine(X1, Y1, X2, Y2);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.MCRawLine(X1,Y1,X2,Y2:Double; Tipo:string);
begin
  try
    if Sqrt(Sqr(X2 - X1) + Sqr(Y2 - Y1)) < 1E-6 then
      raise Exception.Create('A linha começa e termina no mesmo ponto.');
    if SameText(Trim(Tipo), 'normal') then Sketch.AddLine(X1, Y1, X2, Y2)
    else if SameText(Trim(Tipo), 'apoio') then Sketch.AddLine(X1, Y1, X2, Y2, True)
    else if SameText(Trim(Tipo), 'centro') then Sketch.AddCenterline(X1, Y1, X2, Y2)
    else raise Exception.Create('Tipo de linha desconhecido: ''' + Tipo + '''. Use ''normal'', ''apoio'' ou ''centro''.');
  except on E: Exception do Fail(E.Message); end;
end;

function TCadModelAPI.Arco(CX: Double; CY: Double; X1: Double; Y1: Double; X2: Double; Y2: Double): Integer;
var R1, R2: Double;
begin
  Result := 0;
  try
    R1 := Sqrt(Sqr(X1 - CX) + Sqr(Y1 - CY)); R2 := Sqrt(Sqr(X2 - CX) + Sqr(Y2 - CY));
    if R1 < 1E-6 then raise Exception.Create('O arco começa no próprio centro.');
    if Abs(R1 - R2) > 1E-3 then
      raise Exception.CreateFmt('O arco começa a %s mm do centro e termina a %s mm. As duas distâncias precisam ser iguais.', [Mm(R1), Mm(R2)]);
    if Sqrt(Sqr(X2 - X1) + Sqr(Y2 - Y1)) < 1E-6 then raise Exception.Create('O arco começa e termina no mesmo ponto. Para a volta inteira, use Circulo.');
    Result := Sketch.AddArc(CX, CY, X1, Y1, X2, Y2);
  except on E: Exception do Fail(E.Message); end;
end;

procedure TCadModelAPI.Renomear(Operacao: Integer; Nome: string);
var F, Other: TCadFeature; C: Char;
begin
  try
    F := Doc.FindById(Operacao); Nome := Trim(Nome);
    if F = nil then raise Exception.Create('Este número não é de uma operação da peça.');
    if Nome = '' then raise Exception.Create('Dê um nome para a operação.');
    { separam as partes dos nomes de face }
    for C in Nome do if C in ['|', '/', '@', '"', ':', #0..#31] then
      raise Exception.Create('O nome da operação não pode ter | / @ " nem dois-pontos.');
    Other := Doc.FindByName(Nome);
    if (Other <> nil) and (Other <> F) then raise Exception.Create('Já existe uma operação com o nome ''' + Nome + '''.');
    if F.Name = Nome then Exit;
    { as faces levam o nome da operacao: quem ja aponta para elas se perderia }
    if (Doc.Count > 0) and (Doc.Feature(Doc.Count - 1) <> F) then
      raise Exception.Create('Dê o nome logo depois de criar a operação, antes da seguinte.');
    if CurrentBody = F.Name then CurrentBody := Nome;
    F.Name := Nome; RB.Invalidate; RB.Rebuild;
    if (CurrentBody <> '') and (RB.FindBody(CurrentBody) = nil) and (RB.BodyCount > 0) then CurrentBody := RB.Body(RB.BodyCount - 1).Name;
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Extrudar(Altura: Double): Integer;
begin
  Result := 0;
  try Result := MakeSolid(Altura, False, False, False);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.NovoCorpo(Altura: Double): Integer;
begin
  Result := 0;
  try Result := MakeSolid(Altura, False, False, True);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Cortar(Profundidade: Double): Integer;
begin
  Result := 0;
  try Result := MakeSolid(Profundidade, True, False, False);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.CortarTudo: Integer;
begin
  Result := 0;
  try Result := MakeSolid(0, True, True, False);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Chanfro(Operacao: Integer; Lado: string; Medida: Double): Integer;
begin
  Result := 0;
  try Result := Blend(Operacao, Lado, Medida, False);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Filete(Operacao: Integer; Lado: string; Raio: Double): Integer;
begin
  Result := 0;
  try Result := Blend(Operacao, Lado, Raio, True);
  except on X: Exception do Fail(X.Message); end;
end;

procedure TCadModelAPI.Rosca(Operacao: Integer; Medida: string; Comprimento: Double; Folga: Double);
var
  X: TCadExtrude;
  T: TCadModelThread;
  Th: TCadThread;
  B, F: Integer;
  Info: TCadFaceInfo;
begin
  try
    X := Op(Operacao);
    Th := Thread(Medida);
    if (Comprimento < 0) or IsNan(Comprimento) then
      raise Exception.Create('O comprimento da rosca não pode ser negativo (0 = inteiro).');
    if (Folga < 0) or (Folga > 1) or IsNan(Folga) then
      raise Exception.Create('A folga precisa ficar entre 0 e 1 mm. Para impressora 3D, comece com 0.15.');
    for B := 0 to RB.BodyCount - 1 do
      for F := 0 to RB.Body(B).Mesh.FaceCount - 1 do
      begin
        Info := RB.Body(B).Mesh.Faces[F];
        if (Info.Surf <> skCylinder) or (Pos(X.Name + '/', Info.Name) <> 1) then Continue;
        if (2 * Info.Radius > Th.D + 0.01) or (2 * Info.Radius < CadTapDrill(Th, False) - 0.01) then
          raise Exception.CreateFmt('O cilindro tem %s mm e não serve para %s. Pino: Nominal(''%s'') = %s; furo: FuroDaRosca(''%s'') = %s.',
            [Mm(2 * Info.Radius), Th.Size, Th.Size, Mm(Th.D), Th.Size, Mm(CadTapDrill(Th, False))]);
        T := TCadModelThread.Create;
        T.FaceRef := 'face:' + Info.Name;
        T.Size := Th.Size;
        T.Length := Comprimento;
        T.Clearance := Folga;
        T.FlipStart := VDot(Info.Axis, UpDir(X)) < 0; { sempre a partir do topo }
        Doc.AddFeature(T);
        Build(T, 'rosca ' + Th.Size);
        Exit;
      end;
    raise Exception.Create('A rosca precisa de um pino ou furo redondo: desenhe com Circulo.');
  except on E: Exception do Fail(E.Message); end;
end;

function TCadModelAPI.Nominal(Medida: string): Double;
begin
  Result := 0;
  try Result := Thread(Medida).D;
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Passo(Medida: string): Double;
begin
  Result := 0;
  try Result := Thread(Medida).Pitch;
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.FuroDaRosca(Medida: string): Double;
begin
  Result := 0;
  try Result := CadTapDrill(Thread(Medida), False);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.FuroDePassagem(Medida: string): Double;
begin
  Result := 0;
  try Result := Thread(Medida).Clear[hfNormal];
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Chave(Medida: string): Double;
var H, N: Double;
begin
  Result := 0;
  try Hex(Medida, Result, H, N);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.AlturaCabeca(Medida: string): Double;
var K, N: Double;
begin
  Result := 0;
  try Hex(Medida, K, Result, N);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.AlturaPorca(Medida: string): Double;
var K, H: Double;
begin
  Result := 0;
  try Hex(Medida, K, H, Result);
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Volume: Double;
begin
  Result := 0;
  try Result := RB.TotalVolume;
  except on X: Exception do Fail(X.Message); end;
end;

function TCadModelAPI.Numero(Valor: Double): string;
begin
  Result := '';
  try Result := Mm(Valor);
  except on X: Exception do Fail(X.Message); end;
end;

destructor TCadModelAPI.Destroy;
begin PendingExtrude.Free; inherited Destroy; end;

function TCadModelAPI.PlanoPadrao(Nome:string):Integer;
var P:TCadStdPlane;
begin Result:=0; try for P:=Low(TCadStdPlane) to High(TCadStdPlane) do
 if SameText(Nome,Copy(CAD_STD_PLANE_NAMES[P],7,MaxInt)) then Exit(Doc.StdPlane(P).Id);
 raise Exception.Create('Plano padrao desconhecido: '+Nome); except on X:Exception do Fail(X.Message); end; end;

function TCadModelAPI.RefPlano(Id:Integer):string;
begin Result:=''; try if not (Doc.FindById(Id) is TCadPlane) then raise Exception.Create('Referencia de plane invalida'); Result:='plane:'+IntToStr(Id); except on X:Exception do Fail(X.Message); end; end;

function TCadModelAPI.RefEixo(Id:Integer):string;
begin Result:=''; try if not (Doc.FindById(Id) is TCadAxis) then raise Exception.Create('Referencia de axis invalida'); Result:='axis:'+IntToStr(Id); except on X:Exception do Fail(X.Message); end; end;

function TCadModelAPI.MCRawPlane(Tipo,R1,R2,R3:string; Distancia,Angulo:Double; Inverter:Boolean; Quantidade:Integer):Integer;
var P:TCadPlane; K:TCadPlaneType; Refs:TCadStrArray; A:array[0..2] of string; I:Integer; Found:Boolean; V:string;
begin Result:=0; P:=nil; try try
 if IsNan(Distancia) or IsInfinite(Distancia) or IsNan(Angulo) or IsInfinite(Angulo) then raise Exception.Create('Valor invalido de plano');
 Found:=False; for K:=Succ(Low(TCadPlaneType)) to High(TCadPlaneType) do if SameText(CAD_PLANE_TYPE_CODES[K],Tipo) then begin Found:=True; Break; end;
 if not Found then raise Exception.Create('Tipo de plano desconhecido: '+Tipo);
 if Quantidade<>1 then raise Exception.Create('Quantidade de planos diferente de 1 ainda nao suportada pelo script');
 A[0]:=R1; A[1]:=R2; A[2]:=R3; SetLength(Refs,CAD_PLANE_TYPE_REFS[K]);
 for I:=0 to 2 do if I<Length(Refs) then begin if Trim(A[I])='' then raise Exception.Create('Referencia de plano obrigatoria'); Refs[I]:=A[I];end else if Trim(A[I])<>'' then raise Exception.Create('Referencia excedente para este tipo de plano');
 if (K<>ptOffset) and (Distancia<>0) then raise Exception.Create('Distancia nao se aplica ao tipo de plano');
 if (K<>ptAngle) and (Angulo<>0) then raise Exception.Create('Angulo nao se aplica ao tipo de plano');
 P:=TCadPlane.Create; P.PlaneType:=K; P.Refs:=Refs; P.Distance:=Distancia; P.Angle:=Angulo; P.Flip:=Inverter; P.Count:=Quantidade;
 V:=P.Validate; if V<>'' then raise Exception.Create(V); Doc.AddFeature(P); V:='plano '+Tipo; Result:=P.Id; P:=nil; Build(Doc.FindById(Result),V);
 except on X:Exception do Fail(X.Message); end; finally P.Free; end; end;

function TCadModelAPI.MCRawAxis(Tipo,R1,R2:string):Integer;
var A:TCadAxis; K:TCadAxisType; Found:Boolean; V:string;
begin Result:=0; A:=nil; try try
 Found:=False; for K:=Low(TCadAxisType) to High(TCadAxisType) do if SameText(CAD_AXIS_TYPE_CODES[K],Tipo) then begin Found:=True; Break; end;
 if not Found then raise Exception.Create('Tipo de eixo desconhecido: '+Tipo);
 if (Trim(R1)='') or ((CAD_AXIS_TYPE_REFS[K]=2) and (Trim(R2)='')) or ((CAD_AXIS_TYPE_REFS[K]=1) and (Trim(R2)<>'')) then raise Exception.Create('Referencias do eixo invalidas');
 A:=TCadAxis.Create; A.AxisType:=K; SetLength(A.Refs,CAD_AXIS_TYPE_REFS[K]); A.Refs[0]:=R1; if Length(A.Refs)=2 then A.Refs[1]:=R2;
 V:=A.Validate; if V<>'' then raise Exception.Create(V); Doc.AddFeature(A); Result:=A.Id; A:=nil; Build(Doc.FindById(Result),'eixo '+Tipo);
 except on X:Exception do Fail(X.Message); end; finally A.Free; end; end;

function TCadModelAPI.MCRawSketch(Referencia,Nome:string):Integer;
var S:TCadSketch; Fr:TCadFrame; V:string;
begin Result:=0; try Result:=OpenSketch(Referencia); S:=Sketch;
 if not RB.SketchFrame(S,Fr,V) then raise Exception.Create(V);
 if Nome<>'' then begin if Doc.FindByName(Nome)<>nil then raise Exception.Create('Nome de esboco duplicado: '+Nome); S.Name:=Nome;end;
 except on X:Exception do Fail(X.Message);end;end;

function TCadModelAPI.MCRawFinish(Id:Integer):Integer;
var S:TCadSketch;
begin Result:=0; try S:=Sketch; if (Id<>0) and (Id<>S.Id) then raise Exception.Create('Esboco ativo diferente do solicitado'); if S.EntityCount=0 then raise Exception.Create('Esboco vazio'); Result:=S.Id; SketchId:=0; Build(S,'finalizar esboco'); except on X:Exception do Fail(X.Message); end;end;

function TCadModelAPI.Ponto(X,Y:Double):Integer;
begin Result:=0; try if IsNan(X) or IsInfinite(X) or IsNan(Y) or IsInfinite(Y) then raise Exception.Create('Ponto invalido'); Result:=Sketch.AddPoint(X,Y); except on E:Exception do Fail(E.Message);end;end;

procedure TCadModelAPI.MCRawExtBegin(Id,Modo:Integer);
var S:TCadFeature;
begin try if PendingExtrude<>nil then raise Exception.Create('Extrusao pendente'); S:=Doc.FindById(Id); if not (S is TCadSketch) or (TCadSketch(S).EntityCount=0) then raise Exception.Create('Esboco ausente ou vazio'); if (SketchId<>0) and (SketchId<>Id) then raise Exception.Create('Finalize o esboco ativo');
 if Modo in [1,3] then PendingExtrude:=TCadExtrudeCut.Create else PendingExtrude:=TCadExtrude.Create; PendingExtrude.SketchId:=Id; PendingMode:=Modo;
 except on X:Exception do Fail(X.Message);end;end;

procedure TCadModelAPI.MCRawExtStart(Inicio,Referencia:string; Deslocamento:Double; Inverter:Boolean);
var K:TCadExtrudeStart; Found:Boolean;
begin try Found:=False; for K:=Low(TCadExtrudeStart) to High(TCadExtrudeStart) do if SameText(CAD_START_CODES[K],Inicio) then begin Found:=True; Break;end; if not Found then raise Exception.Create('Inicio desconhecido');
 if IsNan(Deslocamento) or IsInfinite(Deslocamento) then raise Exception.Create('Deslocamento invalido');
 PendingExtrude.StartKind:=K; PendingExtrude.StartRef:=Referencia; PendingExtrude.StartOffset:=Deslocamento; PendingExtrude.StartReverse:=Inverter;
 except on X:Exception do Fail(X.Message);end;end;

procedure TCadModelAPI.MCRawExtDir(N:Integer; Condicao: string; Profundidade: Double; Expressao: string; Inverter: Boolean; ReferenciaDirecao: string; Alvo: string; Deslocamento: Double; InverterDeslocamento: Boolean; TransladarSuperficie: Boolean; Inclinacao: Double; InclinacaoParaFora: Boolean);
var K:TCadEndCondition; D:TCadExtrudeDir; Found:Boolean;
begin try Found:=False; for K:=Low(TCadEndCondition) to High(TCadEndCondition) do if SameText(CAD_END_CODES[K],Condicao) then begin Found:=True;Break;end; if not Found then raise Exception.Create('Condicao final desconhecida');
 if IsNan(Profundidade) or IsInfinite(Profundidade) or IsNan(Deslocamento) or IsInfinite(Deslocamento) or IsNan(Inclinacao) or IsInfinite(Inclinacao) then raise Exception.Create('Parametro numerico invalido');
 D:=CadDefaultDir(Profundidade); D.EndCond:=K; D.DepthExpr:=Expressao; D.Reverse:=Inverter; D.DirRef:=ReferenciaDirecao; D.Target:=Alvo; D.Offset:=Deslocamento; D.OffsetReverse:=InverterDeslocamento; D.TranslateSurface:=TransladarSuperficie; D.Draft:=Inclinacao; D.DraftOutward:=InclinacaoParaFora;
 if N=1 then PendingExtrude.Dir1:=D else if N=2 then PendingExtrude.Dir2:=D else raise Exception.Create('Direcao invalida');
 except on X:Exception do Fail(X.Message);end;end;

procedure TCadModelAPI.MCRawExtThin(UsarDir2,Fino:Boolean; TipoFino:string; E1,E2:Double; Inv,Tampar:Boolean; Tampa:Double);
var K:TCadThinType; Found:Boolean;
begin try Found:=False; for K:=Low(TCadThinType) to High(TCadThinType) do if SameText(CAD_THIN_CODES[K],TipoFino) then begin Found:=True;Break;end; if not Found then raise Exception.Create('Tipo fino desconhecido');
 if IsNan(E1) or IsInfinite(E1) or IsNan(E2) or IsInfinite(E2) or IsNan(Tampa) or IsInfinite(Tampa) then raise Exception.Create('Espessura invalida');
 PendingExtrude.UseDir2:=UsarDir2; PendingExtrude.Thin:=Fino; PendingExtrude.ThinType:=K; PendingExtrude.ThinT1:=E1; PendingExtrude.ThinT2:=E2; PendingExtrude.ThinReverse:=Inv; PendingExtrude.CapEnds:=Tampar; PendingExtrude.CapThickness:=Tampa;
 except on X:Exception do Fail(X.Message);end;end;

procedure TCadModelAPI.MCRawExtScope(Contornos:string; Mesclar,Flip,Todos,Auto:Boolean; Corpos:string);
var L:TStringList; I:Integer;
begin try L:=TStringList.Create;try L.Delimiter:=';'; L.StrictDelimiter:=True; L.DelimitedText:=Contornos;SetLength(PendingExtrude.Contours,L.Count); for I:=0 to L.Count-1 do begin if Trim(L[I])='' then raise Exception.Create('Contorno vazio'); PendingExtrude.Contours[I]:=Trim(L[I]);end;
 L.DelimitedText:=Corpos;SetLength(PendingExtrude.ScopeBodies,L.Count);for I:=0 to L.Count-1 do begin if Trim(L[I])='' then raise Exception.Create('Corpo vazio'); PendingExtrude.ScopeBodies[I]:=Trim(L[I]);end;
 PendingExtrude.Merge:=Mesclar; PendingExtrude.FlipSide:=Flip; PendingExtrude.ScopeAll:=Todos; PendingExtrude.ScopeAuto:=Auto;finally L.Free;end;
 except on X:Exception do Fail(X.Message);end;end;

function TCadModelAPI.MCRawExtCommit:Integer;
var X:TCadExtrude; V:string; V0:Double;
begin Result:=0; try X:=PendingExtrude; if X=nil then raise Exception.Create('Extrusao ausente');
 if (PendingMode=2) and X.Merge then raise Exception.Create('NovoCorpo exige Mesclar=False');
 if (PendingMode=3) and (X.Dir1.EndCond<>ecThroughAllBoth) then raise Exception.Create('CortarTudo exige through_all_both');
 if X.IsCut and (RB.BodyCount=0) then raise Exception.Create('Nao ha corpo para cortar');
 V:=X.Validate; if V<>'' then raise Exception.Create(V); V0:=RB.TotalVolume;
 Doc.AddFeature(X); PendingExtrude:=nil; SketchId:=0; Result:=Build(X,'extrusao/corte parametrico');
 if X.IsCut and (RB.TotalVolume>V0-1e-6) then raise Exception.Create('O corte nao tirou material');
 if (not X.IsCut) and (RB.BodyCount>0) then CurrentBody:=RB.Body(RB.BodyCount-1).Name;
 except on E:Exception do Fail(E.Message);end;end;

function TCadModelAPI.MCRawHole(Esboco: Integer; Tipo: string; Medida: string; Ajuste: string; PassoFino: Boolean; Diametro: Double; Condicao: string; Profundidade: Double; PontaBroca: Boolean; Inverter: Boolean; ComprimentoRosca: Double):Integer;
var H:TCadHole; K:TCadHoleType; F:TCadHoleFit; C:TCadHoleEnd; Found:Boolean; V:string;
begin Result:=0; H:=nil; try try if not (Doc.FindById(Esboco) is TCadSketch) then raise Exception.Create('Esboco de furo invalido');
 if (SketchId<>0) and (SketchId<>Esboco) then raise Exception.Create('Finalize o esboco ativo');
 if (IsNan(Diametro) or IsInfinite(Diametro) or IsNan(Profundidade) or IsInfinite(Profundidade) or IsNan(ComprimentoRosca) or IsInfinite(ComprimentoRosca)) then raise Exception.Create('Medida de furo invalida');
 H:=TCadHole.Create; H.SketchId:=Esboco;
 Found:=False; for K:=Low(TCadHoleType) to High(TCadHoleType) do if SameText(CAD_HOLE_TYPE_CODES[K],Tipo) then begin Found:=True;Break;end; if not Found then raise Exception.Create('Tipo de furo desconhecido');H.HoleType:=K;
 Found:=False; for F:=Low(TCadHoleFit) to High(TCadHoleFit) do if SameText(CAD_HOLE_FIT_CODES[F],Ajuste) then begin Found:=True;Break;end; if not Found then raise Exception.Create('Ajuste de furo desconhecido');H.Fit:=F;
 Found:=False; for C:=Low(TCadHoleEnd) to High(TCadHoleEnd) do if SameText(CAD_HOLE_END_CODES[C],Condicao) then begin Found:=True;Break;end; if not Found then raise Exception.Create('Condicao de furo desconhecida');H.EndCond:=C;
 H.Size:=Medida; H.FinePitch:=PassoFino; H.Diameter:=Diametro; H.Depth:=Profundidade; H.DrillTip:=PontaBroca; H.Reverse:=Inverter; H.ThreadDepth:=ComprimentoRosca;
 V:=H.Validate; if V<>'' then raise Exception.Create(V); Doc.AddFeature(H); Result:=H.Id; H:=nil; SketchId:=0; Build(Doc.FindById(Result),'furo parametrico');
 except on X:Exception do Fail(X.Message);end; finally H.Free;end;end;

function TCadModelAPI.MCRawRevolve(Corte:Boolean; Esboco:Integer; Eixo,Condicao:string; Angulo:Double; Inverter,UsarDirecao2:Boolean; Angulo2:Double; Contornos:string; Mesclar,InverterLadoCorte:Boolean):Integer;
var X:TCadRevolve; K:TCadRevolveCond; Found:Boolean; L:TStringList; V:string; V0:Double; I:Integer;
begin
  Result := 0; X := nil;
  try
    try
      if not (Doc.FindById(Esboco) is TCadSketch) or (TCadSketch(Doc.FindById(Esboco)).EntityCount = 0) then raise Exception.Create('Esboço ausente ou vazio.');
      if (SketchId <> 0) and (SketchId <> Esboco) then raise Exception.Create('Finalize o esboço ativo antes.');
      if IsNan(Angulo) or IsInfinite(Angulo) or IsNan(Angulo2) or IsInfinite(Angulo2) then raise Exception.Create('Ângulo inválido.');
      if Corte and (RB.BodyCount = 0) then raise Exception.Create('Ainda não há sólido para cortar.');
      Found := False;
      for K := Low(TCadRevolveCond) to High(TCadRevolveCond) do
        if SameText(CAD_REVOLVE_COND_CODES[K], Condicao) then begin Found := True; Break; end;
      if not Found then raise Exception.Create('Condição de revolução desconhecida: ''' + Condicao + '''. Use ''blind'' ou ''mid_plane''.');
      if Corte then X := TCadRevolveCut.Create else X := TCadRevolve.Create;
      X.SketchId := Esboco; X.AxisRef := Trim(Eixo); X.Cond := K; X.Angle := Angulo; X.Reverse := Inverter;
      X.UseDir2 := UsarDirecao2; X.Angle2 := Angulo2; X.Merge := Mesclar; X.FlipSide := InverterLadoCorte;
      L := TStringList.Create;
      try
        L.Delimiter := ';'; L.StrictDelimiter := True; L.DelimitedText := Contornos; SetLength(X.Contours, L.Count);
        for I := 0 to L.Count - 1 do
        begin if Trim(L[I]) = '' then raise Exception.Create('Contorno vazio.'); X.Contours[I] := Trim(L[I]); end;
      finally L.Free; end;
      V := X.Validate; if V <> '' then raise Exception.Create(V);
      V0 := RB.TotalVolume; Doc.AddFeature(X); Result := X.Id; SketchId := 0; X := nil;
      if Corte then V := 'corte por revolução de ' else V := 'revolução de ';
      Build(Doc.FindById(Result), V + Mm(Angulo) + '°');
      if Corte and (RB.TotalVolume > V0 - 1E-6) then raise Exception.Create('O corte não tirou material. Confira a posição do desenho.');
      if not Corte and (RB.TotalVolume < V0 + 1E-6) then raise Exception.Create('A revolução não acrescentou material. Confira a posição do desenho.');
      if not Corte and (not Mesclar or (CurrentBody = '') or (RB.FindBody(CurrentBody) = nil)) then CurrentBody := RB.Body(RB.BodyCount - 1).Name;
    except on E: Exception do Fail(E.Message); end;
  finally X.Free; end;
end;

{ ---- execucao ---- }

function ModelUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var I: Integer;
begin
  Result := Name = 'SYSTEM';
  if Result then begin
    Sender.AddTypeS('TDirecaoExtrusao','record Condicao:string; Profundidade:Double; Expressao:string; Inverter:Boolean; ReferenciaDirecao:string; Alvo:string; Deslocamento:Double; InverterDeslocamento:Boolean; TransladarSuperficie:Boolean; Inclinacao:Double; InclinacaoParaFora:Boolean; end');
    Sender.AddTypeS('TExtrusao','record Inicio:string; ReferenciaInicio:string; DeslocamentoInicio:Double; InverterInicio:Boolean; Direcao1:TDirecaoExtrusao; Direcao2:TDirecaoExtrusao; UsarDirecao2:Boolean; Fino:Boolean; TipoFino:string; Espessura1:Double; Espessura2:Double; InverterFino:Boolean; TamparExtremidades:Boolean; EspessuraTampa:Double; Contornos:string; Mesclar:Boolean; InverterLadoCorte:Boolean; EscopoTodos:Boolean; EscopoAutomatico:Boolean; Corpos:string; end');
    Sender.AddTypeS('TFuro','record Esboco:Integer; Tipo:string; Medida:string; Ajuste:string; PassoFino:Boolean; Diametro:Double; Condicao:string; Profundidade:Double; PontaBroca:Boolean; Inverter:Boolean; ComprimentoRosca:Double; end');
    Sender.AddTypeS('TRevolucao','record Esboco:Integer; Eixo:string; Condicao:string; Angulo:Double; Inverter:Boolean; UsarDirecao2:Boolean; Angulo2:Double; Contornos:string; Mesclar:Boolean; InverterLadoCorte:Boolean; end');
    for I := 0 to High(COMMANDS) do Sender.AddDelphiFunction(COMMANDS[I].Decl);
    for I := 0 to High(RAW_COMMANDS) do Sender.AddDelphiFunction(RAW_COMMANDS[I].Decl);
  end;
end;

procedure ModelSourceLine(Sender: TPSDebugExec; const Name: tbtString; Position, Row, Col: Cardinal);
begin
  if Row>HEADER_LINES then begin
    TCadModelAPI(Sender.Id).Row := Row-HEADER_LINES;
    TCadModelAPI(Sender.Id).Col := Col;
  end;
end;

procedure ModelRunLine(Sender: TPSExec);
var A: TCadModelAPI;
begin
  A := TCadModelAPI(Sender.Id);
  Dec(A.Budget);
  if A.Budget <= 0 then
    A.Fail('O programa repetiu demais. Confira o while, o repeat ou o for.');
end;

function CadRunModelScript(const ASource: string; ADoc: TCadDocument; ARB: TCadRebuilder;
  ALog: TStrings; AOnStep: TCadScriptStep): TCadScriptResult;
var
  C: TPSPascalCompiler;
  E: TPSDebugExec;
  API: TCadModelAPI;
  Code, Debug: tbtString;
  Resolved, ResolveError: string;
  ResolveRow, ResolveCol: Integer;
  I: Integer;
begin
  Result := Default(TCadScriptResult);
  C := nil; E := nil; API := nil;
  try
    try
      if Trim(ASource) = '' then raise Exception.Create('O programa está vazio.');
      if Length(ASource) > CAD_SCRIPT_MAX_SOURCE then raise Exception.Create('O programa passa de 64 KB.');
      if not CadResolveCalls(ASource, ROUTES, HIDDEN, Resolved, ResolveError, ResolveRow, ResolveCol) then begin
        Result.Error:=ResolveError; Result.Line:=ResolveRow; Result.Col:=ResolveCol; Exit; end;
      C := TPSPascalCompiler.Create;
      C.OnUses := @ModelUses;
      if not C.Compile(SCRIPT_HEADER+Resolved) or not C.GetOutput(Code) or not C.GetDebugOutput(Debug) then
      begin
        for I := 0 to C.MsgCount - 1 do
          if (C.Msg[I].ErrorType = 'Error') or (Result.Error = '') then
          begin
            Result.Line := Max(0,Integer(C.Msg[I].Row)-HEADER_LINES);
            Result.Col := C.Msg[I].Col;
            Result.Error := string(C.Msg[I].ShortMessageToString);
            if C.Msg[I].ErrorType = 'Error' then Break;
          end;
        if Result.Error = '' then Result.Error := 'O programa não foi compilado.';
        Exit;
      end;
      ADoc.NewPart;
      ARB.Invalidate;
      API := TCadModelAPI.Create;
      API.Doc := ADoc; API.RB := ARB; API.Log := ALog; API.OnStep := AOnStep;
      API.Budget := 200000;
      E := TPSDebugExec.Create;
      E.Id := API;
      API.Exec := E;
      for I := 0 to High(COMMANDS) do
        E.RegisterDelphiMethod(API, API.MethodAddress(COMMANDS[I].Name), COMMANDS[I].Name, cdRegister);
      for I := 0 to High(RAW_COMMANDS) do
        E.RegisterDelphiMethod(API, API.MethodAddress(RAW_COMMANDS[I].Name), RAW_COMMANDS[I].Name, cdRegister);
      if not E.LoadData(Code) then raise Exception.Create('Não foi possível carregar o programa.');
      E.LoadDebugData(Debug);
      E.DebugEnabled := True;
      E.OnRunLine := @ModelRunLine;
      E.OnSourceLine := @ModelSourceLine;
      E.RunScript;
      API.Exec := nil;
      Result.Steps := API.Steps;
      if (API.Failure = '') and (E.ExceptionCode <> erNoError) then
        API.Fail(string(TIFErrorToString(E.ExceptionCode, E.ExceptionString)));
      if (API.Failure = '') and (API.SketchId <> 0) then
        API.Fail('O último desenho não virou sólido. Termine com Extrudar ou Cortar.');
      if (API.Failure = '') and (ARB.BodyCount = 0) then
        API.Fail('O programa terminou sem criar nenhum sólido.');
      if API.Failure <> '' then
      begin
        Result.Error := API.Failure;
        Result.Line := API.FailLine;
        Result.Col := API.FailCol;
        Exit;
      end;
      Result.Ok := True;
    except
      on X: Exception do Result.Error := X.Message;
    end;
  finally
    E.Free;
    C.Free;
    API.Free;
  end;
end;

end.
