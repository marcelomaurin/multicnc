unit multislicer_resin;

{ MultiSlicer - fatiamento para impressora de resina (MSLA).

  Cada camada vira uma imagem do tamanho da tela LCD (ResX x ResY pixels):
  pixel aceso = resina curada. O motor:
  1. sobe a malha ModelLift mm quando ha suportes (espaco para a jangada);
  2. gera hastes automaticas sob as faces voltadas para baixo (grade de
     SupportSpacing mm) e no ponto mais baixo da peca; a haste nasce na
     jangada ou em cima da propria peca (raio para baixo);
  3. corta a malha no meio de cada camada e rasteriza os segmentos com regra
     de enrolamento diferente de zero (pecas sobrepostas nao se anulam), com
     suavizacao (anti-aliasing) por subamostragem 1/2/4/8;
  4. desenha a jangada e as hastes (cone na ponta, corpo cilindrico);
  5. grava o pacote ZIP aberto: 1.png..N.png + preview.png + run.gcode
     (cabecalho no padrao CHITUBOX/UVtools, M6054 mostra a imagem e
     M106 S255/S0 liga e desliga a luz). HALOT BOX, CHITUBOX e UVtools leem
     ou convertem esse pacote para o formato da impressora (.cxdlp, .ctb, .goo...).

  Imagem: linha 0 = fundo da mesa (Y maximo), coluna 0 = X minimo, como a
  tela vista de cima. Velocidades em mm/min, tempos em segundos.

  Limitacoes: sem esvaziamento (hollow) nem furos de drenagem; ilhas menores
  que o espacamento da grade podem ficar sem haste (confira a previa). }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, multislicer_types, multislicer_mesh, multislicer_png,
  multisuite_resin_catalog;

type
  TResinSettings = record
    PrinterName, MachineCode, NativeFormat: string;
    ResX, ResY: Integer;
    BedX, BedY, BedZ: Double;          { mm: tela e curso Z }
    MirrorX: Boolean;
    LayerHeight: Double;
    BottomLayers: Integer;
    Exposure, BottomExposure: Double;  { s }
    LightOffDelay, BottomLightOffDelay: Double; { s }
    LiftHeight, BottomLiftHeight: Double;       { mm }
    LiftSpeed, BottomLiftSpeed, RetractSpeed: Double; { mm/min }
    LightPWM, BottomLightPWM: Integer;  { 0..255 }
    AntiAlias: Integer;                 { 1, 2, 4 ou 8 }
    { suportes }
    Supports: Boolean;
    ModelLift: Double;                  { mm entre a mesa e a peca }
    SupportSpacing: Double;             { mm }
    SupportAngle: Double;               { graus a partir da horizontal: faces mais deitadas recebem haste }
    SupportDiameter, TipDiameter, TipLength: Double; { mm }
    RaftHeight, RaftMargin: Double;     { mm }
    { material }
    ResinName: string;
    ResinDensity, ResinPricePerLiter: Double;
    JobName: string;
  end;

  TResinPillar = record
    X, Y, ZBase, ZTop: Double;
    OnModel: Boolean;
  end;
  TResinPillars = array of TResinPillar;

  TResinReport = record
    Layers, Pillars: Integer;
    Seconds, VolumeML, Grams, Cost, MaxZ: Double;
    Warnings: string;
  end;

  EResinCanceled = class(Exception);

  TResinSlicer = class
  private
    FS: TResinSettings;
    FTris: array of TTriangle;
    FMinZ, FMaxZ: array of Double;
    FNX, FNY: array of Double;           { normal horizontal (orienta o segmento) }
    FPillars: TResinPillars;
    FRaftX0, FRaftY0, FRaftX1, FRaftY1: Double;
    FHasRaft: Boolean;
    FTop: Double;
    FLayerCount: Integer;
    FPrepared: Boolean;
    { buffers }
    FEdgeX, FEdgeW: array of Single;
    FEdgeStart, FEdgeCount: array of Integer;
    FCov: array of Single;
    procedure BuildSupports;
    function RayDown(X, Y, Z: Double; out HitZ: Double): Boolean;
    procedure RasterMesh(Z: Double; var Img: TBytes);
    procedure RasterSupports(Z: Double; var Img: TBytes);
  public
    Progress: Double;
    CancelRequested: Boolean;
    { prepara a malha (copia), sobe a peca e gera as hastes }
    procedure Prepare(Mesh: TMesh; const S: TResinSettings);
    { imagem da camada (0 = primeira), Width*Height bytes }
    procedure RenderLayer(Index: Integer; var Img: TBytes);
    function LayerZ(Index: Integer): Double;
    function IsBottomLayer(Index: Integer): Boolean;
    { fatia tudo e grava o pacote ZIP }
    function SliceToZip(Mesh: TMesh; const S: TResinSettings; const ZipFile: string): TResinReport;
    function Estimate: TResinReport;
    property LayerCount: Integer read FLayerCount;
    property Pillars: TResinPillars read FPillars;
    property Settings: TResinSettings read FS;
  end;

function DefaultResinSettings: TResinSettings;
{ preenche tela, exposicao e elevacao a partir do catalogo e da resina }
function ResinSettingsFor(const M: TResinModel; const R: TResinMaterial): TResinSettings;
procedure ValidateResinSettings(const S: TResinSettings);
function ResinLayerSeconds(const S: TResinSettings; Bottom: Boolean): Double;
{ run.gcode do pacote, sem as imagens; LayerAreas pode vir vazio }
procedure BuildResinGCode(const S: TResinSettings; LayerCount: Integer; const R: TResinReport; Dest: TStrings);
function ResinNum(V: Double; Decimals: Integer = 3): string;

implementation

uses zipper, zstream;

