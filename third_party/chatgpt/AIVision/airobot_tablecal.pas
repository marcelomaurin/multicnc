unit airobot_tablecal;
{ Calibracao da camera com a mesa (tarefa C3 do MultiArm).

  Com 4 ou mais pontos marcados na imagem (pixel) e medidos na mesa (mm, na
  base do robo), calcula a transformacao de perspectiva (homografia) entre a
  imagem e o plano da mesa, nos dois sentidos.

  - Vale so para o plano da mesa: o topo de um objeto alto aparece deslocado
    na imagem, tanto mais quanto mais inclinada a camera.
  - Nao corrige a distorcao da lente; ela aparece no erro dos pontos.
  - Com exatamente 4 pontos o erro e sempre zero, mesmo que um ponto tenha
    sido medido errado: use 6 ou mais e confira Redundant antes de confiar.

  So FCL, sem interface. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, fpjson, jsonparser;

const
  AI_TABLECAL_FORMAT = 'CHATGPT.TableCalibration';
  AI_TABLECAL_VERSION = 1;
  AI_TABLECAL_MAX_POINTS = 64;

type
  TAICalPoint = record
    U, V: Double;    // pixel (centro do pixel = numero inteiro)
    X, Y: Double;    // mm na base do robo
    Error: Double;   // mm, depois de Solve
  end;
  TAIHomography = array[0..2, 0..2] of Double;

  TAITableCalibration = class
  private
    FPoints: array of TAICalPoint;
    FToTable, FToPixel: TAIHomography;
    FValid: Boolean;
    FSign: Double;
    FMeanError, FMaxError: Double;
    FImageWidth, FImageHeight: Integer;
    function GetPoint(I: Integer): TAICalPoint;
  public
    CameraName: string;
    procedure Clear;
    procedure Assign(ASource: TAITableCalibration);
    procedure AddPoint(AU, AV, AX, AY: Double);
    procedure DeletePoint(AIndex: Integer);
    function PointCount: Integer;
    { calcula com os pontos atuais; False com o motivo }
    function Solve(AImageWidth, AImageHeight: Integer; out AError: string): Boolean;
    { False se nao calibrado ou se o pixel fica alem do horizonte da mesa }
    function PixelToTable(AU, AV: Double; out AX, AY: Double): Boolean;
    function TableToPixel(AX, AY: Double; out AU, AV: Double): Boolean;
    { a calibracao so vale para imagens do mesmo tamanho }
    function MatchesImage(AWidth, AHeight: Integer): Boolean;
    { ha pontos a mais, que permitem conferir a medicao }
    function Redundant: Boolean;
    function ToJSON: string;
    { recalcula a partir dos pontos; arquivo invalido nao muda a calibracao atual }
    function LoadFromJSON(const AJSON: string; out AError: string): Boolean;
    procedure SaveToFile(const AFileName: string);
    function LoadFromFile(const AFileName: string; out AError: string): Boolean;
    property Points[I: Integer]: TAICalPoint read GetPoint; default;
    property Valid: Boolean read FValid;
    property MeanError: Double read FMeanError;
    property MaxError: Double read FMaxError;
    property ImageWidth: Integer read FImageWidth;
    property ImageHeight: Integer read FImageHeight;
  end;

implementation

const
  { triangulo formado por 3 pontos normalizados: abaixo disso estao alinhados }
  MIN_TRIANGLE = 0.02;

type
  TNorm = record CX, CY, S: Double; end;
  TPair = record A, B: Double; end;
  TPairs = array of TPair;

function Finite(V: Double): Boolean;
begin
  Result := not IsNan(V) and not IsInfinite(V);
end;

function Mul(const A, B: TAIHomography): TAIHomography;
var I, J, K: Integer;
begin
  for I := 0 to 2 do
    for J := 0 to 2 do
    begin
      Result[I, J] := 0;
      for K := 0 to 2 do Result[I, J] := Result[I, J] + A[I, K] * B[K, J];
    end;
end;

function Invert(const M: TAIHomography; out R: TAIHomography): Boolean;
var D: Double; I, J: Integer;
begin
  D := M[0,0] * (M[1,1] * M[2,2] - M[1,2] * M[2,1]) - M[0,1] * (M[1,0] * M[2,2] - M[1,2] * M[2,0]) +
    M[0,2] * (M[1,0] * M[2,1] - M[1,1] * M[2,0]);
  Result := Finite(D) and (Abs(D) > 1e-14);
  if not Result then Exit;
  R[0,0] := M[1,1] * M[2,2] - M[1,2] * M[2,1];
  R[0,1] := M[0,2] * M[2,1] - M[0,1] * M[2,2];
  R[0,2] := M[0,1] * M[1,2] - M[0,2] * M[1,1];
  R[1,0] := M[1,2] * M[2,0] - M[1,0] * M[2,2];
  R[1,1] := M[0,0] * M[2,2] - M[0,2] * M[2,0];
  R[1,2] := M[0,2] * M[1,0] - M[0,0] * M[1,2];
  R[2,0] := M[1,0] * M[2,1] - M[1,1] * M[2,0];
  R[2,1] := M[0,1] * M[2,0] - M[0,0] * M[2,1];
  R[2,2] := M[0,0] * M[1,1] - M[0,1] * M[1,0];
  for I := 0 to 2 do for J := 0 to 2 do R[I, J] := R[I, J] / D;
end;

{ centraliza e leva a distancia media quadratica a raiz de 2 }
function Normalize(var P: TPairs; out N: TNorm): Boolean;
var I: Integer; D: Double;
begin
  N.CX := 0; N.CY := 0; D := 0;
  for I := 0 to High(P) do begin N.CX := N.CX + P[I].A; N.CY := N.CY + P[I].B; end;
  N.CX := N.CX / Length(P); N.CY := N.CY / Length(P);
  for I := 0 to High(P) do D := D + Sqr(P[I].A - N.CX) + Sqr(P[I].B - N.CY);
  D := Sqrt(D / Length(P));
  Result := D > 1e-6;
  if not Result then Exit;
  N.S := Sqrt(2) / D;
  for I := 0 to High(P) do
  begin
    P[I].A := (P[I].A - N.CX) * N.S;
    P[I].B := (P[I].B - N.CY) * N.S;
  end;
end;

{ ha 4 pontos sem 3 alinhados? (condicao para a homografia ser unica) }
function GeneralPosition(const P: TPairs): Boolean;

  function Tri(I, J, K: Integer): Boolean;
  begin
    Result := Abs((P[J].A - P[I].A) * (P[K].B - P[I].B) - (P[K].A - P[I].A) * (P[J].B - P[I].B)) / 2 > MIN_TRIANGLE;
  end;

var I, J, K, L: Integer;
begin
  Result := True;
  for I := 0 to High(P) do
    for J := I + 1 to High(P) do
      for K := J + 1 to High(P) do
        if Tri(I, J, K) then
          for L := K + 1 to High(P) do
            if Tri(I, J, L) and Tri(I, K, L) and Tri(J, K, L) then Exit;
  Result := False;
end;

type
  TSystem = array[0..7, 0..8] of Double;

function SolveSystem(var M: TSystem; out X: array of Double): Boolean;
var I, J, K, P: Integer; F, T: Double;
begin
  Result := False;
  for I := 0 to 7 do
  begin
    P := I;
    for J := I + 1 to 7 do if Abs(M[J, I]) > Abs(M[P, I]) then P := J;
    if Abs(M[P, I]) < 1e-12 then Exit;
    if P <> I then
      for K := 0 to 8 do begin T := M[I, K]; M[I, K] := M[P, K]; M[P, K] := T; end;
    for J := 0 to 7 do
      if J <> I then
      begin
        F := M[J, I] / M[I, I];
        if F <> 0 then for K := I to 8 do M[J, K] := M[J, K] - F * M[I, K];
      end;
  end;
  for I := 0 to 7 do X[I] := M[I, 8] / M[I, I];
  Result := True;
end;

procedure Apply(const H: TAIHomography; A, B: Double; out X, Y, W: Double);
begin
  X := H[0,0] * A + H[0,1] * B + H[0,2];
  Y := H[1,0] * A + H[1,1] * B + H[1,2];
  W := H[2,0] * A + H[2,1] * B + H[2,2];
end;

{ ---------------- TAITableCalibration ---------------- }

procedure TAITableCalibration.Clear;
begin
  SetLength(FPoints, 0);
  FValid := False;
  FMeanError := 0; FMaxError := 0;
  FImageWidth := 0; FImageHeight := 0;
end;

procedure TAITableCalibration.Assign(ASource: TAITableCalibration);
begin
  FPoints := Copy(ASource.FPoints);
  FToTable := ASource.FToTable; FToPixel := ASource.FToPixel;
  FValid := ASource.FValid; FSign := ASource.FSign;
  FMeanError := ASource.FMeanError; FMaxError := ASource.FMaxError;
  FImageWidth := ASource.FImageWidth; FImageHeight := ASource.FImageHeight;
  CameraName := ASource.CameraName;
end;

function TAITableCalibration.GetPoint(I: Integer): TAICalPoint;
begin
  if (I < 0) or (I > High(FPoints)) then raise Exception.CreateFmt('Ponto %d nao existe', [I + 1]);
  Result := FPoints[I];
end;

procedure TAITableCalibration.AddPoint(AU, AV, AX, AY: Double);
begin
  if Length(FPoints) >= AI_TABLECAL_MAX_POINTS then
    raise Exception.CreateFmt('Limite de %d pontos', [AI_TABLECAL_MAX_POINTS]);
  if not (Finite(AU) and Finite(AV) and Finite(AX) and Finite(AY)) then
    raise Exception.Create('Ponto de calibracao invalido');
  SetLength(FPoints, Length(FPoints) + 1);
  with FPoints[High(FPoints)] do begin U := AU; V := AV; X := AX; Y := AY; Error := 0; end;
  FValid := False;
end;

procedure TAITableCalibration.DeletePoint(AIndex: Integer);
begin
  GetPoint(AIndex);
  System.Delete(FPoints, AIndex, 1);
  FValid := False;
end;

function TAITableCalibration.PointCount: Integer;
begin
  Result := Length(FPoints);
end;

function TAITableCalibration.Redundant: Boolean;
begin
  Result := Length(FPoints) > 4;
end;

function TAITableCalibration.Solve(AImageWidth, AImageHeight: Integer; out AError: string): Boolean;
var
  A, B: TPairs; NA, NB: TNorm; I, J, K, E: Integer; M: TSystem; Row: array[0..1, 0..8] of Double;
  H: array[0..7] of Double; HN, TA, TB, TBi: TAIHomography; X, Y, W, D: Double;
begin
  Result := False; AError := ''; FValid := False;
  if (AImageWidth <= 0) or (AImageHeight <= 0) then begin AError := 'Tamanho de imagem invalido'; Exit; end;
  if Length(FPoints) < 4 then begin AError := 'Marque pelo menos 4 pontos'; Exit; end;
  SetLength(A, Length(FPoints)); SetLength(B, Length(FPoints));
  for I := 0 to High(FPoints) do
  begin
    with FPoints[I] do
      if (U < -0.5) or (V < -0.5) or (U > AImageWidth - 0.5) or (V > AImageHeight - 0.5) then
      begin
        AError := Format('Ponto %d fora da imagem', [I + 1]);
        Exit;
      end;
    A[I].A := FPoints[I].U; A[I].B := FPoints[I].V;
    B[I].A := FPoints[I].X; B[I].B := FPoints[I].Y;
  end;
  if not Normalize(A, NA) or not Normalize(B, NB) or not GeneralPosition(A) or not GeneralPosition(B) then
  begin
    AError := 'Pontos repetidos ou alinhados: use 4 pontos afastados, sem 3 na mesma linha';
    Exit;
  end;

  { minimos quadrados com h33 = 1; a origem normalizada e o centro dos pontos,
    que fica sempre na frente da camera }
  FillChar(M, SizeOf(M), 0);
  for I := 0 to High(A) do
  begin
    FillChar(Row, SizeOf(Row), 0);
    Row[0,0] := A[I].A; Row[0,1] := A[I].B; Row[0,2] := 1;
    Row[0,6] := -B[I].A * A[I].A; Row[0,7] := -B[I].A * A[I].B; Row[0,8] := B[I].A;
    Row[1,3] := A[I].A; Row[1,4] := A[I].B; Row[1,5] := 1;
    Row[1,6] := -B[I].B * A[I].A; Row[1,7] := -B[I].B * A[I].B; Row[1,8] := B[I].B;
    for E := 0 to 1 do
      for J := 0 to 7 do
        for K := 0 to 8 do M[J, K] := M[J, K] + Row[E, J] * Row[E, K];
  end;
  if not SolveSystem(M, H) then begin AError := 'Pontos trocados ou mal distribuidos: confira a medida de cada ponto'; Exit; end;
  for I := 0 to 7 do HN[I div 3, I mod 3] := H[I];
  HN[2, 2] := 1;

  FillChar(TA, SizeOf(TA), 0); FillChar(TB, SizeOf(TB), 0);
  TA[0,0] := NA.S; TA[1,1] := NA.S; TA[0,2] := -NA.S * NA.CX; TA[1,2] := -NA.S * NA.CY; TA[2,2] := 1;
  TB[0,0] := NB.S; TB[1,1] := NB.S; TB[0,2] := -NB.S * NB.CX; TB[1,2] := -NB.S * NB.CY; TB[2,2] := 1;
  if not Invert(TB, TBi) then begin AError := 'Medidas da mesa invalidas'; Exit; end;
  FToTable := Mul(TBi, Mul(HN, TA));
  if not Invert(FToTable, FToPixel) then begin AError := 'Pontos trocados ou mal distribuidos: confira a medida de cada ponto'; Exit; end;

  FMeanError := 0; FMaxError := 0; FSign := 0;
  for I := 0 to High(FPoints) do
  begin
    Apply(FToTable, FPoints[I].U, FPoints[I].V, X, Y, W);
    if (Abs(W) < 1e-12) or ((FSign <> 0) and (Sign(W) <> FSign)) then
    begin
      AError := 'Pontos trocados ou mal distribuidos: confira a medida de cada ponto';
      Exit;
    end;
    FSign := Sign(W);
    D := Sqrt(Sqr(X / W - FPoints[I].X) + Sqr(Y / W - FPoints[I].Y));
    FPoints[I].Error := D;
    FMeanError := FMeanError + D;
    FMaxError := Max(FMaxError, D);
  end;
  FMeanError := FMeanError / Length(FPoints);
  FImageWidth := AImageWidth; FImageHeight := AImageHeight;
  FValid := True;
  Result := True;
end;

function TAITableCalibration.PixelToTable(AU, AV: Double; out AX, AY: Double): Boolean;
var W: Double;
begin
  AX := 0; AY := 0;
  if not FValid or not Finite(AU) or not Finite(AV) then Exit(False);
  Apply(FToTable, AU, AV, AX, AY, W);
  Result := (Abs(W) > 1e-12) and (Sign(W) = FSign);
  if Result then begin AX := AX / W; AY := AY / W; end
  else begin AX := 0; AY := 0; end;
end;

function TAITableCalibration.TableToPixel(AX, AY: Double; out AU, AV: Double): Boolean;
var W, X, Y: Double;
begin
  AU := 0; AV := 0;
  if not FValid or not Finite(AX) or not Finite(AY) then Exit(False);
  Apply(FToPixel, AX, AY, AU, AV, W);
  if Abs(W) < 1e-12 then begin AU := 0; AV := 0; Exit(False); end;
  AU := AU / W; AV := AV / W;
  { ponto atras da camera cairia do outro lado do horizonte }
  Result := PixelToTable(AU, AV, X, Y);
  if not Result then begin AU := 0; AV := 0; end;
end;

function TAITableCalibration.MatchesImage(AWidth, AHeight: Integer): Boolean;
begin
  Result := FValid and (AWidth = FImageWidth) and (AHeight = FImageHeight);
end;

function TAITableCalibration.ToJSON: string;
var O, P: TJSONObject; A: TJSONArray; I: Integer;
begin
  O := TJSONObject.Create;
  try
    O.Add('format', AI_TABLECAL_FORMAT);
    O.Add('schema_version', AI_TABLECAL_VERSION);
    O.Add('units', 'mm');
    O.Add('camera', CameraName);
    O.Add('image_width', FImageWidth);
    O.Add('image_height', FImageHeight);
    A := TJSONArray.Create;
    O.Add('points', A);
    for I := 0 to High(FPoints) do
    begin
      P := TJSONObject.Create;
      A.Add(P);
      P.Add('u', FPoints[I].U); P.Add('v', FPoints[I].V);
      P.Add('x', FPoints[I].X); P.Add('y', FPoints[I].Y);
    end;
    Result := O.FormatJSON;
  finally O.Free; end;
end;

function TAITableCalibration.LoadFromJSON(const AJSON: string; out AError: string): Boolean;
var D: TJSONData; O: TJSONObject; A: TJSONArray; T: TAITableCalibration; I: Integer;
begin
  Result := False; AError := '';
  D := nil;
  T := TAITableCalibration.Create;
  try
    try
      D := GetJSON(AJSON);
      if not (D is TJSONObject) then raise Exception.Create('nao e uma calibracao');
      O := TJSONObject(D);
      if O.Get('format', '') <> AI_TABLECAL_FORMAT then raise Exception.Create('formato desconhecido');
      if O.Get('schema_version', 0) <> AI_TABLECAL_VERSION then raise Exception.Create('versao nao suportada');
      T.CameraName := O.Get('camera', '');
      A := O.Arrays['points'];
      for I := 0 to A.Count - 1 do
        with A.Objects[I] do T.AddPoint(Floats['u'], Floats['v'], Floats['x'], Floats['y']);
      if not T.Solve(O.Integers['image_width'], O.Integers['image_height'], AError) then
        raise Exception.Create(AError);
      Assign(T);
      AError := '';
      Result := True;
    except
      on E: Exception do AError := 'Calibracao invalida: ' + E.Message;
    end;
  finally T.Free; D.Free; end;
end;

procedure TAITableCalibration.SaveToFile(const AFileName: string);
var S: TStringList;
begin
  if not FValid then raise Exception.Create('Calcule a calibracao antes de salvar');
  S := TStringList.Create;
  try S.Text := ToJSON; S.SaveToFile(AFileName); finally S.Free; end;
end;

function TAITableCalibration.LoadFromFile(const AFileName: string; out AError: string): Boolean;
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

end.
