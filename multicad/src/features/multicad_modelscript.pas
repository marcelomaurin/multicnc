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
  multicad_blend, multicad_threads, multicad_threadop, multicad_materials;

const
  COMMANDS: array[0..26] of TCadScriptCommand = (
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
    (Name: 'Extrudar'; Decl: 'function Extrudar(Altura: Double): Integer;';
      Help: 'Levanta o desenho e vira sólido.'; Snippet: 'corpo := Extrudar(10);'),
    (Name: 'NovoCorpo'; Decl: 'function NovoCorpo(Altura: Double): Integer;';
      Help: 'Levanta o desenho como uma peça separada.'; Snippet: 'outro := NovoCorpo(10);'),
    (Name: 'Cortar'; Decl: 'function Cortar(Profundidade: Double): Integer;';
      Help: 'Corta o sólido com o desenho, até a profundidade dada.'; Snippet: 'corte := Cortar(5);'),
    (Name: 'CortarTudo'; Decl: 'function CortarTudo: Integer;';
      Help: 'Corta o sólido de lado a lado com o desenho.'; Snippet: 'furo := CortarTudo;'),
    (Name: 'Chanfro'; Decl: 'procedure Chanfro(Operacao: Integer; Lado: string; Medida: Double);';
      Help: 'Quebra a quina do ''topo'' ou da ''base'' (45 graus).'; Snippet: 'Chanfro(corpo, ''topo'', 1);'),
    (Name: 'Filete'; Decl: 'procedure Filete(Operacao: Integer; Lado: string; Raio: Double);';
      Help: 'Arredonda a quina do ''topo'' ou da ''base''.'; Snippet: 'Filete(corpo, ''topo'', 1);'),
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

type
  TCadScriptSide = (ssTop, ssBase);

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
    CurrentBody: string;    { corpo que recebe os cortes }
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
    procedure Blend(AOp: Integer; const ASide: string; ASize: Double; AFillet: Boolean);
    function Thread(const ASize: string): TCadThread;
    procedure Hex(const ASize: string; out K, H, N: Double);
    procedure Positive(AValue: Double; const AName: string);
  published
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
    procedure Chanfro(Operacao: Integer; Lado: string; Medida: Double);
    procedure Filete(Operacao: Integer; Lado: string; Raio: Double);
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
  Result := Length(COMMANDS);
end;

function CadScriptCommand(I: Integer): TCadScriptCommand;
begin
  Result := COMMANDS[I];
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
  else raise Exception.Create('Lado desconhecido: ''' + S + '''. Use ''topo'' ou ''base''.');
end;

function TCadModelAPI.CapFace(X: TCadExtrude; ASide: TCadScriptSide): string;
var
  B, F: Integer;
  D: TCadVec3;
  Info: TCadFaceInfo;
begin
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
        if (M.Faces[T.Face].Surf <> skPlane) or (VDot(VNorm(M.Faces[T.Face].Axis), D) < 0.999) then Continue;
        V[0] := T.A; V[1] := T.B; V[2] := T.C;
        for K := 0 to 2 do
        begin
          G := Edges.IndexOf(IntToStr(V[(K + 1) mod 3]) + '_' + IntToStr(V[K]));
          if G < 0 then Continue;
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

procedure TCadModelAPI.Blend(AOp: Integer; const ASide: string; ASize: Double; AFillet: Boolean);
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
  if AFillet then Build(F, 'filete de ' + Mm(ASize) + ' mm')
  else Build(F, 'chanfro de ' + Mm(ASize) + ' mm');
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

procedure TCadModelAPI.Chanfro(Operacao: Integer; Lado: string; Medida: Double);
begin
  try Blend(Operacao, Lado, Medida, False);
  except on X: Exception do Fail(X.Message); end;
end;

procedure TCadModelAPI.Filete(Operacao: Integer; Lado: string; Raio: Double);
begin
  try Blend(Operacao, Lado, Raio, True);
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

{ ---- execucao ---- }

function ModelUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var I: Integer;
begin
  Result := Name = 'SYSTEM';
  if Result then
    for I := 0 to High(COMMANDS) do Sender.AddDelphiFunction(COMMANDS[I].Decl);
end;

procedure ModelSourceLine(Sender: TPSDebugExec; const Name: tbtString; Position, Row, Col: Cardinal);
begin
  TCadModelAPI(Sender.Id).Row := Row;
  TCadModelAPI(Sender.Id).Col := Col;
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
  I: Integer;
begin
  Result := Default(TCadScriptResult);
  C := nil; E := nil; API := nil;
  try
    try
      if Trim(ASource) = '' then raise Exception.Create('O programa está vazio.');
      if Length(ASource) > CAD_SCRIPT_MAX_SOURCE then raise Exception.Create('O programa passa de 64 KB.');
      C := TPSPascalCompiler.Create;
      C.OnUses := @ModelUses;
      if not C.Compile(ASource) or not C.GetOutput(Code) or not C.GetDebugOutput(Debug) then
      begin
        for I := 0 to C.MsgCount - 1 do
          if (C.Msg[I].ErrorType = 'Error') or (Result.Error = '') then
          begin
            Result.Line := C.Msg[I].Row;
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