function ResinNum(V: Double; Decimals: Integer): string;
var F: TFormatSettings;
begin
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  Result := FloatToStrF(V, ffFixed, 15, Decimals, F);
  if Pos('.', Result) > 0 then
  begin
    while Result[Length(Result)] = '0' do Delete(Result, Length(Result), 1);
    if Result[Length(Result)] = '.' then Delete(Result, Length(Result), 1);
  end;
end;

function DefaultResinSettings: TResinSettings;
begin
  Result := ResinSettingsFor(RESIN_MODELS[0], RESIN_MATERIALS[0]);
end;

function ResinSettingsFor(const M: TResinModel; const R: TResinMaterial): TResinSettings;
begin
  Result := Default(TResinSettings);
  Result.PrinterName := M.Brand + ' ' + M.Model;
  Result.MachineCode := M.Code;
  Result.NativeFormat := M.NativeFormat;
  Result.ResX := M.ResX; Result.ResY := M.ResY;
  Result.BedX := M.X; Result.BedY := M.Y; Result.BedZ := M.Z;
  Result.MirrorX := M.MirrorX;
  Result.LayerHeight := 0.05;
  Result.BottomLayers := M.BottomLayers;
  Result.Exposure := RoundTo(M.Exposure * R.ExposureFactor, -1);
  Result.BottomExposure := RoundTo(M.BottomExposure * R.BottomFactor, 0);
  Result.LightOffDelay := R.LightOffDelay;
  Result.BottomLightOffDelay := R.LightOffDelay;
  Result.LiftHeight := M.LiftHeight;
  Result.BottomLiftHeight := M.LiftHeight;
  Result.LiftSpeed := M.LiftSpeed;
  Result.BottomLiftSpeed := M.LiftSpeed;
  Result.RetractSpeed := M.RetractSpeed;
  Result.LightPWM := 255; Result.BottomLightPWM := 255;
  Result.AntiAlias := 2;
  Result.Supports := True;
  Result.ModelLift := 5;
  Result.SupportSpacing := 3;
  Result.SupportAngle := 45;
  Result.SupportDiameter := 0.8;
  Result.TipDiameter := 0.3;
  Result.TipLength := 1.0;
  Result.RaftHeight := 0.8;
  Result.RaftMargin := 2;
  Result.ResinName := R.Name;
  Result.ResinDensity := R.Density;
  Result.ResinPricePerLiter := R.PricePerLiter;
  Result.JobName := 'peca';
end;

procedure Need(Ok: Boolean; const Msg: string);
begin
  if not Ok then raise Exception.Create(Msg);
end;

procedure ValidateResinSettings(const S: TResinSettings);
begin
  Need((S.ResX >= 16) and (S.ResY >= 16) and (S.ResX <= 20000) and (S.ResY <= 20000),
    'Resolucao da tela invalida.');
  Need((S.BedX > 0) and (S.BedY > 0) and (S.BedZ > 0), 'Area da tela ou curso Z invalidos.');
  Need((S.LayerHeight >= 0.005) and (S.LayerHeight <= 0.3), 'Altura de camada fora de 0,005..0,3 mm.');
  Need((S.Exposure > 0) and (S.Exposure <= 120), 'Exposicao normal fora de 0..120 s.');
  Need((S.BottomExposure > 0) and (S.BottomExposure <= 300), 'Exposicao de base fora de 0..300 s.');
  Need((S.BottomLayers >= 0) and (S.BottomLayers <= 100), 'Camadas de base fora de 0..100.');
  Need((S.LiftHeight > 0) and (S.LiftHeight <= 50) and (S.BottomLiftHeight > 0) and (S.BottomLiftHeight <= 50),
    'Elevacao fora de 0..50 mm.');
  Need((S.LiftSpeed > 0) and (S.BottomLiftSpeed > 0) and (S.RetractSpeed > 0) and
    (S.LiftSpeed <= 1000) and (S.BottomLiftSpeed <= 1000) and (S.RetractSpeed <= 1000),
    'Velocidade de elevacao/retorno fora de 0..1000 mm/min.');
  Need((S.LightOffDelay >= 0) and (S.BottomLightOffDelay >= 0), 'Espera com luz apagada negativa.');
  Need(S.AntiAlias in [1, 2, 4, 8], 'Suavizacao deve ser 1, 2, 4 ou 8.');
  Need((S.LightPWM in [1..255]) and (S.BottomLightPWM in [1..255]), 'Potencia da luz fora de 1..255.');
  if S.Supports then
  begin
    Need((S.SupportSpacing >= 0.5) and (S.SupportSpacing <= 30), 'Espacamento das hastes fora de 0,5..30 mm.');
    Need((S.SupportDiameter >= 0.2) and (S.SupportDiameter <= 5), 'Diametro da haste fora de 0,2..5 mm.');
    Need((S.TipDiameter >= 0.05) and (S.TipDiameter <= S.SupportDiameter), 'Ponta da haste maior que a haste.');
    Need((S.TipLength >= 0.1) and (S.TipLength <= 10), 'Comprimento da ponta fora de 0,1..10 mm.');
    Need((S.ModelLift >= S.RaftHeight + S.TipLength) and (S.ModelLift <= 50),
      'A elevacao da peca deve ser maior que jangada + ponta da haste.');
    Need((S.RaftHeight >= 0) and (S.RaftHeight <= 5), 'Jangada fora de 0..5 mm.');
    Need((S.SupportAngle >= 0) and (S.SupportAngle <= 89), 'Angulo das hastes fora de 0..89 graus.');
  end;
end;

function ResinLayerSeconds(const S: TResinSettings; Bottom: Boolean): Double;
begin
  if Bottom then
    Result := S.BottomExposure + S.BottomLightOffDelay +
      60 * (S.BottomLiftHeight / S.BottomLiftSpeed + S.BottomLiftHeight / S.RetractSpeed)
  else
    Result := S.Exposure + S.LightOffDelay +
      60 * (S.LiftHeight / S.LiftSpeed + S.LiftHeight / S.RetractSpeed);
