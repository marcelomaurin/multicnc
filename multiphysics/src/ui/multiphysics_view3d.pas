unit multiphysics_view3d;

{ Vista 3D da malha do MultiPhysics: faces de contorno com sombreamento,
  mapa de cores de um campo nodal (azul -> vermelho) com legenda graduada,
  deformada com escala e contorno da forma nao deformada, animacao de forma
  modal, simbolos de fixacao (setas verdes) e de carga (setas vermelhas),
  realce de faces e selecao de face pelo clique.

  Sobreposicoes do escoamento: linhas de corrente coloridas pelo campo,
  plano de corte em celulas coloridas e a caixa do dominio. Faces, segmentos
  e celulas do corte entram juntos na ordenacao por profundidade (pintor).

  Mouse: arrastar com o botao esquerdo gira, com o direito ou o do meio
  desloca, roda do mouse aproxima. Clique sem arrastar seleciona a face. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, LCLType, LCLIntf, ExtCtrls,
  multisuite_controls, multiphysics_vector, multiphysics_geometry, multiphysics_mesh, multiphysics_region;

type
  TPickFaceEvent = procedure(Sender: TObject; FaceTag: Integer; const TagName: string) of object;

  { Glyph: 0 = so cor, 1 = fixacao (setas verdes para dentro da face),
    2 = pressao (setas vermelhas para dentro da face) }
  TFaceMark = record
    Tag: Integer;
    Color: TColor;
    Arrow: TVector3;      { forca: direcao desenhada no centro da face (0 = sem) }
    Glyph: Integer;
  end;

  { apoio ou forca em ponto ou linha, desenhado no lugar exato }
  TRegionGlyph = (rgPin, rgRoller, rgForce);
  TRegionMark = record
    Pts: TRegionPoints;
    Glyph: TRegionGlyph;
    Dir: TVector3;        { forca }
    Text: string;
  end;

  TViewPolyline = record
    Pts: array of TVector3;
    Vals: array of Double;
  end;

  TViewQuad = record
    P: array[0..3] of TVector3;
    Val: Double;
  end;

  TPartRotation = record
    Active: Boolean;
    Origin, Axis: TVector3;
    Angle: Double;
  end;

  TViewPrim = record
    Depth: Double;
    Kind: Byte;           { 0 face, 1 segmento, 2 celula de corte }
    A, B: Integer;
  end;

  TPhysicsView3D = class(TCustomControl)
  private
    FMesh: TFEMMesh;
    FScalar: array of Double;
    FHasScalar: Boolean;
    FScalarMin, FScalarMax: Double;
    FScalarTitle, FScalarUnit: string;
    FDisp: array of Double;
    FDispScale: Double;
    FAnimPhase: Double;
    FAnimate: Boolean;
    FTimer: TTimer;
    FYaw, FPitch, FZoom: Double;
    FPanX, FPanY: Double;
    FCenter: TVector3;
    FRadius: Double;
    FDown: Boolean;
    FDownBtn: TMouseButton;
    FDownPt, FLastPt: TPoint;
    FMoved: Boolean;
    FMarks: array of TFaceMark;
    FRegions: array of TRegionMark;
    FPickedPoint: TVector3;
    FSelectedTag: Integer;
    FOnPickFace: TPickFaceEvent;
    FMessage, FHelpText: string;
    FShowUndeformed: Boolean;
    FFeatureEdges: array of Integer;   { pares de nos }
    FFeatureMesh: TFEMMesh;
    FLines: array of TViewPolyline;
    FQuads: array of TViewQuad;
    FHasBox: Boolean;
    FBoxLo, FBoxHi: TVector3;
    FBodyColor: TColor;
    FPartColors: array of TColor;
    FHiddenParts: array of Boolean;
    FHiddenTags: array of Boolean;
    FNodePart: array of Integer;
    FPartRot: array of TPartRotation;
    { projecao por face (cache da ultima pintura, para o clique) }
    FProj: array of TPoint;
    FOrder: array of Integer;
    FVisible: array of Boolean;
    procedure TimerTick(Sender: TObject);
    function NodePos(I: Integer): TVector3;
    function Project(const P: TVector3; out Depth: Double): TPoint;
    function MarkOf(FaceTag: Integer; out M: TFaceMark): Boolean;
    procedure DrawLegend(C: TCanvas);
    procedure BuildFeatureEdges;
    function ValueColor(V: Double): TColor;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetMesh(AMesh: TFEMMesh);
    procedure SetScalar(const V: array of Double; const Title, AUnit: string);
    procedure ClearScalar;
    { legenda sem campo na superficie (linhas de corrente, corte) }
    procedure SetLegend(AMin, AMax: Double; const Title, AUnit: string);
    procedure SetDisplacement(const U: array of Double; Scale: Double);
    procedure ClearDisplacement;
    procedure ClearMarks;
    procedure AddMark(FaceTag: Integer; AColor: TColor; const Arrow: TVector3; AGlyph: Integer = 0);
    procedure AddRegionMark(const Pts: TRegionPoints; AGlyph: TRegionGlyph; const Dir: TVector3; const AText: string);
    function RegionMarkCount: Integer;
    { ponto da peca (m) no ultimo clique que escolheu uma face }
    property PickedPoint: TVector3 read FPickedPoint;
    procedure SetPartColor(PartIdx: Integer; AColor: TColor);
    procedure SetPartVisible(PartIdx: Integer; AVisible: Boolean);
    function IsPartVisible(PartIdx: Integer): Boolean;
    procedure SetFaceTagVisible(FaceTag: Integer; AVisible: Boolean);
    function IsFaceTagVisible(FaceTag: Integer): Boolean;
    procedure ShowAllHidden;
    function HiddenCount: Integer;
    procedure SetPartRotation(PartIdx: Integer; const Origin, Axis: TVector3; AngleRad: Double);
    procedure ClearPartRotations;
    procedure ClearOverlay;
    procedure AddPolyline(const Pts: array of TVector3; const Vals: array of Double);
    procedure AddQuad(const A, B, C, D: TVector3; Val: Double);
    procedure SetDomainBox(const Lo, Hi: TVector3);
    procedure FitView;
    { enquadra a caixa (dominio do escoamento) }
    procedure FitBox(const Lo, Hi: TVector3);
    procedure SetView(Yaw, Pitch: Double);
    { gira a partir da posicao atual (graus) }
    procedure Orbit(DYaw, DPitch: Double);
    property Zoom: Double read FZoom write FZoom;
    property Yaw: Double read FYaw;
    property Pitch: Double read FPitch;
    { como girar, escrito embaixo da peca }
    property HelpText: string read FHelpText write FHelpText;
    { escala automatica: maior deslocamento = 8% do tamanho do modelo }
    function AutoScale(const U: array of Double): Double;
    function LineCount: Integer;
    function QuadCount: Integer;
    property Animate: Boolean read FAnimate write FAnimate;
    property DispScale: Double read FDispScale write FDispScale;
    property SelectedTag: Integer read FSelectedTag write FSelectedTag;
    { mensagem no canto superior esquerdo; varias linhas separadas por #10 }
    property Message: string read FMessage write FMessage;
    property ShowUndeformed: Boolean read FShowUndeformed write FShowUndeformed;
    property BodyColor: TColor read FBodyColor write FBodyColor;
    property OnPickFace: TPickFaceEvent read FOnPickFace write FOnPickFace;
  end;

{ cor do mapa (0 = azul, 1 = vermelho) }
function HeatColor(T: Double): TColor;
{ rotulo da legenda no estilo 1.573e-04 }
function LegendLabel(V: Double): string;

implementation

function HeatColor(T: Double): TColor;
var
  R, G, B: Double;
begin
  T := EnsureRange(T, 0, 1);
  { azul -> ciano -> verde -> amarelo -> vermelho }
  if T < 0.25 then begin R := 0; G := 4 * T; B := 1; end
  else if T < 0.5 then begin R := 0; G := 1; B := 1 - 4 * (T - 0.25); end
  else if T < 0.75 then begin R := 4 * (T - 0.5); G := 1; B := 0; end
  else begin R := 1; G := 1 - 4 * (T - 0.75); B := 0; end;
  Result := RGBToColor(Round(20 + 225 * R), Round(20 + 225 * G), Round(40 + 215 * B));
end;

function LegendLabel(V: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  if V = 0 then Exit('0');
  if (Abs(V) >= 0.01) and (Abs(V) < 1e5) then
    Result := FormatFloat('0.000', V, FS)
  else
    Result := FormatFloat('0.000e+00', V, FS);
end;

procedure TPhysicsView3D.AddRegionMark(const Pts: TRegionPoints; AGlyph: TRegionGlyph; const Dir: TVector3; const AText: string);
begin
  SetLength(FRegions, Length(FRegions) + 1);
  FRegions[High(FRegions)].Pts := Pts;
  FRegions[High(FRegions)].Glyph := AGlyph;
  FRegions[High(FRegions)].Dir := Dir;
  FRegions[High(FRegions)].Text := AText;
  Invalidate;
end;

function TPhysicsView3D.RegionMarkCount: Integer;
begin
  Result := Length(FRegions);
end;

constructor TPhysicsView3D.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := clSuiteSurface;
  FYaw := -35; FPitch := 25; FZoom := 1;
  FDispScale := 0;
  FSelectedTag := -1;
  FRadius := 1;
  FShowUndeformed := True;
  FBodyColor := SuiteRGB(176, 190, 210);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 50;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
end;

procedure TPhysicsView3D.TimerTick(Sender: TObject);
begin
  if FAnimate and (Length(FDisp) > 0) and Visible then
  begin
    FAnimPhase := FAnimPhase + 0.25;
    if FAnimPhase > 2 * Pi then FAnimPhase := FAnimPhase - 2 * Pi;
    Invalidate;
  end;
end;

procedure TPhysicsView3D.SetMesh(AMesh: TFEMMesh);
var
  I, K, PIdx: Integer;
begin
  FMesh := AMesh;
  FFeatureMesh := nil;
  FFeatureEdges := nil;
  FPartColors := nil;
  FHiddenParts := nil;
  FHiddenTags := nil;
  FPartRot := nil;
  FNodePart := nil;
  if FMesh <> nil then
  begin
    SetLength(FPartColors, FMesh.PartNames.Count);
    for I := 0 to High(FPartColors) do FPartColors[I] := clNone;
    SetLength(FHiddenParts, FMesh.PartNames.Count);
    SetLength(FHiddenTags, FMesh.FaceNames.Count);
    SetLength(FPartRot, FMesh.PartNames.Count);
    SetLength(FNodePart, FMesh.NodeCount);
    for I := 0 to High(FNodePart) do FNodePart[I] := -1;
    for I := 0 to FMesh.FaceCount - 1 do
    begin
      if (FMesh.Faces[I].Elem >= 0) and (FMesh.Faces[I].Elem < FMesh.ElemCount) then
        PIdx := FMesh.Elems[FMesh.Faces[I].Elem].Part
      else
        PIdx := -1;
      if PIdx >= 0 then
        for K := 0 to 2 do
          if (FMesh.Faces[I].N[K] >= 0) and (FMesh.Faces[I].N[K] < FMesh.NodeCount) then
            FNodePart[FMesh.Faces[I].N[K]] := PIdx;
    end;
  end;
  ClearScalar;
  ClearDisplacement;
  ClearOverlay;
  FSelectedTag := -1;
  FitView;
end;

procedure TPhysicsView3D.SetScalar(const V: array of Double; const Title, AUnit: string);
var
  I: Integer;
begin
  SetLength(FScalar, Length(V));
  FScalarMin := MaxDouble; FScalarMax := -MaxDouble;
  for I := 0 to High(V) do
  begin
    FScalar[I] := V[I];
    FScalarMin := Min(FScalarMin, V[I]);
    FScalarMax := Max(FScalarMax, V[I]);
  end;
  FHasScalar := Length(V) > 0;
  FScalarTitle := Title; FScalarUnit := AUnit;
  Invalidate;
end;

procedure TPhysicsView3D.ClearScalar;
begin
  FScalar := nil;
  FHasScalar := False;
  FScalarTitle := '';
  Invalidate;
end;

procedure TPhysicsView3D.SetLegend(AMin, AMax: Double; const Title, AUnit: string);
begin
  FScalarMin := AMin; FScalarMax := AMax;
  FScalarTitle := Title; FScalarUnit := AUnit;
  Invalidate;
end;

procedure TPhysicsView3D.SetDisplacement(const U: array of Double; Scale: Double);
var
  I: Integer;
begin
  SetLength(FDisp, Length(U));
  for I := 0 to High(U) do FDisp[I] := U[I];
  FDispScale := Scale;
  Invalidate;
end;

procedure TPhysicsView3D.ClearDisplacement;
begin
  FDisp := nil;
  FAnimate := False;
  Invalidate;
end;

procedure TPhysicsView3D.ClearMarks;
begin
  FMarks := nil;
  FRegions := nil;
  Invalidate;
end;

procedure TPhysicsView3D.AddMark(FaceTag: Integer; AColor: TColor; const Arrow: TVector3; AGlyph: Integer);
begin
  SetLength(FMarks, Length(FMarks) + 1);
  FMarks[High(FMarks)].Tag := FaceTag;
  FMarks[High(FMarks)].Color := AColor;
  FMarks[High(FMarks)].Arrow := Arrow;
  FMarks[High(FMarks)].Glyph := AGlyph;
  Invalidate;
end;

procedure TPhysicsView3D.SetPartColor(PartIdx: Integer; AColor: TColor);
begin
  if (PartIdx >= 0) and (PartIdx < Length(FPartColors)) then
  begin
    FPartColors[PartIdx] := AColor;
    Invalidate;
  end;
end;

procedure TPhysicsView3D.SetPartVisible(PartIdx: Integer; AVisible: Boolean);
begin
  if (PartIdx >= 0) and (PartIdx < Length(FHiddenParts)) then
  begin
    FHiddenParts[PartIdx] := not AVisible;
    Invalidate;
  end;
end;

function TPhysicsView3D.IsPartVisible(PartIdx: Integer): Boolean;
begin
  if (PartIdx >= 0) and (PartIdx < Length(FHiddenParts)) then
    Result := not FHiddenParts[PartIdx]
  else
    Result := True;
end;

procedure TPhysicsView3D.SetFaceTagVisible(FaceTag: Integer; AVisible: Boolean);
begin
  if (FaceTag >= 0) and (FaceTag < Length(FHiddenTags)) then
  begin
    FHiddenTags[FaceTag] := not AVisible;
    Invalidate;
  end;
end;

function TPhysicsView3D.IsFaceTagVisible(FaceTag: Integer): Boolean;
begin
  if (FaceTag >= 0) and (FaceTag < Length(FHiddenTags)) then
    Result := not FHiddenTags[FaceTag]
  else
    Result := True;
end;

procedure TPhysicsView3D.ShowAllHidden;
var
  I: Integer;
begin
  for I := 0 to High(FHiddenParts) do FHiddenParts[I] := False;
  for I := 0 to High(FHiddenTags) do FHiddenTags[I] := False;
  Invalidate;
end;

function TPhysicsView3D.HiddenCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FHiddenParts) do if FHiddenParts[I] then Inc(Result);
  for I := 0 to High(FHiddenTags) do if FHiddenTags[I] then Inc(Result);
end;

procedure TPhysicsView3D.SetPartRotation(PartIdx: Integer; const Origin, Axis: TVector3; AngleRad: Double);
var
  L: Double;
begin
  if (PartIdx >= 0) and (PartIdx < Length(FPartRot)) then
  begin
    L := VLength(Axis);
    if L < 1e-12 then Exit;
    FPartRot[PartIdx].Active := True;
    FPartRot[PartIdx].Origin := Origin;
    FPartRot[PartIdx].Axis := VScale(Axis, 1 / L);
    FPartRot[PartIdx].Angle := AngleRad;
  end;
end;

procedure TPhysicsView3D.ClearPartRotations;
var
  I: Integer;
begin
  for I := 0 to High(FPartRot) do FPartRot[I].Active := False;
end;

procedure TPhysicsView3D.ClearOverlay;
begin
  FLines := nil;
  FQuads := nil;
  FHasBox := False;
  Invalidate;
end;

procedure TPhysicsView3D.AddPolyline(const Pts: array of TVector3; const Vals: array of Double);
var
  I, L: Integer;
begin
  if Length(Pts) < 2 then Exit;
  L := Length(FLines);
  SetLength(FLines, L + 1);
  SetLength(FLines[L].Pts, Length(Pts));
  SetLength(FLines[L].Vals, Length(Pts));
  for I := 0 to High(Pts) do
  begin
    FLines[L].Pts[I] := Pts[I];
    if I <= High(Vals) then FLines[L].Vals[I] := Vals[I] else FLines[L].Vals[I] := 0;
  end;
  Invalidate;
end;

procedure TPhysicsView3D.AddQuad(const A, B, C, D: TVector3; Val: Double);
var
  L: Integer;
begin
  L := Length(FQuads);
  if L >= Length(FQuads) then SetLength(FQuads, L + 1);
  FQuads[L].P[0] := A; FQuads[L].P[1] := B; FQuads[L].P[2] := C; FQuads[L].P[3] := D;
  FQuads[L].Val := Val;
end;

procedure TPhysicsView3D.SetDomainBox(const Lo, Hi: TVector3);
begin
  FHasBox := True;
  FBoxLo := Lo; FBoxHi := Hi;
  Invalidate;
end;

function TPhysicsView3D.LineCount: Integer;
begin
  Result := Length(FLines);
end;

function TPhysicsView3D.QuadCount: Integer;
begin
  Result := Length(FQuads);
end;

function TPhysicsView3D.MarkOf(FaceTag: Integer; out M: TFaceMark): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FMarks) do
    if FMarks[I].Tag = FaceTag then
    begin
      M := FMarks[I];
      Exit(True);
    end;
  Result := False;
end;

procedure TPhysicsView3D.FitView;
var
  I: Integer;
  Lo, Hi: TVector3;
begin
  FZoom := 1; FPanX := 0; FPanY := 0;
  if (FMesh = nil) or (FMesh.NodeCount = 0) then
  begin
    FCenter := V3(0, 0, 0); FRadius := 1;
    Invalidate;
    Exit;
  end;
  Lo := FMesh.Nodes[0]; Hi := Lo;
  for I := 1 to FMesh.NodeCount - 1 do
  begin
    Lo := V3(Min(Lo.X, FMesh.Nodes[I].X), Min(Lo.Y, FMesh.Nodes[I].Y), Min(Lo.Z, FMesh.Nodes[I].Z));
    Hi := V3(Max(Hi.X, FMesh.Nodes[I].X), Max(Hi.Y, FMesh.Nodes[I].Y), Max(Hi.Z, FMesh.Nodes[I].Z));
  end;
  FCenter := VScale(VAdd(Lo, Hi), 0.5);
  FRadius := Max(VLength(VSub(Hi, Lo)) / 2, 1e-6);
  Invalidate;
end;

procedure TPhysicsView3D.FitBox(const Lo, Hi: TVector3);
begin
  FZoom := 1; FPanX := 0; FPanY := 0;
  FCenter := VScale(VAdd(Lo, Hi), 0.5);
  FRadius := Max(VLength(VSub(Hi, Lo)) / 2, 1e-6);
  Invalidate;
end;

procedure TPhysicsView3D.Orbit(DYaw, DPitch: Double);
begin
  FYaw := FYaw + DYaw;
  { 90 = de cima, -90 = de baixo }
  FPitch := EnsureRange(FPitch + DPitch, -90, 90);
  Invalidate;
end;

procedure TPhysicsView3D.SetView(Yaw, Pitch: Double);
begin
  FYaw := Yaw; FPitch := Pitch;
  Invalidate;
end;

function TPhysicsView3D.AutoScale(const U: array of Double): Double;
var
  I: Integer;
  M, Size: Double;
  Lo, Hi: TVector3;
begin
  M := 0;
  for I := 0 to Length(U) div 3 - 1 do
    M := Max(M, Sqrt(Sqr(U[3 * I]) + Sqr(U[3 * I + 1]) + Sqr(U[3 * I + 2])));
  if M <= 0 then Exit(0);
  { tamanho do modelo (nao da vista, que pode estar enquadrando outra caixa) }
  Size := 2 * FRadius;
  if (FMesh <> nil) and (FMesh.NodeCount > 0) then
  begin
    Lo := FMesh.Nodes[0]; Hi := Lo;
    for I := 1 to FMesh.NodeCount - 1 do
    begin
      Lo := V3(Min(Lo.X, FMesh.Nodes[I].X), Min(Lo.Y, FMesh.Nodes[I].Y), Min(Lo.Z, FMesh.Nodes[I].Z));
      Hi := V3(Max(Hi.X, FMesh.Nodes[I].X), Max(Hi.Y, FMesh.Nodes[I].Y), Max(Hi.Z, FMesh.Nodes[I].Z));
    end;
    Size := VLength(VSub(Hi, Lo));
  end;
  Result := 0.08 * Size / M;
end;

function TPhysicsView3D.NodePos(I: Integer): TVector3;
var
  S, CA, SA, Dot: Double;
  PIdx: Integer;
  R, U, Cr: TVector3;
begin
  Result := FMesh.Nodes[I];
  if (Length(FDisp) = 3 * FMesh.NodeCount) and (FDispScale <> 0) then
  begin
    S := FDispScale;
    if FAnimate then S := S * Sin(FAnimPhase);
    Result := VAdd(Result, V3(FDisp[3 * I] * S, FDisp[3 * I + 1] * S, FDisp[3 * I + 2] * S));
  end;
  if (I >= 0) and (I < Length(FNodePart)) then
  begin
    PIdx := FNodePart[I];
    if (PIdx >= 0) and (PIdx < Length(FPartRot)) and FPartRot[PIdx].Active then
    begin
      R := VSub(Result, FPartRot[PIdx].Origin);
      U := FPartRot[PIdx].Axis;
      SinCos(FPartRot[PIdx].Angle, SA, CA);
      Dot := VDot(U, R);
      Cr := VCross(U, R);
      Result := VAdd(FPartRot[PIdx].Origin,
        VAdd(VScale(R, CA), VAdd(VScale(Cr, SA), VScale(U, Dot * (1 - CA)))));
    end;
  end;
end;

{ camera: gira em torno de Z (yaw) e inclina (pitch); Z do mundo para cima }
function TPhysicsView3D.Project(const P: TVector3; out Depth: Double): TPoint;
var
  D: TVector3;
  CY, SY, CP, SP, X1, Y1, Z1, Y2, Z2, Sc: Double;
begin
  D := VSub(P, FCenter);
  SinCos(DegToRad(FYaw), SY, CY);
  SinCos(DegToRad(FPitch), SP, CP);
  X1 := CY * D.X - SY * D.Y;
  Y1 := SY * D.X + CY * D.Y;
  Z1 := D.Z;
  Y2 := CP * Y1 - SP * Z1;    { profundidade (para dentro da tela) }
  Z2 := SP * Y1 + CP * Z1;    { altura na tela }
  Depth := Y2;
  Sc := 0.42 * Min(ClientWidth, ClientHeight) / FRadius * FZoom;
  Result.X := Round(ClientWidth / 2 + FPanX + X1 * Sc);
  Result.Y := Round(ClientHeight / 2 + FPanY - Z2 * Sc);
end;

function TPhysicsView3D.ValueColor(V: Double): TColor;
begin
  if FScalarMax > FScalarMin then
    Result := HeatColor((V - FScalarMin) / (FScalarMax - FScalarMin))
  else
    Result := HeatColor(0.5);
end;

{ arestas de contorno e de quina (angulo entre faces > 30 graus) }
procedure TPhysicsView3D.BuildFeatureEdges;
type
  TEdgeRec = record
    Key: Int64;
    Face: Integer;
  end;
var
  E: array of TEdgeRec;
  F, K, A, B, T, I, J, Cnt: Integer;
  N1, N2: TVector3;

  procedure Sort(L, H: Integer);
  var
    X, Y: Integer;
    Pv: Int64;
    Tmp: TEdgeRec;
  begin
    while L < H do
    begin
      Pv := E[(L + H) shr 1].Key; X := L; Y := H;
      repeat
        while E[X].Key < Pv do Inc(X);
        while Pv < E[Y].Key do Dec(Y);
        if X <= Y then
        begin
          Tmp := E[X]; E[X] := E[Y]; E[Y] := Tmp;
          Inc(X); Dec(Y);
        end;
      until X > Y;
      if Y - L < H - X then begin Sort(L, Y); L := X; end
      else begin Sort(X, H); H := Y; end;
    end;
  end;

  procedure AddEdge(P, Q: Integer);
  begin
    SetLength(FFeatureEdges, Length(FFeatureEdges) + 2);
    FFeatureEdges[High(FFeatureEdges) - 1] := P;
    FFeatureEdges[High(FFeatureEdges)] := Q;
  end;

begin
  FFeatureEdges := nil;
  FFeatureMesh := FMesh;
  if (FMesh = nil) or (FMesh.FaceCount = 0) then Exit;
  SetLength(E, 3 * FMesh.FaceCount);
  for F := 0 to FMesh.FaceCount - 1 do
    for K := 0 to 2 do
    begin
      A := FMesh.Faces[F].N[K]; B := FMesh.Faces[F].N[(K + 1) mod 3];
      if A > B then begin T := A; A := B; B := T; end;
      E[3 * F + K].Key := Int64(A) * FMesh.NodeCount + B;
      E[3 * F + K].Face := F;
    end;
  Sort(0, High(E));
  I := 0;
  while I <= High(E) do
  begin
    J := I;
    while (J + 1 <= High(E)) and (E[J + 1].Key = E[I].Key) do Inc(J);
    Cnt := J - I + 1;
    A := E[I].Key div FMesh.NodeCount; B := E[I].Key mod FMesh.NodeCount;
    if Cnt <> 2 then
      AddEdge(A, B)
    else
    begin
      N1 := FMesh.FaceNormal(E[I].Face);
      N2 := FMesh.FaceNormal(E[J].Face);
      if VDot(N1, N2) < Cos(DegToRad(30)) then AddEdge(A, B);
    end;
    I := J + 1;
  end;
end;

procedure TPhysicsView3D.Paint;
var
  C: TCanvas;
  N, F, I, K, V, L, NP, Cnt: Integer;
  Prims: array of TViewPrim;
  D, Shade, T, Avg: Double;
  P3: array[0..2] of TVector3;
  Pts: array[0..2] of TPoint;
  Q4: array[0..3] of TPoint;
  FaceDepth: array of Double;
  Nrm, Ctr, Light, Lo, Hi: TVector3;
  Col: TColor;
  M: TFaceMark;
  R, G, B: Integer;
  Lines: TStringList;
  HasDisp: Boolean;

  procedure SortPrims(Lw, Hg: Integer);
  var
    A, Z: Integer;
    Pv: Double;
    Tmp: TViewPrim;
  begin
    while Lw < Hg do
    begin
      Pv := Prims[(Lw + Hg) shr 1].Depth; A := Lw; Z := Hg;
      repeat
        while Prims[A].Depth > Pv do Inc(A);
        while Pv > Prims[Z].Depth do Dec(Z);
        if A <= Z then
        begin
          Tmp := Prims[A]; Prims[A] := Prims[Z]; Prims[Z] := Tmp;
          Inc(A); Dec(Z);
        end;
      until A > Z;
      if Z - Lw < Hg - A then begin SortPrims(Lw, Z); Lw := A; end
      else begin SortPrims(A, Hg); Hg := Z; end;
    end;
  end;

  procedure AddPrim(ADepth: Double; AKind: Byte; AA, AB: Integer);
  begin
    if NP >= Length(Prims) then SetLength(Prims, NP * 2 + 64);
    Prims[NP].Depth := ADepth; Prims[NP].Kind := AKind;
    Prims[NP].A := AA; Prims[NP].B := AB;
    Inc(NP);
  end;

  { seta com a ponta em Tip, no sentido Dir, comprimento Len (m) }
  procedure Arrow(const Tip, Dir: TVector3; Len: Double; Clr: TColor; W: Integer);
  var
    A, B2: TPoint;
    Dd, Ang: Double;
    E: TVector3;
  begin
    if VLength(Dir) < 1e-30 then Exit;
    E := VSub(Tip, VScale(VNormalize(Dir), Len));
    A := Project(E, Dd); B2 := Project(Tip, Dd);
    C.Pen.Color := Clr; C.Pen.Width := W;
    C.Line(A.X, A.Y, B2.X, B2.Y);
    Ang := ArcTan2(B2.Y - A.Y, B2.X - A.X);
    C.Line(B2.X, B2.Y, Round(B2.X - 8 * Cos(Ang - 0.45)), Round(B2.Y - 8 * Sin(Ang - 0.45)));
    C.Line(B2.X, B2.Y, Round(B2.X - 8 * Cos(Ang + 0.45)), Round(B2.Y - 8 * Sin(Ang + 0.45)));
    C.Pen.Width := 1;
  end;

  procedure BoxEdge(const A, B2: TVector3);
  var
    PA, PB: TPoint;
    Dd: Double;
  begin
    PA := Project(A, Dd); PB := Project(B2, Dd);
    C.Line(PA.X, PA.Y, PB.X, PB.Y);
  end;

  procedure Glyphs(const Mk: TFaceMark);
  var
    Fi, Hits, Step, Seen: Integer;
    Cg, Nf: TVector3;
  begin
    Hits := 0;
    for Fi := 0 to N - 1 do
      if FMesh.Faces[Fi].Tag = Mk.Tag then Inc(Hits);
    if Hits = 0 then Exit;
    Step := Max(1, Hits div 10);
    Seen := 0;
    for Fi := 0 to N - 1 do
    begin
      if FMesh.Faces[Fi].Tag <> Mk.Tag then Continue;
      Inc(Seen);
      if (Seen - 1) mod Step <> 0 then Continue;
      Cg := VScale(VAdd(VAdd(NodePos(FMesh.Faces[Fi].N[0]), NodePos(FMesh.Faces[Fi].N[1])), NodePos(FMesh.Faces[Fi].N[2])), 1 / 3);
      Nf := VNormalize(VCross(VSub(NodePos(FMesh.Faces[Fi].N[1]), NodePos(FMesh.Faces[Fi].N[0])),
        VSub(NodePos(FMesh.Faces[Fi].N[2]), NodePos(FMesh.Faces[Fi].N[0]))));
      if Mk.Glyph = 1 then
        Arrow(Cg, VScale(Nf, -1), 0.09 * FRadius, SuiteRGB(30, 170, 60), 2)
      else
        Arrow(Cg, VScale(Nf, -1), 0.14 * FRadius, Mk.Color, 2);
    end;
  end;

  function RegionPos(const Q: TRegionPoint): TVector3;
  var
    A: Integer;
  begin
    Result := V3(0, 0, 0);
    for A := 0 to Q.NN - 1 do Result := VAdd(Result, VScale(NodePos(Q.N[A]), Q.W[A]));
  end;

  procedure RegionGlyphs;
  var
    M2, A, IA, IB: Integer;
    P0, PA, PB, Nm, At: TVector3;
    S0, S1, SA, SB: TPoint;
    Dd, Ux, Uy, Ln, Hs: Double;
    Clr: TColor;
    Tri: array[0..2] of TPoint;
    K2: Integer;
  begin
    if FMesh = nil then Exit;
    for M2 := 0 to High(FRegions) do
    begin
      if Length(FRegions[M2].Pts) = 0 then Continue;
      { feito em outra malha: os nos nao existem mais }
      if FRegions[M2].Pts[0].N[0] >= FMesh.NodeCount then Continue;
      P0 := FRegions[M2].Pts[0].Pos; IA := 0; IB := 0;
      for A := 0 to High(FRegions[M2].Pts) do
        if VLength(VSub(FRegions[M2].Pts[A].Pos, P0)) > VLength(VSub(FRegions[M2].Pts[IA].Pos, P0)) then IA := A;
      for A := 0 to High(FRegions[M2].Pts) do
        if VLength(VSub(FRegions[M2].Pts[A].Pos, FRegions[M2].Pts[IA].Pos)) >
          VLength(VSub(FRegions[M2].Pts[IB].Pos, FRegions[M2].Pts[IA].Pos)) then IB := A;
      PA := RegionPos(FRegions[M2].Pts[IA]); PB := RegionPos(FRegions[M2].Pts[IB]);
      if FRegions[M2].Glyph = rgForce then Clr := clSuiteDanger else Clr := SuiteRGB(20, 130, 50);
      SA := Project(PA, Dd); SB := Project(PB, Dd);
      C.Pen.Color := Clr; C.Pen.Width := 3; C.Pen.Style := psSolid;
      C.Line(SA.X, SA.Y, SB.X, SB.Y);
      C.Pen.Width := 1;
      Nm := FRegions[M2].Pts[IA].Normal;
      for K2 := 0 to 1 do
      begin
        if (K2 = 1) and (IA = IB) then Break;
        if K2 = 0 then At := PA else At := PB;
        if FRegions[M2].Glyph = rgForce then
        begin
          Arrow(At, FRegions[M2].Dir, 0.25 * FRadius, Clr, 3);
          Continue;
        end;
        { triangulo com a ponta no contato, para fora da peca }
        S0 := Project(At, Dd);
        S1 := Project(VAdd(At, VScale(Nm, 0.2 * FRadius)), Dd);
        Ux := S1.X - S0.X; Uy := S1.Y - S0.Y;
        Ln := Sqrt(Ux * Ux + Uy * Uy);
        if Ln < 1 then begin Ux := 0; Uy := 1; end else begin Ux := Ux / Ln; Uy := Uy / Ln; end;
        Hs := 18;
        C.Brush.Style := bsSolid;
        C.Brush.Color := Clr;
        C.Pen.Color := Clr;
        if FRegions[M2].Glyph = rgPin then
        begin
          Tri[0] := S0;
          Tri[1] := Point(Round(S0.X + Hs * Ux - 0.6 * Hs * Uy), Round(S0.Y + Hs * Uy + 0.6 * Hs * Ux));
          Tri[2] := Point(Round(S0.X + Hs * Ux + 0.6 * Hs * Uy), Round(S0.Y + Hs * Uy - 0.6 * Hs * Ux));
          C.Polygon(Tri);
        end
        else
        begin
          { rolete: circulo encostado na peca }
          S1 := Point(Round(S0.X + 0.5 * Hs * Ux), Round(S0.Y + 0.5 * Hs * Uy));
          C.Brush.Color := clSuiteSurface;
          C.Pen.Width := 2;
          C.Ellipse(S1.X - 8, S1.Y - 8, S1.X + 9, S1.Y + 9);
          C.Pen.Width := 1;
        end;
      end;
      C.Brush.Style := bsClear;
      C.Font.Size := 9;
      C.Font.Color := Clr;
      if FRegions[M2].Glyph = rgForce then
        S1 := Project(VSub(PA, VScale(VNormalize(FRegions[M2].Dir), 0.25 * FRadius)), Dd)
      else
        { embaixo do simbolo, fora do desenho da peca }
        S1 := Point(SA.X - C.TextWidth(FRegions[M2].Text) div 2 - 6, Max(SA.Y, SA.Y + Round(Hs * Uy)) + 14);
      C.TextOut(S1.X + 6, S1.Y - 6, FRegions[M2].Text);
      C.Brush.Style := bsSolid;
    end;
  end;

begin
  C := Canvas;
  C.Brush.Color := clSuiteSurface;
  C.FillRect(ClientRect);
  if ((FMesh = nil) or (FMesh.FaceCount = 0)) and (Length(FLines) = 0) then
  begin
    C.Font.Color := clSuiteMuted;
    C.Font.Size := 11;
    if FMessage <> '' then C.TextOut(24, 24, FMessage)
    else C.TextOut(24, 24, 'Sem malha. Adicione peças e gere a malha.');
    Exit;
  end;
  { so linhas (trajetoria da CNC): nao ha malha }
  if FMesh = nil then N := 0 else N := FMesh.FaceCount;
  HasDisp := (N > 0) and (Length(FDisp) = 3 * FMesh.NodeCount) and (FDispScale <> 0);
  SetLength(FaceDepth, N); SetLength(FProj, 3 * N); SetLength(FVisible, N);
  Light := VNormalize(V3(-0.3, -0.6, 0.75));
  NP := 0;
  Prims := nil;
  for F := 0 to N - 1 do
  begin
    if not IsFaceTagVisible(FMesh.Faces[F].Tag) then
    begin
      FVisible[F] := False;
      Continue;
    end;
    if (FMesh.Faces[F].Elem >= 0) and (FMesh.Faces[F].Elem < FMesh.ElemCount) and
       not IsPartVisible(FMesh.Elems[FMesh.Faces[F].Elem].Part) then
    begin
      FVisible[F] := False;
      Continue;
    end;
    Avg := 0;
    for K := 0 to 2 do
    begin
      P3[K] := NodePos(FMesh.Faces[F].N[K]);
      FProj[3 * F + K] := Project(P3[K], D);
      Avg := Avg + D;
    end;
    FaceDepth[F] := Avg / 3;
    { descarta faces de costas (normal para longe da camera) }
    FVisible[F] := (FProj[3 * F + 1].X - FProj[3 * F].X) * (FProj[3 * F + 2].Y - FProj[3 * F].Y) -
                   (FProj[3 * F + 1].Y - FProj[3 * F].Y) * (FProj[3 * F + 2].X - FProj[3 * F].X) < 0;
    if FVisible[F] then AddPrim(FaceDepth[F], 0, F, 0);
  end;
  { segmentos das linhas de corrente }
  for L := 0 to High(FLines) do
    for I := 0 to High(FLines[L].Pts) - 1 do
    begin
      Project(FLines[L].Pts[I], D); Avg := D;
      Project(FLines[L].Pts[I + 1], D);
      AddPrim((Avg + D) / 2, 1, L, I);
    end;
  { celulas do corte }
  for I := 0 to High(FQuads) do
  begin
    Avg := 0;
    for K := 0 to 3 do
    begin
      Project(FQuads[I].P[K], D);
      Avg := Avg + D;
    end;
    AddPrim(Avg / 4, 2, I, 0);
  end;
  if NP > 1 then SortPrims(0, NP - 1);
  { caixa do dominio, atras de tudo }
  if FHasBox then
  begin
    C.Pen.Color := clSuiteFaint;
    C.Pen.Style := psDash;
    Lo := FBoxLo; Hi := FBoxHi;
    BoxEdge(V3(Lo.X, Lo.Y, Lo.Z), V3(Hi.X, Lo.Y, Lo.Z)); BoxEdge(V3(Lo.X, Hi.Y, Lo.Z), V3(Hi.X, Hi.Y, Lo.Z));
    BoxEdge(V3(Lo.X, Lo.Y, Hi.Z), V3(Hi.X, Lo.Y, Hi.Z)); BoxEdge(V3(Lo.X, Hi.Y, Hi.Z), V3(Hi.X, Hi.Y, Hi.Z));
    BoxEdge(V3(Lo.X, Lo.Y, Lo.Z), V3(Lo.X, Hi.Y, Lo.Z)); BoxEdge(V3(Hi.X, Lo.Y, Lo.Z), V3(Hi.X, Hi.Y, Lo.Z));
    BoxEdge(V3(Lo.X, Lo.Y, Hi.Z), V3(Lo.X, Hi.Y, Hi.Z)); BoxEdge(V3(Hi.X, Lo.Y, Hi.Z), V3(Hi.X, Hi.Y, Hi.Z));
    BoxEdge(V3(Lo.X, Lo.Y, Lo.Z), V3(Lo.X, Lo.Y, Hi.Z)); BoxEdge(V3(Hi.X, Lo.Y, Lo.Z), V3(Hi.X, Lo.Y, Hi.Z));
    BoxEdge(V3(Lo.X, Hi.Y, Lo.Z), V3(Lo.X, Hi.Y, Hi.Z)); BoxEdge(V3(Hi.X, Hi.Y, Lo.Z), V3(Hi.X, Hi.Y, Hi.Z));
    C.Pen.Style := psSolid;
  end;
  SetLength(FOrder, N);
  Cnt := 0;
  C.Pen.Style := psSolid;
  for I := 0 to NP - 1 do
    case Prims[I].Kind of
      0:
        begin
          F := Prims[I].A;
          FOrder[Cnt] := F; Inc(Cnt);
          for K := 0 to 2 do
          begin
            Pts[K] := FProj[3 * F + K];
            P3[K] := NodePos(FMesh.Faces[F].N[K]);
          end;
          Nrm := VNormalize(VCross(VSub(P3[1], P3[0]), VSub(P3[2], P3[0])));
          Shade := 0.6 + 0.4 * Abs(VDot(Nrm, Light));
          if FHasScalar and (Length(FScalar) = FMesh.NodeCount) then
          begin
            T := 0; V := 0;
            for K := 0 to 5 do
              if FMesh.Faces[F].N[K] >= 0 then
              begin
                T := T + FScalar[FMesh.Faces[F].N[K]];
                Inc(V);
              end;
            Col := ValueColor(T / Max(V, 1));
            Shade := 0.8 + 0.2 * Abs(VDot(Nrm, Light));
          end
          else if MarkOf(FMesh.Faces[F].Tag, M) and (M.Glyph = 0) then
            Col := M.Color
          else if (FMesh.Faces[F].Elem >= 0) and (FMesh.Faces[F].Elem < FMesh.ElemCount) and
                  (FMesh.Elems[FMesh.Faces[F].Elem].Part >= 0) and
                  (FMesh.Elems[FMesh.Faces[F].Elem].Part < Length(FPartColors)) and
                  (FPartColors[FMesh.Elems[FMesh.Faces[F].Elem].Part] <> clNone) then
            Col := FPartColors[FMesh.Elems[FMesh.Faces[F].Elem].Part]
          else
            Col := FBodyColor;
          if FMesh.Faces[F].Tag = FSelectedTag then Col := SuiteMix(Col, clSuitePrimary, 0.55);
          R := Round(Red(Col) * Shade); G := Round(Green(Col) * Shade); B := Round(Blue(Col) * Shade);
          C.Brush.Color := RGBToColor(Min(R, 255), Min(G, 255), Min(B, 255));
          if FMesh.FaceCount < 6000 then C.Pen.Color := SuiteMix(C.Brush.Color, clBlack, 0.14)
          else C.Pen.Color := C.Brush.Color;
          C.Pen.Width := 1;
          C.Polygon(Pts);
        end;
      1:
        begin
          L := Prims[I].A; K := Prims[I].B;
          Pts[0] := Project(FLines[L].Pts[K], D);
          Pts[1] := Project(FLines[L].Pts[K + 1], D);
          C.Pen.Color := ValueColor((FLines[L].Vals[K] + FLines[L].Vals[K + 1]) / 2);
          C.Pen.Width := 2;
          C.Line(Pts[0].X, Pts[0].Y, Pts[1].X, Pts[1].Y);
          C.Pen.Width := 1;
        end;
      2:
        begin
          K := Prims[I].A;
          for V := 0 to 3 do Q4[V] := Project(FQuads[K].P[V], D);
          Col := ValueColor(FQuads[K].Val);
          C.Brush.Color := Col;
          C.Pen.Color := Col;
          C.Pen.Width := 1;
          C.Polygon(Q4);
        end;
    end;
  SetLength(FOrder, Cnt);
  { contorno da forma nao deformada, por cima (tracejado) }
  if HasDisp and FShowUndeformed then
  begin
    if FFeatureMesh <> FMesh then BuildFeatureEdges;
    C.Pen.Color := SuiteRGB(90, 100, 115);
    C.Pen.Style := psDot;
    C.Pen.Width := 1;
    I := 0;
    while I < High(FFeatureEdges) do
    begin
      BoxEdge(FMesh.Nodes[FFeatureEdges[I]], FMesh.Nodes[FFeatureEdges[I + 1]]);
      Inc(I, 2);
    end;
    C.Pen.Style := psSolid;
  end;
  { simbolos de fixacao, pressao e forca }
  for I := 0 to High(FMarks) do
  begin
    if FMarks[I].Glyph in [1, 2] then Glyphs(FMarks[I]);
    if VLength(FMarks[I].Arrow) > 0 then
    begin
      Ctr := V3(0, 0, 0); V := 0;
      for F := 0 to N - 1 do
        if FMesh.Faces[F].Tag = FMarks[I].Tag then
        begin
          Ctr := VAdd(Ctr, VScale(VAdd(VAdd(NodePos(FMesh.Faces[F].N[0]), NodePos(FMesh.Faces[F].N[1])), NodePos(FMesh.Faces[F].N[2])), 1 / 3));
          Inc(V);
        end;
      if V > 0 then Arrow(VScale(Ctr, 1 / V), FMarks[I].Arrow, 0.25 * FRadius, clSuiteDanger, 3);
    end;
  end;
  RegionGlyphs;
  { eixos }
  Ctr := FCenter;
  C.Font.Size := 8;
  for K := 0 to 2 do
  begin
    case K of
      0: begin Nrm := V3(1, 0, 0); Col := clSuiteAxisX; end;
      1: begin Nrm := V3(0, 1, 0); Col := clSuiteAxisY; end;
      else begin Nrm := V3(0, 0, 1); Col := clSuiteAxisZ; end;
    end;
    Pts[0] := Project(Ctr, D);
    Pts[1] := Project(VAdd(Ctr, VScale(Nrm, FRadius * 0.15)), D);
    { eixo de 36 px no canto, encurtado pela perspectiva da camera }
    D := (Pts[1].X - Pts[0].X) / Max(1e-9, 0.15 * 0.42 * Min(ClientWidth, ClientHeight) * FZoom);
    T := (Pts[1].Y - Pts[0].Y) / Max(1e-9, 0.15 * 0.42 * Min(ClientWidth, ClientHeight) * FZoom);
    C.Pen.Color := Col; C.Pen.Width := 2;
    C.Line(40, ClientHeight - 40, 40 + Round(36 * D), ClientHeight - 40 + Round(36 * T));
    C.Font.Color := Col;
    C.Brush.Style := bsClear;
    C.TextOut(36 + Round(46 * D), ClientHeight - 47 + Round(46 * T), Chr(Ord('X') + K));
  end;
  C.Pen.Width := 1;
  C.Brush.Style := bsSolid;
  if FHasScalar or (FScalarTitle <> '') then DrawLegend(C);
  if FHelpText <> '' then
  begin
    C.Font.Color := clSuiteMuted; C.Font.Size := 9; C.Font.Style := [];
    C.Brush.Style := bsClear;
    C.TextOut(Max(4, (ClientWidth - C.TextWidth(FHelpText)) div 2), ClientHeight - 22, FHelpText);
    C.Brush.Style := bsSolid;
  end;
  if FMessage <> '' then
  begin
    C.Font.Color := clSuiteText; C.Font.Size := 9;
    C.Brush.Style := bsClear;
    Lines := TStringList.Create;
    try
      Lines.Text := StringReplace(FMessage, #13#10, #10, [rfReplaceAll]);
      for I := 0 to Lines.Count - 1 do C.TextOut(14, 10 + I * 16, Lines[I]);
    finally
      Lines.Free;
    end;
    C.Brush.Style := bsSolid;
  end;
end;

procedure TPhysicsView3D.DrawLegend(C: TCanvas);
const
  TICKS = 10;
var
  X, Y, H, I: Integer;
  V: Double;
  Title: string;
begin
  H := Min(300, ClientHeight - 90);
  X := ClientWidth - 130; Y := 48;
  C.Font.Size := 8;
  C.Font.Color := clSuiteText;
  C.Brush.Style := bsClear;
  Title := FScalarTitle;
  if FScalarUnit <> '' then Title := Title + ' (' + FScalarUnit + ')';
  C.Font.Style := [fsBold];
  C.TextOut(Max(4, Min(X - 24, ClientWidth - 6 - C.TextWidth(Title))), Y - 26, Title);
  C.Font.Style := [];
  for I := 0 to H - 1 do
  begin
    C.Pen.Color := HeatColor(1 - I / H);
    C.Line(X, Y + I, X + 20, Y + I);
  end;
  C.Pen.Color := clSuiteBorder;
  C.Brush.Style := bsClear;
  C.Rectangle(X, Y, X + 20, Y + H);
  for I := 0 to TICKS do
  begin
    V := FScalarMax - (FScalarMax - FScalarMin) * I / TICKS;
    C.Line(X + 20, Y + Round(H * I / TICKS), X + 24, Y + Round(H * I / TICKS));
    { resto de conta perto de zero }
    if Abs(V) < 1e-12 * Max(Abs(FScalarMax), Abs(FScalarMin)) then V := 0;
    C.TextOut(X + 27, Y + Round(H * I / TICKS) - 7, LegendLabel(V));
  end;
  C.Brush.Style := bsSolid;
end;

procedure TPhysicsView3D.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocus;
  FDown := True; FDownBtn := Button;
  FDownPt := Point(X, Y); FLastPt := FDownPt;
  FMoved := False;
end;

procedure TPhysicsView3D.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if not FDown then Exit;
  if Abs(X - FDownPt.X) + Abs(Y - FDownPt.Y) > 3 then FMoved := True;
  if FDownBtn = mbLeft then
  begin
    Orbit((X - FLastPt.X) * 0.5, (Y - FLastPt.Y) * 0.5);
  end
  else
  begin
    FPanX := FPanX + (X - FLastPt.X);
    FPanY := FPanY + (Y - FLastPt.Y);
  end;
  FLastPt := Point(X, Y);
  Invalidate;
end;

function PointInTri2(P, A, B, C: TPoint): Boolean;
var
  D1, D2, D3: Int64;
begin
  D1 := Int64(B.X - A.X) * (P.Y - A.Y) - Int64(B.Y - A.Y) * (P.X - A.X);
  D2 := Int64(C.X - B.X) * (P.Y - B.Y) - Int64(C.Y - B.Y) * (P.X - B.X);
  D3 := Int64(A.X - C.X) * (P.Y - C.Y) - Int64(A.Y - C.Y) * (P.X - C.X);
  Result := ((D1 >= 0) and (D2 >= 0) and (D3 >= 0)) or ((D1 <= 0) and (D2 <= 0) and (D3 <= 0));
end;

procedure TPhysicsView3D.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I, F, Hit: Integer;
  D, L1, L2: Double;
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDown := False;
  if FMoved or (Button <> mbLeft) or (FMesh = nil) or (Length(FProj) <> 3 * FMesh.FaceCount) then Exit;
  { a face mais a frente e a ultima pintada que contem o ponto }
  Hit := -1;
  for I := High(FOrder) downto 0 do
  begin
    F := FOrder[I];
    if FVisible[F] and PointInTri2(Point(X, Y), FProj[3 * F], FProj[3 * F + 1], FProj[3 * F + 2]) then
    begin
      Hit := F;
      Break;
    end;
  end;
  if Hit < 0 then Exit;
  FSelectedTag := FMesh.Faces[Hit].Tag;
  { projecao paralela: as proporcoes na tela sao as da face }
  D := Double(FProj[3 * Hit + 1].X - FProj[3 * Hit].X) * (FProj[3 * Hit + 2].Y - FProj[3 * Hit].Y) -
    Double(FProj[3 * Hit + 2].X - FProj[3 * Hit].X) * (FProj[3 * Hit + 1].Y - FProj[3 * Hit].Y);
  if D <> 0 then
  begin
    L1 := (Double(X - FProj[3 * Hit].X) * (FProj[3 * Hit + 2].Y - FProj[3 * Hit].Y) -
      Double(FProj[3 * Hit + 2].X - FProj[3 * Hit].X) * (Y - FProj[3 * Hit].Y)) / D;
    L2 := (Double(FProj[3 * Hit + 1].X - FProj[3 * Hit].X) * (Y - FProj[3 * Hit].Y) -
      Double(X - FProj[3 * Hit].X) * (FProj[3 * Hit + 1].Y - FProj[3 * Hit].Y)) / D;
  end
  else begin L1 := 1 / 3; L2 := 1 / 3; end;
  FPickedPoint := VAdd(VAdd(VScale(FMesh.Nodes[FMesh.Faces[Hit].N[0]], 1 - L1 - L2),
    VScale(FMesh.Nodes[FMesh.Faces[Hit].N[1]], L1)), VScale(FMesh.Nodes[FMesh.Faces[Hit].N[2]], L2));
  Invalidate;
  if Assigned(FOnPickFace) and (FSelectedTag >= 0) then
    FOnPickFace(Self, FSelectedTag, FMesh.FaceNames[FSelectedTag]);
end;

function TPhysicsView3D.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  if WheelDelta > 0 then FZoom := FZoom * 1.15 else FZoom := FZoom / 1.15;
  FZoom := EnsureRange(FZoom, 0.05, 50);
  Invalidate;
  Result := True;
end;

end.
