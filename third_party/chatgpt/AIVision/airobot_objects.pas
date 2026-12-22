unit airobot_objects;
{ Objetos dentro de uma area da mesa (tarefa C4 do MultiArm).

  Compara o quadro com uma foto da mesa vazia, so dentro da area marcada, e
  devolve os objetos em mm na base do robo. Com a distancia medida pelo Kinect
  usa tambem a altura. Nao usa IA.

  Limites:
  - A camera tem de ficar parada: se ela sair do lugar, refaca a foto da mesa
    vazia e a calibracao. Mudanca grande demais e recusada (MaxCoverage).
  - Um objeto com a cor da mesa, ou so um pouco mais escuro que ela, parece
    sombra e nao e visto sem a medida de altura.
  - Dois objetos iguais, encostados e alinhados, parecem um so. So o tamanho do
    objeto ensinado mostra a diferenca.
  - A calibracao vale no plano da mesa. Para objeto alto, informe a posicao da
    camera (SetCamera) e a altura: sem isso o centro sai deslocado.

  So FCL, sem interface. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, FPImage, fpjson, jsonparser, airobot_tablecal;

const
  AI_OBJCATALOG_FORMAT = 'CHATGPT.RobotObjects';
  AI_OBJCATALOG_VERSION = 1;

type
  TAIPoint2D = record X, Y: Double; end;
  TAIPolygon2D = array of TAIPoint2D;
  TAIColorRGB = array[0..2] of Double;
  TAIDepthMap = array of Word;   // mm, linha a linha; 0 = sem medida

  { imagem RGB de 8 bits }
  TAIVisionImage = class
  private
    FWidth, FHeight: Integer;
  public
    Data: array of Byte;         // R, G, B; linha a linha
    constructor Create(AWidth, AHeight: Integer);
    procedure SetSize(AWidth, AHeight: Integer);
    procedure Assign(ASource: TAIVisionImage);
    procedure LoadFromFPImage(AImage: TFPCustomImage);
    procedure SetPixel(X, Y: Integer; R, G, B: Byte);
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

  TAIDetectedObject = record
    Id: Integer;                 // 1..N neste quadro
    Name: string;                // vazio = desconhecido
    X, Y: Double;                // centro, mm na base do robo
    Angle: Double;               // lado maior, graus a partir de X, -90..90
    Width, Length, Height: Double;
    AreaMm2: Double;
    Fill: Double;                // area / retangulo (disco = 0,785)
    Solidity: Double;            // area / contorno convexo
    Color: TAIColorRGB;          // com a luz da foto da mesa vazia
    Confidence: Double;          // 0..100
    Doubtful: Boolean;
    Reason: string;              // por que e duvidoso
    ContourPx, ContourMm: TAIPolygon2D;   // contorno externo convexo
  end;
  TAIDetectedObjects = array of TAIDetectedObject;

  TAIObjectTemplate = record
    Name: string;
    Width, Length, Height: Double;   // Height 0 = nao conferir
    Fill, Solidity: Double;
    Color: TAIColorRGB;
  end;

  TAIObjectCatalog = class
  private
    FItems: array of TAIObjectTemplate;
    function GetItem(I: Integer): TAIObjectTemplate;
  public
    procedure Clear;
    function Count: Integer;
    function IndexOf(const AName: string): Integer;
    { ensina ou ensina de novo; recusa objeto duvidoso e nome vazio }
    procedure Teach(const AName: string; const AObject: TAIDetectedObject);
    procedure Delete(const AName: string);
    { semelhanca 0..1 }
    function Similarity(const AObject: TAIDetectedObject; AIndex: Integer): Double;
    function ToJSON: string;
    function LoadFromJSON(const AJSON: string; out AError: string): Boolean;
    procedure SaveToFile(const AFileName: string);
    function LoadFromFile(const AFileName: string; out AError: string): Boolean;
    property Items[I: Integer]: TAIObjectTemplate read GetItem; default;
  end;

  TAIObjectDetector = class
  private
    FEmpty: TAIVisionImage;
    FEmptyDepth: TAIDepthMap;
    FHasCamera: Boolean;
    FCamX, FCamY, FCamZ: Double;
  public
    Threshold: Double;           // diferenca minima de cor, 0..255
    ShadowMin: Double;           // sombra escurece a mesa no maximo ate esta fracao
    MinAreaMm2: Double;
    MinHeightMm: Double;         // altura que conta como objeto
    MinGapMm: Double;            // objetos mais perto que isso sao duvidosos
    MinSolidity: Double;
    MaxCoverage: Double;         // fracao da area que pode mudar
    MinSimilarity: Double;       // 0..1, para receber nome
    constructor Create;
    destructor Destroy; override;
    procedure SetEmptyTable(AImage: TAIVisionImage; const ADepth: TAIDepthMap = nil);
    { posicao da lente em mm na base do robo; ZAltura acima da mesa }
    procedure SetCamera(AX, AY, AZ: Double);
    procedure ClearCamera;
    function HasEmptyTable: Boolean;
    { AArea em mm. AHeightMm: altura suposta quando a camera nao mede.
      False = nao foi possivel examinar (nunca confundir com area vazia). }
    function Detect(AImage: TAIVisionImage; const ADepth: TAIDepthMap; ACal: TAITableCalibration;
      const AArea: TAIPolygon2D; AHeightMm: Double; ACatalog: TAIObjectCatalog;
      out AObjects: TAIDetectedObjects; out AError: string): Boolean;
  end;

function Pt2D(X, Y: Double): TAIPoint2D;
function Poly2D(const AXY: array of Double): TAIPolygon2D;
function PointInPolygon(const P: TAIPolygon2D; X, Y: Double): Boolean;
{ 3 pontos ou mais, com area e sem lados cruzados }
function ValidPolygon(const P: TAIPolygon2D; out AError: string): Boolean;

implementation

const
  TWO_COLOR = 60;       // diferenca de cor entre as metades de um objeto so
  AMBIGUOUS = 0.15;     // dois cadastros com semelhanca quase igual

function Pt2D(X, Y: Double): TAIPoint2D;
begin
  Result.X := X; Result.Y := Y;
end;

function Poly2D(const AXY: array of Double): TAIPolygon2D;
var I: Integer;
begin
  if Odd(Length(AXY)) then raise Exception.Create('Area: falta uma coordenada');
  SetLength(Result, Length(AXY) div 2);
  for I := 0 to High(Result) do Result[I] := Pt2D(AXY[2 * I], AXY[2 * I + 1]);
end;

function PointInPolygon(const P: TAIPolygon2D; X, Y: Double): Boolean;
var I, J: Integer;
begin
  Result := False;
  J := High(P);
  for I := 0 to High(P) do
  begin
    if ((P[I].Y > Y) <> (P[J].Y > Y)) and
      (X < (P[J].X - P[I].X) * (Y - P[I].Y) / (P[J].Y - P[I].Y) + P[I].X) then Result := not Result;
    J := I;
  end;
end;

function Cross(const O, A, B: TAIPoint2D): Double;
begin
  Result := (A.X - O.X) * (B.Y - O.Y) - (A.Y - O.Y) * (B.X - O.X);
end;

function PolyArea(const P: TAIPolygon2D): Double;
var I, J: Integer;
begin
  Result := 0;
  J := High(P);
  for I := 0 to High(P) do begin Result := Result + P[J].X * P[I].Y - P[I].X * P[J].Y; J := I; end;
  Result := Abs(Result) / 2;
end;

function ValidPolygon(const P: TAIPolygon2D; out AError: string): Boolean;
var I, J, N: Integer; A, B, C, D: TAIPoint2D;
begin
  Result := False; AError := '';
  N := Length(P);
  if N < 3 then begin AError := 'A area precisa de 3 pontos ou mais'; Exit; end;
  for I := 0 to N - 1 do
    if IsNan(P[I].X) or IsInfinite(P[I].X) or IsNan(P[I].Y) or IsInfinite(P[I].Y) then
    begin AError := 'Area com ponto invalido'; Exit; end;
  for I := 0 to N - 1 do
    for J := I + 2 to N - 1 do
    begin
      if (I = 0) and (J = N - 1) then Continue;
      A := P[I]; B := P[(I + 1) mod N]; C := P[J]; D := P[(J + 1) mod N];
      if (Cross(A, B, C) * Cross(A, B, D) < 0) and (Cross(C, D, A) * Cross(C, D, B) < 0) then
      begin AError := 'Os lados da area se cruzam'; Exit; end;
    end;
  if PolyArea(P) < 1 then begin AError := 'A area esta vazia'; Exit; end;
  Result := True;
end;

{ contorno convexo (cadeia monotona) }
function ConvexHull(P: TAIPolygon2D): TAIPolygon2D;

  procedure Sort(L, R: Integer);
  var I, J: Integer; M, T: TAIPoint2D;
  begin
    I := L; J := R; M := P[(L + R) div 2];
    repeat
      while (P[I].X < M.X) or ((P[I].X = M.X) and (P[I].Y < M.Y)) do Inc(I);
      while (P[J].X > M.X) or ((P[J].X = M.X) and (P[J].Y > M.Y)) do Dec(J);
      if I <= J then begin T := P[I]; P[I] := P[J]; P[J] := T; Inc(I); Dec(J); end;
    until I > J;
    if L < J then Sort(L, J);
    if I < R then Sort(I, R);
  end;

var I, K, Lo: Integer;
begin
  if Length(P) < 3 then Exit(Copy(P));
  Sort(0, High(P));
  SetLength(Result, 2 * Length(P));
  K := 0;
  for I := 0 to High(P) do
  begin
    while (K >= 2) and (Cross(Result[K - 2], Result[K - 1], P[I]) <= 0) do Dec(K);
    Result[K] := P[I]; Inc(K);
  end;
  Lo := K + 1;
  for I := High(P) - 1 downto 0 do
  begin
    while (K >= Lo) and (Cross(Result[K - 2], Result[K - 1], P[I]) <= 0) do Dec(K);
    Result[K] := P[I]; Inc(K);
  end;
  SetLength(Result, K - 1);
end;

{ menor retangulo em volta do contorno }
procedure MinRect(const H: TAIPolygon2D; out ALength, AWidth, AAngle: Double);
var I, J: Integer; DX, DY, L, U, V, U0, U1, V0, V1, Best: Double;
begin
  ALength := 0; AWidth := 0; AAngle := 0; Best := Infinity;
  for I := 0 to High(H) do
  begin
    DX := H[(I + 1) mod Length(H)].X - H[I].X; DY := H[(I + 1) mod Length(H)].Y - H[I].Y;
    L := Sqrt(DX * DX + DY * DY);
    if L < 1e-9 then Continue;
    DX := DX / L; DY := DY / L;
    U0 := Infinity; U1 := NegInfinity; V0 := Infinity; V1 := NegInfinity;
    for J := 0 to High(H) do
    begin
      U := H[J].X * DX + H[J].Y * DY; V := H[J].Y * DX - H[J].X * DY;
      U0 := Min(U0, U); U1 := Max(U1, U); V0 := Min(V0, V); V1 := Max(V1, V);
    end;
    if (U1 - U0) * (V1 - V0) < Best then
    begin
      Best := (U1 - U0) * (V1 - V0);
      ALength := U1 - U0; AWidth := V1 - V0; AAngle := RadToDeg(ArcTan2(DY, DX));
    end;
  end;
  if AWidth > ALength then
  begin
    L := ALength; ALength := AWidth; AWidth := L;
    AAngle := AAngle + 90;
  end;
  while AAngle > 90 do AAngle := AAngle - 180;
  while AAngle <= -90 do AAngle := AAngle + 180;
end;

function PolyDistance(const A, B: TAIPolygon2D): Double;

  function Seg(const P, Q, R: TAIPoint2D): Double;
  var T, DX, DY, D: Double;
  begin
    DX := R.X - Q.X; DY := R.Y - Q.Y; D := DX * DX + DY * DY;
    if D < 1e-12 then T := 0 else T := EnsureRange(((P.X - Q.X) * DX + (P.Y - Q.Y) * DY) / D, 0, 1);
    Result := Sqrt(Sqr(P.X - Q.X - T * DX) + Sqr(P.Y - Q.Y - T * DY));
  end;

var I, J: Integer;
begin
  Result := Infinity;
  for I := 0 to High(A) do
  begin
    if PointInPolygon(B, A[I].X, A[I].Y) then Exit(0);
    for J := 0 to High(B) do Result := Min(Result, Seg(A[I], B[J], B[(J + 1) mod Length(B)]));
  end;
  for I := 0 to High(B) do
  begin
    if PointInPolygon(A, B[I].X, B[I].Y) then Exit(0);
    for J := 0 to High(A) do Result := Min(Result, Seg(B[I], A[J], A[(J + 1) mod Length(A)]));
  end;
end;

function ColorDistance(const A, B: TAIColorRGB): Double;
begin
  Result := Sqrt(Sqr(A[0] - B[0]) + Sqr(A[1] - B[1]) + Sqr(A[2] - B[2]));
end;

{ ---------------- TAIVisionImage ---------------- }

constructor TAIVisionImage.Create(AWidth, AHeight: Integer);
begin
  inherited Create;
  SetSize(AWidth, AHeight);
end;

procedure TAIVisionImage.SetSize(AWidth, AHeight: Integer);
begin
  if (AWidth < 0) or (AHeight < 0) or (AWidth > 16384) or (AHeight > 16384) then
    raise Exception.Create('Tamanho de imagem invalido');
  FWidth := AWidth; FHeight := AHeight;
  SetLength(Data, AWidth * AHeight * 3);
end;

procedure TAIVisionImage.Assign(ASource: TAIVisionImage);
begin
  FWidth := ASource.FWidth; FHeight := ASource.FHeight;
  Data := Copy(ASource.Data);
end;

procedure TAIVisionImage.LoadFromFPImage(AImage: TFPCustomImage);
var X, Y: Integer; C: TFPColor;
begin
  SetSize(AImage.Width, AImage.Height);
  for Y := 0 to FHeight - 1 do
    for X := 0 to FWidth - 1 do
    begin
      C := AImage.Colors[X, Y];
      SetPixel(X, Y, C.Red shr 8, C.Green shr 8, C.Blue shr 8);
    end;
end;

procedure TAIVisionImage.SetPixel(X, Y: Integer; R, G, B: Byte);
var P: Integer;
begin
  P := (Y * FWidth + X) * 3;
  Data[P] := R; Data[P + 1] := G; Data[P + 2] := B;
end;

{ ---------------- TAIObjectCatalog ---------------- }

function TAIObjectCatalog.GetItem(I: Integer): TAIObjectTemplate;
begin
  if (I < 0) or (I > High(FItems)) then raise Exception.Create('Objeto nao cadastrado');
  Result := FItems[I];
end;

procedure TAIObjectCatalog.Clear;
begin
  SetLength(FItems, 0);
end;

function TAIObjectCatalog.Count: Integer;
begin
  Result := Length(FItems);
end;

function TAIObjectCatalog.IndexOf(const AName: string): Integer;
begin
  for Result := 0 to High(FItems) do if SameText(FItems[Result].Name, AName) then Exit;
  Result := -1;
end;

procedure TAIObjectCatalog.Teach(const AName: string; const AObject: TAIDetectedObject);
var I: Integer;
begin
  if Trim(AName) = '' then raise Exception.Create('De um nome ao objeto');
  if AObject.Doubtful then raise Exception.Create('Objeto duvidoso: ' + AObject.Reason);
  if (AObject.Width <= 0) or (AObject.Length <= 0) then raise Exception.Create('Objeto sem medida');
  I := IndexOf(Trim(AName));
  if I < 0 then begin I := Length(FItems); SetLength(FItems, I + 1); end;
  FItems[I].Name := Trim(AName);
  FItems[I].Width := AObject.Width; FItems[I].Length := AObject.Length; FItems[I].Height := AObject.Height;
  FItems[I].Fill := AObject.Fill; FItems[I].Solidity := AObject.Solidity;
  FItems[I].Color := AObject.Color;
end;

procedure TAIObjectCatalog.Delete(const AName: string);
var I: Integer;
begin
  I := IndexOf(AName);
  if I < 0 then raise Exception.Create('Objeto nao cadastrado: ' + AName);
  System.Delete(FItems, I, 1);
end;

function TAIObjectCatalog.Similarity(const AObject: TAIDetectedObject; AIndex: Integer): Double;
var T: TAIObjectTemplate; D: Double;

  { 25% de diferenca, com folga de 3 mm para objetos pequenos }
  procedure Size(A, B: Double);
  begin
    D := Max(D, Abs(A - B) / Max(3, B * 0.25));
  end;

begin
  T := GetItem(AIndex);
  D := ColorDistance(AObject.Color, T.Color) / 90;
  Size(AObject.Width, T.Width);
  Size(AObject.Length, T.Length);
  if (AObject.Height > 0) and (T.Height > 0) then
    D := Max(D, Abs(AObject.Height - T.Height) / Max(10, T.Height * 0.35));
  D := Max(D, Abs(AObject.Fill - T.Fill) / 0.2);
  D := Max(D, Abs(AObject.Solidity - T.Solidity) / 0.15);
  Result := EnsureRange(1 - D, 0, 1);
end;

function TAIObjectCatalog.ToJSON: string;
var O, P: TJSONObject; A: TJSONArray; I: Integer;
begin
  O := TJSONObject.Create;
  try
    O.Add('format', AI_OBJCATALOG_FORMAT);
    O.Add('schema_version', AI_OBJCATALOG_VERSION);
    O.Add('units', 'mm');
    A := TJSONArray.Create;
    O.Add('objects', A);
    for I := 0 to High(FItems) do
    begin
      P := TJSONObject.Create;
      A.Add(P);
      P.Add('name', FItems[I].Name);
      P.Add('width', FItems[I].Width); P.Add('length', FItems[I].Length); P.Add('height', FItems[I].Height);
      P.Add('fill', FItems[I].Fill); P.Add('solidity', FItems[I].Solidity);
      P.Add('color', TJSONArray.Create([FItems[I].Color[0], FItems[I].Color[1], FItems[I].Color[2]]));
    end;
    Result := O.FormatJSON;
  finally O.Free; end;
end;

function TAIObjectCatalog.LoadFromJSON(const AJSON: string; out AError: string): Boolean;
var D: TJSONData; O: TJSONObject; A: TJSONArray; C: TJSONArray; L: array of TAIObjectTemplate; I, J: Integer;
begin
  Result := False; AError := '';
  D := nil; L := nil;
  try
    try
      D := GetJSON(AJSON);
      if not (D is TJSONObject) then raise Exception.Create('nao e um cadastro');
      O := TJSONObject(D);
      if O.Get('format', '') <> AI_OBJCATALOG_FORMAT then raise Exception.Create('formato desconhecido');
      if O.Get('schema_version', 0) <> AI_OBJCATALOG_VERSION then raise Exception.Create('versao nao suportada');
      A := O.Arrays['objects'];
      SetLength(L, A.Count);
      for I := 0 to A.Count - 1 do
        with A.Objects[I] do
        begin
          L[I].Name := Trim(Strings['name']);
          L[I].Width := Floats['width']; L[I].Length := Floats['length']; L[I].Height := Get('height', 0.0);
          L[I].Fill := Floats['fill']; L[I].Solidity := Floats['solidity'];
          C := Arrays['color'];
          for J := 0 to 2 do L[I].Color[J] := C.Floats[J];
          if (L[I].Name = '') or not (L[I].Width > 0) or not (L[I].Length > 0) then
            raise Exception.CreateFmt('objeto %d incompleto', [I + 1]);
          for J := 0 to I - 1 do
            if SameText(L[J].Name, L[I].Name) then raise Exception.Create('nome repetido: ' + L[I].Name);
        end;
      SetLength(FItems, System.Length(L));
      for I := 0 to High(L) do FItems[I] := L[I];
      Result := True;
    except
      on E: Exception do AError := 'Cadastro invalido: ' + E.Message;
    end;
  finally D.Free; end;
end;

procedure TAIObjectCatalog.SaveToFile(const AFileName: string);
var S: TStringList;
begin
  S := TStringList.Create;
  try S.Text := ToJSON; S.SaveToFile(AFileName); finally S.Free; end;
end;

function TAIObjectCatalog.LoadFromFile(const AFileName: string; out AError: string): Boolean;
var S: TStringList;
begin
  AError := '';
  S := TStringList.Create;
  try
    try S.LoadFromFile(AFileName);
    except on E: Exception do begin AError := E.Message; Exit(False); end; end;
    Result := LoadFromJSON(S.Text, AError);
  finally S.Free; end;
end;

{ ---------------- TAIObjectDetector ---------------- }

constructor TAIObjectDetector.Create;
begin
  inherited Create;
  Threshold := 25;
  ShadowMin := 0.7;
  MinAreaMm2 := 50;
  MinHeightMm := 10;
  MinGapMm := 4;
  MinSolidity := 0.88;
  MaxCoverage := 0.6;
  MinSimilarity := 0.4;
end;

destructor TAIObjectDetector.Destroy;
begin
  FEmpty.Free;
  inherited Destroy;
end;

procedure TAIObjectDetector.SetEmptyTable(AImage: TAIVisionImage; const ADepth: TAIDepthMap);
begin
  if (AImage = nil) or (AImage.Width = 0) or (AImage.Height = 0) then raise Exception.Create('Foto da mesa vazia invalida');
  if (ADepth <> nil) and (Length(ADepth) <> AImage.Width * AImage.Height) then
    raise Exception.Create('A medida de distancia tem outro tamanho');
  if FEmpty = nil then FEmpty := TAIVisionImage.Create(0, 0);
  FEmpty.Assign(AImage);
  FEmptyDepth := Copy(ADepth);
end;

procedure TAIObjectDetector.SetCamera(AX, AY, AZ: Double);
begin
  if not (AZ > 0) or IsInfinite(AZ) or IsNan(AX) or IsInfinite(AX) or IsNan(AY) or IsInfinite(AY) then
    raise Exception.Create('Posicao da camera invalida');
  FCamX := AX; FCamY := AY; FCamZ := AZ; FHasCamera := True;
end;

procedure TAIObjectDetector.ClearCamera;
begin
  FHasCamera := False;
end;

function TAIObjectDetector.HasEmptyTable: Boolean;
begin
  Result := FEmpty <> nil;
end;

function TAIObjectDetector.Detect(AImage: TAIVisionImage; const ADepth: TAIDepthMap; ACal: TAITableCalibration;
  const AArea: TAIPolygon2D; AHeightMm: Double; ACatalog: TAIObjectCatalog;
  out AObjects: TAIDetectedObjects; out AError: string): Boolean;
var
  W, H, X0, Y0, X1, Y1, AreaPx: Integer;
  Inside, Mask, Tmp: array of Boolean;
  Seen: array of Boolean;
  Diff: array of Single;
  Hgt: array of Single;
  Gain: TAIColorRGB;
  AreaPoly: TAIPolygon2D;
  UseDepth: Boolean;

  procedure Doubt(var O: TAIDetectedObject; const S: string);
  begin
    O.Doubtful := True;
    if Pos(S, O.Reason) = 0 then
      if O.Reason = '' then O.Reason := S else O.Reason := O.Reason + '; ' + S;
  end;

  { ganho de luz por canal: a razao quadro/mesa vazia mais frequente na area }
  function FindGain(C: Integer; out G: Double): Boolean;
  const BINS = 140; STEP = 0.02;
  var N: array[-2..BINS + 1] of Integer; I, X, Y, P, B, Best, Cnt, V: Integer; L, S: Double;
  begin
    Result := False; G := 1;
    FillChar(N, SizeOf(N), 0);
    for Y := Y0 to Y1 do
      for X := X0 to X1 do
      begin
        I := Y * W + X;
        if not Inside[I] then Continue;
        P := I * 3 + C;
        { escuro demais nao mede; estourado nao diz quanto mudou }
        if (FEmpty.Data[P] < 16) or (FEmpty.Data[P] > 250) or (AImage.Data[P] < 4) or (AImage.Data[P] > 250) then Continue;
        B := Round(Ln(AImage.Data[P] / FEmpty.Data[P]) / STEP) + BINS div 2;
        if (B >= 0) and (B < BINS) then Inc(N[B]);
      end;
    Best := -1; Cnt := 0;
    for B := 0 to BINS - 1 do
    begin
      V := N[B - 2] + N[B - 1] + N[B] + N[B + 1] + N[B + 2];
      if V > Cnt then begin Cnt := V; Best := B; end;
    end;
    { canal sem informacao: mesa preta ou estourada; compara sem compensar }
    if Cnt < Max(20, AreaPx div 50) then Exit(True);
    L := 0; S := 0;
    for B := Best - 2 to Best + 2 do begin L := L + N[B] * (B - BINS div 2) * STEP; S := S + N[B]; end;
    G := Exp(L / S);
    Result := (G > 0.5) and (G < 2);
  end;

  procedure BuildMask;
  var X, Y, I, P, C, K: Integer; B, V: array[0..2] of Double; D, S, SB, Ratio, Res, DZ: Double;
  begin
    for Y := Y0 to Y1 do
      for X := X0 to X1 do
      begin
        I := Y * W + X;
        if not Inside[I] then Continue;
        P := I * 3;
        D := 0; S := 0; SB := 0;
        for C := 0 to 2 do
        begin
          B[C] := Min(255, FEmpty.Data[P + C] * Gain[C]);
          V[C] := AImage.Data[P + C];
          D := Max(D, Abs(V[C] - B[C]));
          S := S + V[C] * B[C]; SB := SB + B[C] * B[C];
        end;
        Mask[I] := D > Threshold;
        if Mask[I] and (SB > 0) then
        begin
          { sombra: a mesma cor da mesa, um pouco mais escura }
          Ratio := S / SB; Res := 0;
          for C := 0 to 2 do Res := Max(Res, Abs(V[C] - Ratio * B[C]));
          if (Ratio >= ShadowMin) and (Ratio < 1) and (Res < Threshold / 2) then Mask[I] := False;
        end;
        Diff[I] := D;
        if UseDepth then
          if (ADepth[I] > 0) and (FEmptyDepth[I] > 0) then
          begin
            if FHasCamera then DZ := FCamZ * (1 - ADepth[I] / FEmptyDepth[I])
            else DZ := Integer(FEmptyDepth[I]) - ADepth[I];
            Hgt[I] := DZ;
            if DZ >= MinHeightMm then
            begin
              Mask[I] := True;
              Diff[I] := Max(D, 2 * Threshold);
            end;
          end;
      end;
    { tira ruido e fecha falhas: maioria na vizinhanca 3 x 3 }
    for K := 1 to 2 do
    begin
      Tmp := Copy(Mask);
      for Y := Max(1, Y0) to Min(H - 2, Y1) do
        for X := Max(1, X0) to Min(W - 2, X1) do
        begin
          I := Y * W + X;
          if not Inside[I] then Continue;
          C := Ord(Tmp[I - W - 1]) + Ord(Tmp[I - W]) + Ord(Tmp[I - W + 1]) + Ord(Tmp[I - 1]) + Ord(Tmp[I]) +
            Ord(Tmp[I + 1]) + Ord(Tmp[I + W - 1]) + Ord(Tmp[I + W]) + Ord(Tmp[I + W + 1]);
          { na borda da area so ha metade dos vizinhos: nao apaga }
          if C >= 5 then Mask[I] := True
          else if (C <= 3) and Inside[I - 1] and Inside[I + 1] and Inside[I - W] and Inside[I + W] then Mask[I] := False;
        end;
    end;
  end;

  { mede um componente; False se pequeno demais }
  function Measure(const Px: array of Integer; N: Integer; out O: TAIDetectedObject): Boolean;
  var
    I, P, C, U, V, HC, RowMin, RowMax, Row, K: Integer; Pts: TAIPolygon2D; Hts: array of Single;
    AX, AY, BX, BY, CX, CY, Wt, SW, SX, SY, SD, F, Lx, Ly, T, Per, HullPx, DX, DY: Double;
    Half: array[0..1, 0..1, 0..2] of Double; HN: array[0..1, 0..1] of Integer;
    Left, Right, Top, Bottom: array of Integer; Cut: Boolean;

    procedure SortH(L, R: Integer);
    var A, B: Integer; M, Q: Single;
    begin
      A := L; B := R; M := Hts[(L + R) div 2];
      repeat
        while Hts[A] < M do Inc(A);
        while Hts[B] > M do Dec(B);
        if A <= B then begin Q := Hts[A]; Hts[A] := Hts[B]; Hts[B] := Q; Inc(A); Dec(B); end;
      until A > B;
      if L < B then SortH(L, B);
      if A < R then SortH(A, R);
    end;

  begin
    Result := False;
    O := Default(TAIDetectedObject);
    SW := 0; SX := 0; SY := 0; SD := 0; HC := 0; Cut := False;
    RowMin := H; RowMax := -1;
    SetLength(Left, H); SetLength(Right, H);
    for I := 0 to H - 1 do begin Left[I] := W; Right[I] := -1; end;
    SetLength(Top, W); SetLength(Bottom, W);
    for I := 0 to W - 1 do begin Top[I] := H; Bottom[I] := -1; end;
    SetLength(Hts, N);
    for I := 0 to N - 1 do
    begin
      P := Px[I]; U := P mod W; V := P div W;
      RowMin := Min(RowMin, V); RowMax := Max(RowMax, V);
      Left[V] := Min(Left[V], U); Right[V] := Max(Right[V], U);
      Top[U] := Min(Top[U], V); Bottom[U] := Max(Bottom[U], V);
      { area da mesa coberta por este pixel }
      if not (ACal.PixelToTable(U, V, AX, AY) and ACal.PixelToTable(U + 1, V, BX, BY) and
        ACal.PixelToTable(U, V + 1, CX, CY)) then Exit;
      Wt := Abs((BX - AX) * (CY - AY) - (CX - AX) * (BY - AY));
      SW := SW + Wt; SX := SX + Wt * AX; SY := SY + Wt * AY;
      SD := SD + Diff[P];
      for C := 0 to 2 do O.Color[C] := O.Color[C] + AImage.Data[P * 3 + C] / Gain[C];
      if (U = 0) or (V = 0) or (U = W - 1) or (V = H - 1) then Cut := True
      else if not (Inside[P - 1] and Inside[P + 1] and Inside[P - W] and Inside[P + W]) then Cut := True;
      if UseDepth and (Hgt[P] >= MinHeightMm) then begin Hts[HC] := Hgt[P]; Inc(HC); end;
    end;
    if SW < MinAreaMm2 then Exit;
    for C := 0 to 2 do O.Color[C] := Min(255, O.Color[C] / N);
    { altura do topo: valor alto, sem o ruido dos maximos }
    O.Height := Max(0, AHeightMm);
    if HC > N div 4 then
    begin
      SortH(0, HC - 1);
      O.Height := Hts[Min(HC - 1, (HC * 8) div 10)];
    end;

    { contorno pelo meio dos lados dos pixels das pontas; pelos cantos, um objeto
      girado sairia ate 1,4 pixel maior }
    SetLength(Pts, 0); K := 0;
    SetLength(Pts, 2 * (RowMax - RowMin + 1 + W));
    for Row := RowMin to RowMax do
    begin
      if Right[Row] < 0 then Continue;
      Pts[K] := Pt2D(Left[Row] - 0.5, Row); Pts[K + 1] := Pt2D(Right[Row] + 0.5, Row);
      Inc(K, 2);
    end;
    for U := 0 to W - 1 do
    begin
      if Bottom[U] < 0 then Continue;
      Pts[K] := Pt2D(U, Top[U] - 0.5); Pts[K + 1] := Pt2D(U, Bottom[U] + 0.5);
      Inc(K, 2);
    end;
    SetLength(Pts, K);
    O.ContourPx := ConvexHull(Pts);
    HullPx := PolyArea(O.ContourPx); Per := 0;
    for I := 0 to High(O.ContourPx) do
    begin
      DX := Abs(O.ContourPx[I].X - O.ContourPx[(I + 1) mod Length(O.ContourPx)].X);
      DY := Abs(O.ContourPx[I].Y - O.ContourPx[(I + 1) mod Length(O.ContourPx)].Y);
      { lado inclinado passa por fora dos pixels }
      Per := Per + Min(DX, DY);
    end;
    O.Solidity := Min(1, N / Max(1, HullPx - 0.25 * Per));

    { o topo de um objeto alto aparece afastado da camera: traz de volta }
    F := 1;
    if FHasCamera and (O.Height > 0) then
    begin
      if O.Height >= FCamZ * 0.8 then Exit;
      F := 1 - O.Height / FCamZ;
    end;
    SetLength(O.ContourMm, Length(O.ContourPx));
    for I := 0 to High(O.ContourPx) do
    begin
      if not ACal.PixelToTable(O.ContourPx[I].X, O.ContourPx[I].Y, AX, AY) then Exit;
      O.ContourMm[I] := Pt2D(FCamX * (1 - F) + AX * F, FCamY * (1 - F) + AY * F);
    end;
    O.X := FCamX * (1 - F) + SX / SW * F;
    O.Y := FCamY * (1 - F) + SY / SW * F;
    O.AreaMm2 := SW * F * F;
    MinRect(O.ContourMm, O.Length, O.Width, O.Angle);
    if (O.Width <= 0) or (O.Length <= 0) then Exit;
    O.Fill := Min(1, O.AreaMm2 / (O.Length * O.Width));
    if O.Length < O.Width * 1.05 then
    begin
      { disco nao tem direcao; quadrado repete a cada 90 graus }
      if Abs(O.Fill - Pi / 4) < 0.06 then O.Angle := 0
      else
      begin
        while O.Angle > 45 do O.Angle := O.Angle - 90;
        while O.Angle <= -45 do O.Angle := O.Angle + 90;
      end;
    end;
    if Cut then Doubt(O, 'cortado pela borda da area');
    if O.Solidity < MinSolidity then Doubt(O, 'forma irregular, pode ser mais de um objeto');

    { cores diferentes nas duas metades, ao longo de cada lado }
    FillChar(Half, SizeOf(Half), 0); FillChar(HN, SizeOf(HN), 0);
    SinCos(DegToRad(O.Angle), Ly, Lx);
    AX := SX / SW; AY := SY / SW;
    for I := 0 to N - 1 do
    begin
      P := Px[I];
      ACal.PixelToTable(P mod W, P div W, BX, BY);
      for K := 0 to 1 do
      begin
        if K = 0 then T := (BX - AX) * Lx + (BY - AY) * Ly else T := (BY - AY) * Lx - (BX - AX) * Ly;
        HC := Ord(T > 0);
        Inc(HN[K, HC]);
        for C := 0 to 2 do Half[K, HC, C] := Half[K, HC, C] + AImage.Data[P * 3 + C] / Gain[C];
      end;
    end;
    for K := 0 to 1 do
      if (HN[K, 0] > 0) and (HN[K, 1] > 0) then
      begin
        T := 0;
        for C := 0 to 2 do T := T + Sqr(Half[K, 0, C] / HN[K, 0] - Half[K, 1, C] / HN[K, 1]);
        if Sqrt(T) > TWO_COLOR then Doubt(O, 'duas cores, pode ser mais de um objeto');
      end;
    O.Confidence := 100 * EnsureRange(SD / N / (2 * Threshold), 0, 1);
    Result := True;
  end;

  procedure Recognize(var O: TAIDetectedObject);
  var I, B1: Integer; S, S1, S2: Double;
  begin
    if ACatalog = nil then Exit;
    B1 := -1; S1 := 0; S2 := 0;
    for I := 0 to ACatalog.Count - 1 do
    begin
      S := ACatalog.Similarity(O, I);
      if S > S1 then begin S2 := S1; S1 := S; B1 := I; end
      else if S > S2 then S2 := S;
    end;
    if (B1 < 0) or (S1 < MinSimilarity) then Exit;
    if S1 - S2 < AMBIGUOUS then
    begin
      Doubt(O, 'parecido com mais de um objeto ensinado');
      Exit;
    end;
    O.Name := ACatalog[B1].Name;
    O.Confidence := 100 * S1;
  end;

var
  I, J, P, Q, X, Y, DX, DY, N, SP, Changed: Integer; U, V: Double;
  Stack, Comp: array of Integer; O: TAIDetectedObject; LMinX, LMaxX, LMinY, LMaxY: Double;
begin
  Result := False; AError := ''; AObjects := nil;
  if (AImage = nil) or (AImage.Width = 0) or (AImage.Height = 0) then begin AError := 'Sem imagem'; Exit; end;
  if not HasEmptyTable then begin AError := 'Falta a foto da mesa vazia'; Exit; end;
  W := AImage.Width; H := AImage.Height;
  if (FEmpty.Width <> W) or (FEmpty.Height <> H) then
  begin AError := 'A foto da mesa vazia tem outro tamanho: tire outra'; Exit; end;
  if (ACal = nil) or not ACal.Valid then begin AError := 'A camera nao esta calibrada'; Exit; end;
  if not ACal.MatchesImage(W, H) then
  begin AError := 'A imagem tem outro tamanho: calibre de novo'; Exit; end;
  if IsNan(AHeightMm) or IsInfinite(AHeightMm) then begin AError := 'Altura invalida'; Exit; end;
  if (ADepth <> nil) and (Length(ADepth) <> W * H) then
  begin AError := 'A medida de distancia tem outro tamanho'; Exit; end;
  UseDepth := (ADepth <> nil) and (FEmptyDepth <> nil);
  if not ValidPolygon(AArea, AError) then Exit;

  SetLength(AreaPoly, Length(AArea));
  LMinX := Infinity; LMaxX := NegInfinity; LMinY := Infinity; LMaxY := NegInfinity;
  for I := 0 to High(AArea) do
  begin
    if not ACal.TableToPixel(AArea[I].X, AArea[I].Y, U, V) or
      (U < -1) or (V < -1) or (U > W) or (V > H) then
    begin
      AError := 'A camera nao enxerga a area inteira';
      Exit;
    end;
    AreaPoly[I] := Pt2D(U, V);
    LMinX := Min(LMinX, U); LMaxX := Max(LMaxX, U); LMinY := Min(LMinY, V); LMaxY := Max(LMaxY, V);
  end;
  X0 := EnsureRange(Floor(LMinX), 0, W - 1); X1 := EnsureRange(Ceil(LMaxX), 0, W - 1);
  Y0 := EnsureRange(Floor(LMinY), 0, H - 1); Y1 := EnsureRange(Ceil(LMaxY), 0, H - 1);
  SetLength(Inside, W * H); SetLength(Mask, W * H); SetLength(Diff, W * H); SetLength(Hgt, W * H);
  SetLength(Seen, W * H);
  FillChar(Inside[0], W * H * SizeOf(Boolean), 0); FillChar(Mask[0], W * H * SizeOf(Boolean), 0);
  FillChar(Seen[0], W * H * SizeOf(Boolean), 0);
  FillChar(Diff[0], W * H * SizeOf(Single), 0); FillChar(Hgt[0], W * H * SizeOf(Single), 0);
  AreaPx := 0;
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      if PointInPolygon(AreaPoly, X, Y) then begin Inside[Y * W + X] := True; Inc(AreaPx); end;
  if AreaPx < 100 then begin AError := 'A area e pequena demais na imagem'; Exit; end;

  for I := 0 to 2 do
    if not FindGain(I, Gain[I]) then
    begin
      AError := 'A luz mudou demais: tire outra foto da mesa vazia';
      Exit;
    end;
  BuildMask;
  Changed := 0;
  for I := 0 to High(Mask) do if Mask[I] then Inc(Changed);
  if Changed > MaxCoverage * AreaPx then
  begin
    AError := 'Quase toda a area mudou: confira a posicao da camera e tire outra foto da mesa vazia';
    Exit;
  end;

  SetLength(Stack, W * H); SetLength(Comp, W * H);
  for I := 0 to High(Mask) do
    if Mask[I] and not Seen[I] then
    begin
      N := 0; SP := 1; Stack[0] := I; Seen[I] := True;
      while SP > 0 do
      begin
        Dec(SP); P := Stack[SP];
        Comp[N] := P; Inc(N);
        X := P mod W; Y := P div W;
        for DY := -1 to 1 do
          for DX := -1 to 1 do
            if (X + DX >= 0) and (X + DX < W) and (Y + DY >= 0) and (Y + DY < H) then
            begin
              Q := P + DY * W + DX;
              if Mask[Q] and not Seen[Q] then begin Seen[Q] := True; Stack[SP] := Q; Inc(SP); end;
            end;
      end;
      if Measure(Comp, N, O) then
      begin
        SetLength(AObjects, Length(AObjects) + 1);
        AObjects[High(AObjects)] := O;
      end;
    end;

  for I := 0 to High(AObjects) do
    for J := I + 1 to High(AObjects) do
      if PolyDistance(AObjects[I].ContourMm, AObjects[J].ContourMm) < MinGapMm then
      begin
        Doubt(AObjects[I], 'encostado em outro objeto');
        Doubt(AObjects[J], 'encostado em outro objeto');
      end;
  for I := 0 to High(AObjects) do
  begin
    Recognize(AObjects[I]);
    if AObjects[I].Doubtful then AObjects[I].Confidence := AObjects[I].Confidence / 2;
  end;
  { do mais confiavel para o menos }
  for I := 1 to High(AObjects) do
  begin
    O := AObjects[I]; J := I - 1;
    while (J >= 0) and (AObjects[J].Confidence < O.Confidence) do begin AObjects[J + 1] := AObjects[J]; Dec(J); end;
    AObjects[J + 1] := O;
  end;
  for I := 0 to High(AObjects) do AObjects[I].Id := I + 1;
  Result := True;
end;

end.