end;

{ ---------------- preparacao ---------------- }

procedure TResinSlicer.Prepare(Mesh: TMesh; const S: TResinSettings);
var I: Integer; T: TTriangle; MinZ, DZ, L: Double; U, V: TVec3; N: TVec3;
begin
  ValidateResinSettings(S);
  if (Mesh = nil) or (Mesh.Count = 0) then raise Exception.Create('Nenhum modelo na mesa.');
  FS := S;
  MinZ := Mesh.MinZ;
  if S.Supports then DZ := S.ModelLift - MinZ else DZ := -MinZ;
  SetLength(FTris, Mesh.Count); SetLength(FMinZ, Mesh.Count); SetLength(FMaxZ, Mesh.Count);
  SetLength(FNX, Mesh.Count); SetLength(FNY, Mesh.Count);
  for I := 0 to Mesh.Count - 1 do
  begin
    T := Mesh.Triangle(I);
    T.A.Z := T.A.Z + DZ; T.B.Z := T.B.Z + DZ; T.C.Z := T.C.Z + DZ;
    FTris[I] := T;
    FMinZ[I] := Min(T.A.Z, Min(T.B.Z, T.C.Z));
    FMaxZ[I] := Max(T.A.Z, Max(T.B.Z, T.C.Z));
    U.X := T.B.X - T.A.X; U.Y := T.B.Y - T.A.Y; U.Z := T.B.Z - T.A.Z;
    V.X := T.C.X - T.A.X; V.Y := T.C.Y - T.A.Y; V.Z := T.C.Z - T.A.Z;
    N.X := U.Y * V.Z - U.Z * V.Y;
    N.Y := U.Z * V.X - U.X * V.Z;
    L := Hypot(N.X, N.Y);
    if L > 0 then begin FNX[I] := N.X / L; FNY[I] := N.Y / L; end
    else begin FNX[I] := 0; FNY[I] := 0; end;
  end;
  FTop := Mesh.MaxZ + DZ;
  FPillars := nil;
  FHasRaft := False;
  if S.Supports then BuildSupports;
  FLayerCount := Ceil(FTop / S.LayerHeight - 1e-6);
  if FLayerCount < 1 then FLayerCount := 1;
  FPrepared := True;
end;

function TResinSlicer.LayerZ(Index: Integer): Double;
begin
  Result := (Index + 1) * FS.LayerHeight;
end;

function TResinSlicer.IsBottomLayer(Index: Integer): Boolean;
begin
  Result := Index < FS.BottomLayers;
end;

{ grade XY de triangulos para o raio vertical }
type
  TCellList = array of Integer;

var
  GCell: Double;
  GX0, GY0: Double;
  GNX, GNY: Integer;
  GCells: array of TCellList;
  GCellN: array of Integer;

function TResinSlicer.RayDown(X, Y, Z: Double; out HitZ: Double): Boolean;
var CX, CY, K, I: Integer; T: TTriangle; D, L1, L2, L3, TZ: Double;
begin
  Result := False; HitZ := -1;
  CX := Floor((X - GX0) / GCell); CY := Floor((Y - GY0) / GCell);
  if (CX < 0) or (CY < 0) or (CX >= GNX) or (CY >= GNY) then Exit;
  K := CY * GNX + CX;
  for I := 0 to GCellN[K] - 1 do
  begin
    T := FTris[GCells[K][I]];
    if FMinZ[GCells[K][I]] >= Z then Continue;
    D := (T.B.Y - T.C.Y) * (T.A.X - T.C.X) + (T.C.X - T.B.X) * (T.A.Y - T.C.Y);
    if Abs(D) < 1e-12 then Continue;
    L1 := ((T.B.Y - T.C.Y) * (X - T.C.X) + (T.C.X - T.B.X) * (Y - T.C.Y)) / D;
    L2 := ((T.C.Y - T.A.Y) * (X - T.C.X) + (T.A.X - T.C.X) * (Y - T.C.Y)) / D;
    L3 := 1 - L1 - L2;
    if (L1 < -1e-9) or (L2 < -1e-9) or (L3 < -1e-9) then Continue;
    TZ := L1 * T.A.Z + L2 * T.B.Z + L3 * T.C.Z;
    if (TZ < Z) and (TZ > HitZ) then begin HitZ := TZ; Result := True; end;
  end;
end;

procedure TResinSlicer.BuildSupports;
var
  I, J, GXa, GXb, GYa, GYb, GX, GY, K, CXa, CXb, CYa, CYb, CX, CY: Integer;
  T: TTriangle; U, V: TVec3; NZ, L, Thr, PX, PY, D, L1, L2, L3, PZ, HitZ: Double;
  MinX, MinY, MaxX, MaxY, LowZ: Double;
  LowP: TVec3;
  Cand: array of TVec3;
  NC: Integer;

  procedure AddCand(X, Y, Z: Double);
  var Q: Integer;
  begin
    for Q := Max(0, NC - 64) to NC - 1 do
      if (Abs(Cand[Q].X - X) < 1e-6) and (Abs(Cand[Q].Y - Y) < 1e-6) and (Abs(Cand[Q].Z - Z) < 0.5) then Exit;
    if NC >= Length(Cand) then SetLength(Cand, Max(256, NC * 2));
    Cand[NC].X := X; Cand[NC].Y := Y; Cand[NC].Z := Z;
    Inc(NC);
  end;

  procedure AddPillar(X, Y, Z: Double);
  var P: TResinPillar; Base: Double; OnModel: Boolean;
  begin
    if Length(FPillars) >= 20000 then Exit;
    OnModel := RayDown(X, Y, Z - 0.05, HitZ) and (HitZ > FS.RaftHeight);
    if OnModel then
    begin
      Base := HitZ;
      { muito perto da peca de baixo: a propria resina liga as duas }
      if Z - Base < 2 * FS.TipLength then Exit;
    end
    else Base := 0;
    P.X := X; P.Y := Y; P.ZBase := Base; P.ZTop := Z + 0.2; P.OnModel := OnModel;
    SetLength(FPillars, Length(FPillars) + 1);
    FPillars[High(FPillars)] := P;
  end;

begin
  { grade de 5 mm com os triangulos que tocam cada celula }
  MinX := MaxDouble; MinY := MaxDouble; MaxX := -MaxDouble; MaxY := -MaxDouble;
  LowZ := MaxDouble; LowP.X := 0; LowP.Y := 0; LowP.Z := 0;
  for I := 0 to High(FTris) do
  begin
    T := FTris[I];
    MinX := Min(MinX, Min(T.A.X, Min(T.B.X, T.C.X))); MaxX := Max(MaxX, Max(T.A.X, Max(T.B.X, T.C.X)));
    MinY := Min(MinY, Min(T.A.Y, Min(T.B.Y, T.C.Y))); MaxY := Max(MaxY, Max(T.A.Y, Max(T.B.Y, T.C.Y)));
    if T.A.Z < LowZ then begin LowZ := T.A.Z; LowP := T.A; end;
    if T.B.Z < LowZ then begin LowZ := T.B.Z; LowP := T.B; end;
    if T.C.Z < LowZ then begin LowZ := T.C.Z; LowP := T.C; end;
  end;
  GCell := 5; GX0 := MinX - 1; GY0 := MinY - 1;
  GNX := Max(1, Ceil((MaxX - GX0 + 1) / GCell)); GNY := Max(1, Ceil((MaxY - GY0 + 1) / GCell));
  GCells := nil; GCellN := nil;
  SetLength(GCells, GNX * GNY); SetLength(GCellN, GNX * GNY);
  for I := 0 to High(FTris) do
  begin
    T := FTris[I];
    CXa := Floor((Min(T.A.X, Min(T.B.X, T.C.X)) - GX0) / GCell);
    CXb := Floor((Max(T.A.X, Max(T.B.X, T.C.X)) - GX0) / GCell);
    CYa := Floor((Min(T.A.Y, Min(T.B.Y, T.C.Y)) - GY0) / GCell);
    CYb := Floor((Max(T.A.Y, Max(T.B.Y, T.C.Y)) - GY0) / GCell);
    for CY := Max(0, CYa) to Min(GNY - 1, CYb) do
      for CX := Max(0, CXa) to Min(GNX - 1, CXb) do
      begin
        K := CY * GNX + CX;
        if GCellN[K] >= Length(GCells[K]) then SetLength(GCells[K], Max(8, GCellN[K] * 2));
        GCells[K][GCellN[K]] := I;
        Inc(GCellN[K]);
      end;
  end;

  { faces voltadas para baixo e pouco inclinadas: pontos na grade }
  Thr := Cos(DegToRad(FS.SupportAngle));
  NC := 0; Cand := nil;
  for I := 0 to High(FTris) do
  begin
    T := FTris[I];
    U.X := T.B.X - T.A.X; U.Y := T.B.Y - T.A.Y; U.Z := T.B.Z - T.A.Z;
    V.X := T.C.X - T.A.X; V.Y := T.C.Y - T.A.Y; V.Z := T.C.Z - T.A.Z;
    NZ := U.X * V.Y - U.Y * V.X;
    L := Sqrt(Sqr(U.Y * V.Z - U.Z * V.Y) + Sqr(U.Z * V.X - U.X * V.Z) + Sqr(NZ));
    if L <= 0 then Continue;
    NZ := NZ / L;
    if NZ > -Thr then Continue;
    if FMinZ[I] <= FS.RaftHeight + 1e-6 then Continue;
    GXa := Ceil(Min(T.A.X, Min(T.B.X, T.C.X)) / FS.SupportSpacing);
    GXb := Floor(Max(T.A.X, Max(T.B.X, T.C.X)) / FS.SupportSpacing);
    GYa := Ceil(Min(T.A.Y, Min(T.B.Y, T.C.Y)) / FS.SupportSpacing);
    GYb := Floor(Max(T.A.Y, Max(T.B.Y, T.C.Y)) / FS.SupportSpacing);
    D := (T.B.Y - T.C.Y) * (T.A.X - T.C.X) + (T.C.X - T.B.X) * (T.A.Y - T.C.Y);
    if Abs(D) < 1e-12 then Continue;
    for GY := GYa to GYb do
      for GX := GXa to GXb do
      begin
        PX := GX * FS.SupportSpacing; PY := GY * FS.SupportSpacing;
        L1 := ((T.B.Y - T.C.Y) * (PX - T.C.X) + (T.C.X - T.B.X) * (PY - T.C.Y)) / D;
        L2 := ((T.C.Y - T.A.Y) * (PX - T.C.X) + (T.A.X - T.C.X) * (PY - T.C.Y)) / D;
        L3 := 1 - L1 - L2;
        if (L1 < 0) or (L2 < 0) or (L3 < 0) then Continue;
        PZ := L1 * T.A.Z + L2 * T.B.Z + L3 * T.C.Z;
        AddCand(PX, PY, PZ);
      end;
  end;
  { ponto mais baixo: sempre apoiado }
  AddCand(LowP.X, LowP.Y, LowP.Z);
  for J := 0 to NC - 1 do
  begin
    if CancelRequested then raise EResinCanceled.Create('Fatiamento cancelado.');
    AddPillar(Cand[J].X, Cand[J].Y, Cand[J].Z);
  end;

  { jangada sob as hastes que nascem na mesa }
  for I := 0 to High(FPillars) do
    if not FPillars[I].OnModel then
    begin
      if not FHasRaft then
      begin
        FRaftX0 := FPillars[I].X; FRaftX1 := FRaftX0; FRaftY0 := FPillars[I].Y; FRaftY1 := FRaftY0;
        FHasRaft := True;
      end;
      FRaftX0 := Min(FRaftX0, FPillars[I].X); FRaftX1 := Max(FRaftX1, FPillars[I].X);
      FRaftY0 := Min(FRaftY0, FPillars[I].Y); FRaftY1 := Max(FRaftY1, FPillars[I].Y);
    end;
  if FHasRaft then
  begin
    FRaftX0 := Max(0, FRaftX0 - FS.RaftMargin); FRaftX1 := Min(FS.BedX, FRaftX1 + FS.RaftMargin);
    FRaftY0 := Max(0, FRaftY0 - FS.RaftMargin); FRaftY1 := Min(FS.BedY, FRaftY1 + FS.RaftMargin);
  end;
  GCells := nil; GCellN := nil;
end;

{ ---------------- rasterizacao ---------------- }

procedure TResinSlicer.RasterMesh(Z: Double; var Img: TBytes);
var
  AA, Sub, NSub, I, J, K, Q, R, Row, PX: Integer;
  T: TTriangle; Vt: array[0..2] of TVec3; P: array[0..1] of TVec3; NP: Integer;
  AX, AY, BX, BY, SX, SY, Tmp, Dir, YS, XA, XB, Wn, Cov, Inv: Double;
  PixW, PixH: Double;
  TotalEdges, Pos0: Integer;
  SegAX, SegAY, SegBX, SegBY: array of Double;
  NSeg: Integer;
  RowMin, RowMax: Integer;
  TouchMin, TouchMax: Integer;
  G: Integer;

  procedure SortSub(L, H: Integer);
  var A, B: Integer; XV, WV: Single;
  begin
    for A := L + 1 to H do
    begin
      XV := FEdgeX[A]; WV := FEdgeW[A]; B := A - 1;
      while (B >= L) and (FEdgeX[B] > XV) do
      begin
        FEdgeX[B + 1] := FEdgeX[B]; FEdgeW[B + 1] := FEdgeW[B]; Dec(B);
      end;
      FEdgeX[B + 1] := XV; FEdgeW[B + 1] := WV;
    end;
  end;

  procedure AddSpan(XL, XR: Double);
  var A, B, C: Integer;
  begin
    if XR <= 0 then Exit;
    if XL >= FS.ResX then Exit;
    XL := Max(0, XL); XR := Min(FS.ResX, XR);
    if XR <= XL then Exit;
    if AA = 1 then
    begin
      A := Ceil(XL - 0.5); B := Ceil(XR - 0.5) - 1;
      for C := Max(0, A) to Min(FS.ResX - 1, B) do FCov[C] := 1;
      if A < TouchMin then TouchMin := Max(0, A);
      if B > TouchMax then TouchMax := Min(FS.ResX - 1, B);
      Exit;
    end;
    A := Floor(XL); B := Floor(XR);
    if B >= FS.ResX then B := FS.ResX - 1;
    if A = B then FCov[A] := FCov[A] + (XR - XL) * Inv
    else
    begin
      FCov[A] := FCov[A] + (A + 1 - XL) * Inv;
      for C := A + 1 to B - 1 do FCov[C] := FCov[C] + Inv;
      if B < FS.ResX then FCov[B] := FCov[B] + (XR - B) * Inv;
    end;
    if A < TouchMin then TouchMin := A;
    if B > TouchMax then TouchMax := B;
  end;

begin
  AA := FS.AntiAlias;
  Inv := 1 / AA;
  PixW := FS.BedX / FS.ResX; PixH := FS.BedY / FS.ResY;
  NSub := FS.ResY * AA;
  { segmentos orientados (interior a esquerda) em coordenadas de pixel }
  NSeg := 0; SegAX := nil; SegAY := nil; SegBX := nil; SegBY := nil;
  Z := Z + 1e-7;
  for I := 0 to High(FTris) do
  begin
    if (FMinZ[I] > Z) or (FMaxZ[I] < Z) then Continue;
    T := FTris[I];
    Vt[0] := T.A; Vt[1] := T.B; Vt[2] := T.C;
    NP := 0;
    for J := 0 to 2 do
      if (NP < 2) and ((Vt[J].Z - Z) * (Vt[(J + 1) mod 3].Z - Z) < 0) then
      begin
        K := (J + 1) mod 3;
        P[NP].X := Vt[J].X + (Z - Vt[J].Z) / (Vt[K].Z - Vt[J].Z) * (Vt[K].X - Vt[J].X);
        P[NP].Y := Vt[J].Y + (Z - Vt[J].Z) / (Vt[K].Z - Vt[J].Z) * (Vt[K].Y - Vt[J].Y);
        Inc(NP);
      end;
    if NP < 2 then Continue;
    AX := P[0].X; AY := P[0].Y; BX := P[1].X; BY := P[1].Y;
    { direcao d com a normal externa a direita: d . (-ny, nx) > 0 }
    if (BX - AX) * (-FNY[I]) + (BY - AY) * FNX[I] < 0 then
    begin
      Tmp := AX; AX := BX; BX := Tmp; Tmp := AY; AY := BY; BY := Tmp;
    end;
    if NSeg >= Length(SegAX) then
    begin
      SetLength(SegAX, Max(256, NSeg * 2)); SetLength(SegAY, Length(SegAX));
      SetLength(SegBX, Length(SegAX)); SetLength(SegBY, Length(SegAX));
    end;
    { imagem: linha 0 = Y maximo }
    SegAX[NSeg] := AX / PixW; SegAY[NSeg] := (FS.BedY - AY) / PixH * AA;
    SegBX[NSeg] := BX / PixW; SegBY[NSeg] := (FS.BedY - BY) / PixH * AA;
    Inc(NSeg);
  end;
  if NSeg = 0 then Exit;

  { contagem por sublinha (centro da sublinha em s + 0,5) }
  if Length(FEdgeCount) < NSub then
  begin
    SetLength(FEdgeCount, NSub); SetLength(FEdgeStart, NSub);
  end;
  FillChar(FEdgeCount[0], NSub * SizeOf(Integer), 0);
  TotalEdges := 0;
  RowMin := NSub; RowMax := -1;
  for I := 0 to NSeg - 1 do
  begin
    SY := Min(SegAY[I], SegBY[I]); YS := Max(SegAY[I], SegBY[I]);
    J := Max(0, Ceil(SY - 0.5)); K := Min(NSub - 1, Ceil(YS - 0.5) - 1);
    for Q := J to K do Inc(FEdgeCount[Q]);
    if K >= J then
    begin
      Inc(TotalEdges, K - J + 1);
      RowMin := Min(RowMin, J); RowMax := Max(RowMax, K);
    end;
  end;
  if TotalEdges = 0 then Exit;
  if Length(FEdgeX) < TotalEdges then
  begin
    SetLength(FEdgeX, TotalEdges); SetLength(FEdgeW, TotalEdges);
  end;
  Pos0 := 0;
  for Q := RowMin to RowMax do
  begin
    FEdgeStart[Q] := Pos0; Inc(Pos0, FEdgeCount[Q]); FEdgeCount[Q] := 0;
  end;
  for I := 0 to NSeg - 1 do
  begin
    AX := SegAX[I]; AY := SegAY[I]; BX := SegBX[I]; BY := SegBY[I];
    if AY < BY then Dir := 1 else Dir := -1;
    SY := Min(AY, BY); YS := Max(AY, BY);
    J := Max(0, Ceil(SY - 0.5)); K := Min(NSub - 1, Ceil(YS - 0.5) - 1);
    for Q := J to K do
    begin
      SX := AX + (Q + 0.5 - AY) / (BY - AY) * (BX - AX);
      R := FEdgeStart[Q] + FEdgeCount[Q];
      FEdgeX[R] := SX; FEdgeW[R] := Dir;
      Inc(FEdgeCount[Q]);
    end;
  end;

  if Length(FCov) < FS.ResX + 1 then SetLength(FCov, FS.ResX + 1);
  FillChar(FCov[0], Length(FCov) * SizeOf(Single), 0);
  for Row := RowMin div AA to RowMax div AA do
  begin
    TouchMin := MaxInt; TouchMax := -1;
    for Sub := 0 to AA - 1 do
    begin
      Q := Row * AA + Sub;
      if (Q < RowMin) or (Q > RowMax) or (FEdgeCount[Q] = 0) then Continue;
      J := FEdgeStart[Q]; K := J + FEdgeCount[Q] - 1;
      SortSub(J, K);
      Wn := 0; XA := 0;
      for I := J to K do
      begin
        XB := FEdgeX[I];
        if Wn <> 0 then AddSpan(XA, XB);
        Wn := Wn + FEdgeW[I];
        XA := XB;
      end;
    end;
    if TouchMax < 0 then Continue;
    for PX := TouchMin to TouchMax do
    begin
      Cov := FCov[PX];
      if Cov > 0 then
      begin
        G := Round(Min(1, Cov) * 255);
        if G > Img[Row * FS.ResX + PX] then Img[Row * FS.ResX + PX] := G;
        FCov[PX] := 0;
      end;
    end;
  end;
  { zera para a proxima camada }
  for Q := RowMin to RowMax do FEdgeCount[Q] := 0;
end;

procedure TResinSlicer.RasterSupports(Z: Double; var Img: TBytes);
var
  I, PX0, PX1, PY0, PY1, PX, PY, G: Integer;
  Pl: TResinPillar; RTip, RBody, Rad, PixW, PixH, CX, CY, DX, DY, Dist, Cov, F: Double;
begin
  PixW := FS.BedX / FS.ResX; PixH := FS.BedY / FS.ResY;
  if FHasRaft and (Z <= FS.RaftHeight + 1e-9) then
  begin
    PX0 := Max(0, Floor(FRaftX0 / PixW)); PX1 := Min(FS.ResX - 1, Ceil(FRaftX1 / PixW) - 1);
    PY0 := Max(0, Floor((FS.BedY - FRaftY1) / PixH)); PY1 := Min(FS.ResY - 1, Ceil((FS.BedY - FRaftY0) / PixH) - 1);
    for PY := PY0 to PY1 do
      FillChar(Img[PY * FS.ResX + PX0], PX1 - PX0 + 1, 255);
  end;
  RTip := FS.TipDiameter / 2; RBody := FS.SupportDiameter / 2;
  for I := 0 to High(FPillars) do
  begin
    Pl := FPillars[I];
    if (Z < Pl.ZBase) or (Z > Pl.ZTop) then Continue;
    Rad := RBody;
    if Z > Pl.ZTop - FS.TipLength then
    begin
      F := (Pl.ZTop - Z) / FS.TipLength;
      Rad := RTip + (RBody - RTip) * F;
    end
    else if Pl.OnModel and (Z < Pl.ZBase + FS.TipLength) then
    begin
      F := (Z - Pl.ZBase) / FS.TipLength;
      Rad := RTip + (RBody - RTip) * F;
    end
    else if not Pl.OnModel and (Z < FS.RaftHeight + FS.TipLength) then
      Rad := RBody * 1.6; { pe mais largo junto a jangada }
    CX := Pl.X / PixW; CY := (FS.BedY - Pl.Y) / PixH;
    PX0 := Max(0, Floor(CX - Rad / PixW - 1)); PX1 := Min(FS.ResX - 1, Ceil(CX + Rad / PixW + 1));
    PY0 := Max(0, Floor(CY - Rad / PixH - 1)); PY1 := Min(FS.ResY - 1, Ceil(CY + Rad / PixH + 1));
    for PY := PY0 to PY1 do
      for PX := PX0 to PX1 do
      begin
        DX := (PX + 0.5 - CX) * PixW; DY := (PY + 0.5 - CY) * PixH;
        Dist := Sqrt(DX * DX + DY * DY);
        { cobertura aproximada pela distancia a borda, em pixels }
        Cov := (Rad - Dist) / Min(PixW, PixH) + 0.5;
        if FS.AntiAlias = 1 then begin if Cov >= 0.5 then Cov := 1 else Cov := 0; end;
        if Cov <= 0 then Continue;
        G := Round(Min(1, Cov) * 255);
        if G > Img[PY * FS.ResX + PX] then Img[PY * FS.ResX + PX] := G;
      end;
  end;
end;

procedure TResinSlicer.RenderLayer(Index: Integer; var Img: TBytes);
var Z: Double;
begin
  if not FPrepared then raise Exception.Create('Prepare o fatiamento antes de desenhar a camada.');
  if Length(Img) <> FS.ResX * FS.ResY then SetLength(Img, FS.ResX * FS.ResY);
  FillChar(Img[0], Length(Img), 0);
  Z := LayerZ(Index) - FS.LayerHeight / 2;
  RasterMesh(Z, Img);
  if FS.Supports then RasterSupports(Z, Img);
end;

{ ---------------- saida ---------------- }

function TResinSlicer.Estimate: TResinReport;
var I: Integer;
begin
  Result := Default(TResinReport);
  Result.Layers := FLayerCount;
  Result.Pillars := Length(FPillars);
  Result.MaxZ := FLayerCount * FS.LayerHeight;
  for I := 0 to FLayerCount - 1 do
    Result.Seconds := Result.Seconds + ResinLayerSeconds(FS, IsBottomLayer(I));
end;

procedure BuildResinGCode(const S: TResinSettings; LayerCount: Integer; const R: TResinReport; Dest: TStrings);
var I: Integer; Z, Lift, Speed, Expo, Off: Double; Bottom: Boolean;
begin
  Dest.Clear;
  Dest.Add(';fileName:' + S.JobName);
  Dest.Add(';machineType:' + S.PrinterName);
  Dest.Add(';machineCode:' + S.MachineCode);
  Dest.Add(';nativeFormat:' + S.NativeFormat);
  Dest.Add(';estimatedPrintTime:' + IntToStr(Round(R.Seconds)));
  Dest.Add(';volume:' + ResinNum(R.VolumeML, 3));
  Dest.Add(';resin:' + S.ResinName);
  Dest.Add(';weight:' + ResinNum(R.Grams, 3));
  Dest.Add(';price:' + ResinNum(R.Cost, 2));
  Dest.Add(';layerHeight:' + ResinNum(S.LayerHeight, 4));
  Dest.Add(';normalExposureTime:' + ResinNum(S.Exposure, 2));
  Dest.Add(';bottomLayExposureTime:' + ResinNum(S.BottomExposure, 2));
  Dest.Add(';bottomLayerExposureTime:' + ResinNum(S.BottomExposure, 2));
  Dest.Add(';normalDropSpeed:' + ResinNum(S.RetractSpeed, 1));
  Dest.Add(';normalLayerLiftHeight:' + ResinNum(S.LiftHeight, 2));
  Dest.Add(';normalLayerLiftSpeed:' + ResinNum(S.LiftSpeed, 1));
  Dest.Add(';zSlowUpDistance:0');
  Dest.Add(';bottomLayCount:' + IntToStr(S.BottomLayers));
  Dest.Add(';bottomLayerCount:' + IntToStr(S.BottomLayers));
  Dest.Add(';bottomLayerLiftHeight:' + ResinNum(S.BottomLiftHeight, 2));
  Dest.Add(';bottomLayerLiftSpeed:' + ResinNum(S.BottomLiftSpeed, 1));
  Dest.Add(';bottomLightOffTime:' + ResinNum(S.BottomLightOffDelay, 2));
  Dest.Add(';lightOffTime:' + ResinNum(S.LightOffDelay, 2));
  Dest.Add(';bottomPWMLight:' + IntToStr(S.BottomLightPWM));
  Dest.Add(';normalPWMLight:' + IntToStr(S.LightPWM));
  Dest.Add(';antiAliasLevel:' + IntToStr(S.AntiAlias));
  Dest.Add(';mirror:' + IntToStr(Ord(S.MirrorX)));
  Dest.Add(';totalLayer:' + IntToStr(LayerCount));
  Dest.Add(';resolutionX:' + IntToStr(S.ResX));
  Dest.Add(';resolutionY:' + IntToStr(S.ResY));
  Dest.Add(';machineX:' + ResinNum(S.BedX, 3));
  Dest.Add(';machineY:' + ResinNum(S.BedY, 3));
  Dest.Add(';machineZ:' + ResinNum(S.BedZ, 3));
  if S.MirrorX then Dest.Add(';projectType:mirror_LCD') else Dest.Add(';projectType:Normal');
  Dest.Add(';generator:MultiSlicer (MultiSuite)');
  Dest.Add('');
  Dest.Add('G21;');
  Dest.Add('G90;');
  Dest.Add('M106 S0;');
  Dest.Add('G28 Z0;');
  Dest.Add(';START_GCODE_END');
  for I := 0 to LayerCount - 1 do
  begin
    Bottom := I < S.BottomLayers;
    Z := (I + 1) * S.LayerHeight;
    if Bottom then
    begin
      Lift := S.BottomLiftHeight; Speed := S.BottomLiftSpeed; Expo := S.BottomExposure; Off := S.BottomLightOffDelay;
    end
    else
    begin
      Lift := S.LiftHeight; Speed := S.LiftSpeed; Expo := S.Exposure; Off := S.LightOffDelay;
    end;
    Dest.Add('');
    Dest.Add(';LAYER_START:' + IntToStr(I));
    Dest.Add(';currPos:' + ResinNum(Z, 4));
    Dest.Add('M6054 "' + IntToStr(I + 1) + '.png";show Image');
    Dest.Add('G0 Z' + ResinNum(Z + Lift, 4) + ' F' + ResinNum(Speed, 1) + ';');
    Dest.Add('G0 Z' + ResinNum(Z, 4) + ' F' + ResinNum(S.RetractSpeed, 1) + ';');
    Dest.Add('G4 P' + IntToStr(Round(Off * 1000)) + ';');
    if Bottom then Dest.Add('M106 S' + IntToStr(S.BottomLightPWM) + ';light on')
    else Dest.Add('M106 S' + IntToStr(S.LightPWM) + ';light on');
    Dest.Add('G4 P' + IntToStr(Round(Expo * 1000)) + ';');
    Dest.Add('M106 S0;light off');
    Dest.Add(';LAYER_END');
  end;
  Dest.Add('');
  Dest.Add(';END_GCODE_BEGIN');
  Dest.Add('M106 S0;');
  Dest.Add('G1 Z' + ResinNum(Min(S.BedZ, LayerCount * S.LayerHeight + 40), 2) + ' F' + ResinNum(S.RetractSpeed, 1) + ';');
  Dest.Add('M18;');
  Dest.Add(';END_GCODE_END');
end;

function TResinSlicer.SliceToZip(Mesh: TMesh; const S: TResinSettings; const ZipFile: string): TResinReport;
var
  Img, Thumb: TBytes;
  TW, TH, I, PX, PY, TX, TY, Step: Integer;
  TmpDir, FN: string;
  Pixels: Int64;
  Sum: Double;
  Files, GCode: TStringList;
  Z: TZipper;
  E: TZipFileEntry;
  AreaPix: Double;
begin
  Prepare(Mesh, S);
  Result := Estimate;
  if FTop > S.BedZ then
    Result.Warnings := Result.Warnings + Format('A peca (%.1f mm com a elevacao) passa do curso Z de %.0f mm. ',
      [FTop, S.BedZ]);
  TW := 400; TH := Max(1, Round(TW * S.BedY / S.BedX));
  SetLength(Thumb, TW * TH);
  FillChar(Thumb[0], Length(Thumb), 0);
  TmpDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'multislicer_resin_' +
    IntToStr(GetProcessID) + '_' + IntToStr(GetTickCount64);
  if not ForceDirectories(TmpDir) then raise Exception.Create('Nao foi possivel criar a pasta temporaria.');
  TmpDir := IncludeTrailingPathDelimiter(TmpDir);
  Files := TStringList.Create;
  GCode := TStringList.Create;
  try
    Sum := 0;
    AreaPix := (S.BedX / S.ResX) * (S.BedY / S.ResY);
    Step := Max(1, S.ResX div (TW * 2));
    for I := 0 to FLayerCount - 1 do
    begin
      if CancelRequested then raise EResinCanceled.Create('Fatiamento cancelado.');
      RenderLayer(I, Img);
      Pixels := 0;
      for PX := 0 to High(Img) do Inc(Pixels, Img[PX]);
      Sum := Sum + Pixels / 255 * AreaPix * S.LayerHeight;
      { miniatura: projecao vista de cima (amostrada) }
      PY := 0;
      while PY < S.ResY do
      begin
        TY := PY * TH div S.ResY;
        PX := 0;
        while PX < S.ResX do
        begin
          if Img[PY * S.ResX + PX] > 0 then
          begin
            TX := PX * TW div S.ResX;
            Thumb[TY * TW + TX] := Max(Thumb[TY * TW + TX], Min(255, 90 + I * 165 div Max(1, FLayerCount)));
          end;
          Inc(PX, Step);
        end;
        Inc(PY, Step);
      end;
      FN := IntToStr(I + 1) + '.png';
      SaveGrayPNG(TmpDir + FN, Img, S.ResX, S.ResY, True);
      Files.Add(FN);
      Progress := (I + 1) / (FLayerCount + 1);
    end;
    SaveGrayPNG(TmpDir + 'preview.png', Thumb, TW, TH, False);
    Result.VolumeML := Sum / 1000;
    Result.Grams := Result.VolumeML * S.ResinDensity;
    Result.Cost := Result.VolumeML / 1000 * S.ResinPricePerLiter;
    BuildResinGCode(S, FLayerCount, Result, GCode);
    GCode.SaveToFile(TmpDir + 'run.gcode');
    if FileExists(ZipFile) and not DeleteFile(ZipFile) then
      raise Exception.Create('Nao foi possivel substituir ' + ZipFile);
    Z := TZipper.Create;
    try
      Z.FileName := ZipFile;
      E := Z.Entries.AddFileEntry(TmpDir + 'run.gcode', 'run.gcode');
      E := Z.Entries.AddFileEntry(TmpDir + 'preview.png', 'preview.png');
      E.CompressionLevel := clnone;
      for I := 0 to Files.Count - 1 do
      begin
        E := Z.Entries.AddFileEntry(TmpDir + Files[I], Files[I]);
        E.CompressionLevel := clnone; { o PNG ja vem comprimido }
      end;
      Z.ZipAllFiles;
    finally
      Z.Free;
    end;
    Progress := 1;
  finally
    for I := 0 to Files.Count - 1 do DeleteFile(TmpDir + Files[I]);
    DeleteFile(TmpDir + 'preview.png');
    DeleteFile(TmpDir + 'run.gcode');
    RemoveDir(ExcludeTrailingPathDelimiter(TmpDir));
    Files.Free;
    GCode.Free;
  end;
end;

end.
