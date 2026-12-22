unit makepcb_board3d;

{ Vista 3D da placa (MakePCB e LaserPCB): monta a cena a partir do
  documento - placa com mascara, cobre (trilhas, areas e pads), furos,
  serigrafia dos footprints e um corpo 3D simples para cada tipo de
  componente (TMPBodyKind). Sem LCL: o desenho fica com o renderizador
  por software do MultiCAD (multicad_softrender).

  Eixos do mundo (os do MultiCAD, Y para cima):
    X = X da placa, Y = altura, Z = -Y da placa
  assim a vista Superior mostra a placa como no editor 2D. A face Top da
  placa fica em Y = espessura; componentes virados (Bottom) ficam abaixo
  de Y = 0. Alturas dos corpos sao tipicas do encapsulamento, so para
  visualizar a montagem. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Contnrs, multicad_types, multicad_mesh, makepcb_model;

type
  TMPBoardFinish = (bfGreen, bfBlue, bfBlack, bfRed, bfWhite, bfBareCopper);

  TMPBoard3DPart = class
  public
    Mesh: TCadMesh;
    Color: LongWord;      { $00RRGGBB }
    Alpha: Double;
    destructor Destroy; override;
  end;

  TMPBoard3DLine = record
    A, B: TCadVec3;
    Color: LongWord;
  end;

  { primitiva de um corpo de componente, como foi pedida: a exportacao 3D
    (makepcb_export3d) monta solidos exatos com ela, sem partir da malha }
  TMPBoard3DPrimKind = (bpBox, bpCylinder, bpHCylinder);
  TMPBoard3DPrim = record
    Kind: TMPBoard3DPrimKind;
    Comp: Integer;                { indice do componente no documento }
    Color: LongWord;
    Alpha: Double;
    X1, Y1, X2, Y2, R: Double;    { placa, mm; cilindro vertical: centro X1,Y1 }
    Z1, Z2: Double;               { altura; cilindro deitado: eixo em Z1 }
  end;

  TMPBoard3DScene = class
  private
    FComp: Integer;
    procedure AddPrim(AKind: TMPBoard3DPrimKind; AColor: LongWord; AAlpha,
      X1, Y1, X2, Y2, R, Z1, Z2: Double);
  private
    FParts: TObjectList;
    FPrim: Integer;
    FThick: Double;
    function PartFor(AColor: LongWord; AAlpha: Double = 1): TMPBoard3DPart;
    function NextName: string;
    procedure AddMesh(M: TCadMesh; AColor: LongWord; AAlpha: Double = 1);
    procedure AddLine(const A, B: TCadVec3; AColor: LongWord);
  public
    Lines: array of TMPBoard3DLine;
    Prims: array of TMPBoard3DPrim;    { so os corpos dos componentes }
    PrimCount: Integer;
    MaskColor, TrackColor, PadColor: LongWord;
    Bounds: TCadBox3;
    BoardW, BoardH: Double;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function PartCount: Integer;
    function Part(I: Integer): TMPBoard3DPart;
    { altura (Y do mundo) de um ponto a H mm da face do lado indicado }
    function SideY(Bottom: Boolean; H: Double): Double;
    { primitivas em coordenadas da placa (mm); H1/H2 = alturas a partir da face }
    procedure Box(AColor: LongWord; X1, Y1, X2, Y2: Double; Bottom: Boolean; H1, H2: Double;
      AAlpha: Double = 1);
    procedure Cyl(AColor: LongWord; CX, CY, R: Double; Bottom: Boolean; H1, H2: Double;
      AAlpha: Double = 1);
    procedure HCyl(AColor: LongWord; X1, Y1, X2, Y2, R: Double; Bottom: Boolean; HC: Double);
    procedure FlatPoly(AColor: LongWord; const P: TMPPoints; Bottom: Boolean; H: Double);
    procedure Build(Doc: TMPDocument; Finish: TMPBoardFinish);
  end;

const
  MP_BOARD_THICKNESS = 1.6;
  MP_FINISH_NAMES: array[TMPBoardFinish] of string = ('Mascara verde', 'Mascara azul',
    'Mascara preta', 'Mascara vermelha', 'Mascara branca', 'Cobre nu (laser / caseira)');

function MPMaskColor(F: TMPBoardFinish): LongWord;
function MPRGBScale(C: LongWord; F: Double): LongWord;
function MPRGBMix(A, B: LongWord; T: Double): LongWord;

implementation

const
  COL_COPPER = $C87533;
  COL_GOLD = $D9B44A;
  COL_PIN = $C8CCD0;      { estanho / niquel dos terminais }
  COL_HOLE = $141414;
  COL_FR4 = $C9B98B;
  COL_BLACK = $262626;

function MPRGBScale(C: LongWord; F: Double): LongWord;
var
  R, G, B: Integer;
begin
  R := EnsureRange(Round(((C shr 16) and $FF) * F), 0, 255);
  G := EnsureRange(Round(((C shr 8) and $FF) * F), 0, 255);
  B := EnsureRange(Round((C and $FF) * F), 0, 255);
  Result := LongWord(R shl 16 or G shl 8 or B);
end;

function MPRGBMix(A, B: LongWord; T: Double): LongWord;
var
  K: Integer;
  CA, CB: Integer;
begin
  Result := 0;
  for K := 0 to 2 do
  begin
    CA := (A shr (K * 8)) and $FF;
    CB := (B shr (K * 8)) and $FF;
    Result := Result or (LongWord(EnsureRange(Round(CA + (CB - CA) * T), 0, 255)) shl (K * 8));
  end;
end;

function MPMaskColor(F: TMPBoardFinish): LongWord;
begin
  case F of
    bfBlue: Result := $1F3F9A;
    bfBlack: Result := $1C1C1C;
    bfRed: Result := $A81E1E;
    bfWhite: Result := $E6E6E6;
    bfBareCopper: Result := COL_FR4;
  else Result := $1E6B35;
  end;
end;

destructor TMPBoard3DPart.Destroy;
begin
  Mesh.Free;
  inherited Destroy;
end;

constructor TMPBoard3DScene.Create;
begin
  inherited Create;
  FParts := TObjectList.Create(True);
  FThick := MP_BOARD_THICKNESS;
  Bounds := BoxEmpty;
  FComp := -1;
end;

destructor TMPBoard3DScene.Destroy;
begin
  FParts.Free;
  inherited Destroy;
end;

procedure TMPBoard3DScene.Clear;
begin
  FParts.Clear;
  Lines := nil;
  Prims := nil;
  PrimCount := 0;
  FComp := -1;
  Bounds := BoxEmpty;
  FPrim := 0;
end;

procedure TMPBoard3DScene.AddPrim(AKind: TMPBoard3DPrimKind; AColor: LongWord; AAlpha,
  X1, Y1, X2, Y2, R, Z1, Z2: Double);
begin
  if FComp < 0 then Exit;
  if PrimCount = Length(Prims) then SetLength(Prims, Max(64, PrimCount * 2));
  Prims[PrimCount].Kind := AKind;
  Prims[PrimCount].Comp := FComp;
  Prims[PrimCount].Color := AColor;
  Prims[PrimCount].Alpha := AAlpha;
  Prims[PrimCount].X1 := X1;
  Prims[PrimCount].Y1 := Y1;
  Prims[PrimCount].X2 := X2;
  Prims[PrimCount].Y2 := Y2;
  Prims[PrimCount].R := R;
  Prims[PrimCount].Z1 := Z1;
  Prims[PrimCount].Z2 := Z2;
  Inc(PrimCount);
end;

function TMPBoard3DScene.PartCount: Integer;
begin
  Result := FParts.Count;
end;

function TMPBoard3DScene.Part(I: Integer): TMPBoard3DPart;
begin
  Result := TMPBoard3DPart(FParts[I]);
end;

function TMPBoard3DScene.PartFor(AColor: LongWord; AAlpha: Double): TMPBoard3DPart;
var
  I: Integer;
begin
  { cada cor vira blocos de ate 240 faces: a malha procura o nome da face a
    cada inclusao, e um bloco unico deixaria a montagem quadratica }
  for I := FParts.Count - 1 downto 0 do
  begin
    Result := TMPBoard3DPart(FParts[I]);
    if (Result.Color = AColor) and SameValue(Result.Alpha, AAlpha) and
      (Result.Mesh.FaceCount < 240) then Exit;
  end;
  Result := TMPBoard3DPart.Create;
  Result.Color := AColor;
  Result.Alpha := AAlpha;
  Result.Mesh := TCadMesh.Create;
  FParts.Add(Result);
end;

function TMPBoard3DScene.NextName: string;
begin
  Inc(FPrim);
  Result := 'p' + IntToStr(FPrim);
end;

procedure TMPBoard3DScene.AddMesh(M: TCadMesh; AColor: LongWord; AAlpha: Double);
var
  I: Integer;
begin
  try
    for I := 0 to M.VertCount - 1 do BoxAdd(Bounds, M.Verts[I]);
    PartFor(AColor, AAlpha).Mesh.Append(M);
  finally
    M.Free;
  end;
end;

procedure TMPBoard3DScene.AddLine(const A, B: TCadVec3; AColor: LongWord);
var
  N: Integer;
begin
  N := Length(Lines);
  SetLength(Lines, N + 1);
  Lines[N].A := A;
  Lines[N].B := B;
  Lines[N].Color := AColor;
end;

function TMPBoard3DScene.SideY(Bottom: Boolean; H: Double): Double;
begin
  if Bottom then Result := -H else Result := FThick + H;
end;

procedure TMPBoard3DScene.Box(AColor: LongWord; X1, Y1, X2, Y2: Double; Bottom: Boolean;
  H1, H2: Double; AAlpha: Double);
var
  A, B: Double;
begin
  if (Abs(X2 - X1) < 1e-4) or (Abs(Y2 - Y1) < 1e-4) or (Abs(H2 - H1) < 1e-4) then Exit;
  A := SideY(Bottom, H1);
  B := SideY(Bottom, H2);
  AddPrim(bpBox, AColor, AAlpha, Min(X1, X2), Min(Y1, Y2), Max(X1, X2), Max(Y1, Y2), 0,
    Min(A, B), Max(A, B));
  AddMesh(CadMakeBox(V3(Min(X1, X2), Min(A, B), -Max(Y1, Y2)),
    V3(Max(X1, X2), Max(A, B), -Min(Y1, Y2)), NextName), AColor, AAlpha);
end;

procedure TMPBoard3DScene.Cyl(AColor: LongWord; CX, CY, R: Double; Bottom: Boolean;
  H1, H2: Double; AAlpha: Double);
var
  A, B: Double;
  Seg: Integer;
begin
  if (R < 1e-4) or (Abs(H2 - H1) < 1e-4) then Exit;
  A := Min(SideY(Bottom, H1), SideY(Bottom, H2));
  B := Max(SideY(Bottom, H1), SideY(Bottom, H2));
  AddPrim(bpCylinder, AColor, AAlpha, CX, CY, CX, CY, R, A, B);
  if R > 3 then Seg := 32 else if R > 1 then Seg := 20 else Seg := 12;
  AddMesh(CadMakeCylinder(V3(CX, A, -CY), V3(0, 1, 0), R, B - A, NextName, Seg), AColor, AAlpha);
end;

procedure TMPBoard3DScene.HCyl(AColor: LongWord; X1, Y1, X2, Y2, R: Double; Bottom: Boolean; HC: Double);
var
  L: Double;
  Seg: Integer;
begin
  L := Hypot(X2 - X1, Y2 - Y1);
  if (L < 1e-4) or (R < 1e-4) then Exit;
  AddPrim(bpHCylinder, AColor, 1, X1, Y1, X2, Y2, R, SideY(Bottom, HC), SideY(Bottom, HC));
  if R > 3 then Seg := 28 else if R > 1 then Seg := 18 else Seg := 10;
  AddMesh(CadMakeCylinder(V3(X1, SideY(Bottom, HC), -Y1), V3((X2 - X1) / L, 0, -(Y2 - Y1) / L),
    R, L, NextName, Seg), AColor);
end;

{ poligono plano (areas de cobre) por recorte de orelhas }
procedure TMPBoard3DScene.FlatPoly(AColor: LongWord; const P: TMPPoints; Bottom: Boolean; H: Double);
var
  M: TCadMesh;
  Idx: array of Integer;
  N, I, J, K, Guard, IA, IB, IC: Integer;
  Area, Y: Double;
  Ear: Boolean;
  Face: Integer;

  function Cr(const O, A, B: TMPPoint): Double;
  begin
    Result := (A.X - O.X) * (B.Y - O.Y) - (A.Y - O.Y) * (B.X - O.X);
  end;

  function Inside(const Q, A, B, C: TMPPoint): Boolean;
  begin
    Result := (Cr(A, B, Q) >= 0) and (Cr(B, C, Q) >= 0) and (Cr(C, A, Q) >= 0);
  end;

  procedure Tri(A, B, C: Integer);
  var
    PA, PB, PC: TCadVec3;
  begin
    PA := V3(P[A].X, Y, -P[A].Y);
    PB := V3(P[B].X, Y, -P[B].Y);
    PC := V3(P[C].X, Y, -P[C].Y);
    { placa no plano XZ com Z = -Y: anti-horario na placa e horario visto de
      cima; a ordem B, A garante a normal para +Y (ou -Y embaixo) }
    if Bottom then M.AddTriP(PA, PB, PC, Face) else M.AddTriP(PB, PA, PC, Face);
  end;

begin
  N := Length(P);
  if N < 3 then Exit;
  Area := 0;
  for I := 0 to N - 1 do
    Area := Area + P[I].X * P[(I + 1) mod N].Y - P[(I + 1) mod N].X * P[I].Y;
  SetLength(Idx, N);
  for I := 0 to N - 1 do
    if Area >= 0 then Idx[I] := I else Idx[I] := N - 1 - I;
  Y := SideY(Bottom, H);
  M := TCadMesh.Create;
  if Bottom then Face := M.AddPlaneFace(NextName, V3(0, Y, 0), V3(0, -1, 0))
  else Face := M.AddPlaneFace(NextName, V3(0, Y, 0), V3(0, 1, 0));
  Guard := 0;
  while (Length(Idx) > 3) and (Guard < 10 * N) do
  begin
    Inc(Guard);
    Ear := False;
    for I := 0 to High(Idx) do
    begin
      IA := Idx[(I + High(Idx)) mod Length(Idx)];
      IB := Idx[I];
      IC := Idx[(I + 1) mod Length(Idx)];
      if Cr(P[IA], P[IB], P[IC]) <= 1e-9 then Continue;
      Ear := True;
      for J := 0 to High(Idx) do
      begin
        K := Idx[J];
        if (K = IA) or (K = IB) or (K = IC) then Continue;
        if Inside(P[K], P[IA], P[IB], P[IC]) then begin Ear := False; Break; end;
      end;
      if Ear then
      begin
        Tri(IA, IB, IC);
        for J := I to High(Idx) - 1 do Idx[J] := Idx[J + 1];
        SetLength(Idx, Length(Idx) - 1);
        Break;
      end;
    end;
    if not Ear then Break;   { poligono degenerado: para sem travar }
  end;
  if Length(Idx) = 3 then Tri(Idx[0], Idx[1], Idx[2]);
  if M.TriCount = 0 then M.Free else AddMesh(M, AColor);
end;

procedure TMPBoard3DScene.Build(Doc: TMPDocument; Finish: TMPBoardFinish);
var
  Mask, TrackC, PadC, SilkC: LongWord;
  I, J, K: Integer;
  C: TMPComponent;
  FP: TMPFootprint;
  T: TMPTrack;
  A: TMPArea;
  Pt: TMPPoint;
  W, H, R: Double;
  Bot: Boolean;

  function OnBottom(L: TMPLayer): Boolean;
  begin
    Result := L = mlBottomCopper;
  end;

  procedure PadShape(Col: LongWord; Cx, Cy, PW, PH: Double; Shape: TMPPadShape; Bottom: Boolean; Hh: Double);
  var
    D: Double;
  begin
    case Shape of
      psRound: Cyl(Col, Cx, Cy, Min(PW, PH) / 2, Bottom, Hh - 0.035, Hh);
      psSquare: Box(Col, Cx - PW / 2, Cy - PH / 2, Cx + PW / 2, Cy + PH / 2, Bottom, Hh - 0.035, Hh);
    else
      begin
        { oblongo: retangulo central e duas pontas redondas }
        D := Min(PW, PH);
        if PW >= PH then
        begin
          Box(Col, Cx - (PW - D) / 2, Cy - D / 2, Cx + (PW - D) / 2, Cy + D / 2, Bottom, Hh - 0.035, Hh);
          Cyl(Col, Cx - (PW - D) / 2, Cy, D / 2, Bottom, Hh - 0.035, Hh);
          Cyl(Col, Cx + (PW - D) / 2, Cy, D / 2, Bottom, Hh - 0.035, Hh);
        end
        else
        begin
          Box(Col, Cx - D / 2, Cy - (PH - D) / 2, Cx + D / 2, Cy + (PH - D) / 2, Bottom, Hh - 0.035, Hh);
          Cyl(Col, Cx, Cy - (PH - D) / 2, D / 2, Bottom, Hh - 0.035, Hh);
          Cyl(Col, Cx, Cy + (PH - D) / 2, D / 2, Bottom, Hh - 0.035, Hh);
        end;
      end;
    end;
  end;

  procedure Track(TT: TMPTrack; Col: LongWord);
  var
    Q: Integer;
    DX, DY, L, NX, NY, HW: Double;
    Poly: TMPPoints;
    Bt: Boolean;
  begin
    Bt := OnBottom(TT.Layer);
    HW := TT.Width / 2;
    for Q := 0 to High(TT.Points) do
    begin
      Cyl(Col, TT.Points[Q].X, TT.Points[Q].Y, HW, Bt, 0, 0.035);
      if Q = 0 then Continue;
      DX := TT.Points[Q].X - TT.Points[Q - 1].X;
      DY := TT.Points[Q].Y - TT.Points[Q - 1].Y;
      L := Hypot(DX, DY);
      if L < 1e-6 then Continue;
      NX := -DY / L * HW;
      NY := DX / L * HW;
      SetLength(Poly, 4);
      Poly[0] := MPPoint(TT.Points[Q - 1].X + NX, TT.Points[Q - 1].Y + NY);
      Poly[1] := MPPoint(TT.Points[Q - 1].X - NX, TT.Points[Q - 1].Y - NY);
      Poly[2] := MPPoint(TT.Points[Q].X - NX, TT.Points[Q].Y - NY);
      Poly[3] := MPPoint(TT.Points[Q].X + NX, TT.Points[Q].Y + NY);
      FlatPoly(Col, Poly, Bt, 0.035);
    end;
  end;

  { retangulo do corpo no mundo da placa (giros de 90 graus mantem os eixos) }
  procedure BodyRect(Comp: TMPComponent; LX1, LY1, LX2, LY2: Double; out X1, Y1, X2, Y2: Double);
  var
    Q1, Q2: TMPPoint;
  begin
    Q1 := Comp.LocalToWorld(LX1, LY1);
    Q2 := Comp.LocalToWorld(LX2, LY2);
    X1 := Min(Q1.X, Q2.X); X2 := Max(Q1.X, Q2.X);
    Y1 := Min(Q1.Y, Q2.Y); Y2 := Max(Q1.Y, Q2.Y);
  end;

  procedure LBox(Comp: TMPComponent; Col: LongWord; LX1, LY1, LX2, LY2, H1, H2: Double;
    AAlpha: Double = 1);
  var
    X1, Y1, X2, Y2: Double;
  begin
    BodyRect(Comp, LX1, LY1, LX2, LY2, X1, Y1, X2, Y2);
    Box(Col, X1, Y1, X2, Y2, Comp.Flipped, H1, H2, AAlpha);
  end;

  procedure LCyl(Comp: TMPComponent; Col: LongWord; LX, LY, Rr, H1, H2: Double; AAlpha: Double = 1);
  var
    Q: TMPPoint;
  begin
    Q := Comp.LocalToWorld(LX, LY);
    Cyl(Col, Q.X, Q.Y, Rr, Comp.Flipped, H1, H2, AAlpha);
  end;

  procedure LHCyl(Comp: TMPComponent; Col: LongWord; LX1, LY1, LX2, LY2, Rr, HC: Double);
  var
    Q1, Q2: TMPPoint;
  begin
    Q1 := Comp.LocalToWorld(LX1, LY1);
    Q2 := Comp.LocalToWorld(LX2, LY2);
    HCyl(Col, Q1.X, Q1.Y, Q2.X, Q2.Y, Rr, Comp.Flipped, HC);
  end;

  { terminais verticais de todos os pads de furo passante }
  procedure Legs(Comp: TMPComponent; Hh, Rr: Double);
  var
    Q: Integer;
    PP: TMPPoint;
  begin
    for Q := 0 to Comp.PadCount - 1 do
      if Comp.Footprint.Pads[Q].Drill > 0 then
      begin
        PP := Comp.PadPos(Q);
        Cyl(COL_PIN, PP.X, PP.Y, Rr, Comp.Flipped, 0, Hh);
      end;
  end;

  { corpo axial deitado (resistor, diodo, eletrolitico axial) com terminais dobrados }
  procedure Axial(Comp: TMPComponent; Col: LongWord; Kind: TMPBodyKind);
  var
    F: TMPFootprint;
    CY, Rr, HC, L, X0: Double;
    Q: Integer;
    PL: TMPPadDef;
  const
    BANDS: array[0..3] of LongWord = ($7A4A1E, $1E1E1E, $C83C28, $C8A23C);
    POS: array[0..3] of Double = (0.20, 0.33, 0.46, 0.78);
  begin
    F := Comp.Footprint;
    CY := (F.BodyY1 + F.BodyY2) / 2;
    Rr := (F.BodyY2 - F.BodyY1) / 2;
    HC := Rr + 0.6;
    L := F.BodyX2 - F.BodyX1;
    LHCyl(Comp, Col, F.BodyX1, CY, F.BodyX2, CY, Rr, HC);
    if Kind = bkResistor then
      for Q := 0 to 3 do
      begin
        X0 := F.BodyX1 + POS[Q] * L;
        LHCyl(Comp, BANDS[Q], X0, CY, X0 + 0.08 * L, CY, Rr * 1.04, HC);
      end
    else if Kind = bkDiode then
      LHCyl(Comp, $D0D0D0, F.BodyX1 + 0.06 * L, CY, F.BodyX1 + 0.18 * L, CY, Rr * 1.04, HC)
    else if Kind = bkCapElectrolytic then
      LHCyl(Comp, $C0C4C8, F.BodyX2 - 0.04 * L, CY, F.BodyX2, CY, Rr * 1.01, HC);
    for Q := 0 to Comp.PadCount - 1 do
    begin
      PL := F.Pads[Q];
      if PL.Drill <= 0 then Continue;
      LCyl(Comp, COL_PIN, PL.X, PL.Y, 0.3, 0, HC);
      if PL.X < F.BodyX1 then LHCyl(Comp, COL_PIN, PL.X, CY, F.BodyX1, CY, 0.3, HC)
      else if PL.X > F.BodyX2 then LHCyl(Comp, COL_PIN, F.BodyX2, CY, PL.X, CY, 0.3, HC);
    end;
  end;

  procedure Body(Comp: TMPComponent);
  var
    F: TMPFootprint;
    Col: LongWord;
    LX, LY, CX, CY, D, Hh, Th: Double;
    Q: Integer;
    PP: TMPPoint;
    PW, PH: Double;
    Nm: string;
    SMD: Boolean;
  begin
    F := Comp.Footprint;
    if F.Body in [bkNone, bkPad] then Exit;
    Col := F.BodyColor;
    LX := F.BodyX2 - F.BodyX1;
    LY := F.BodyY2 - F.BodyY1;
    CX := (F.BodyX1 + F.BodyX2) / 2;
    CY := (F.BodyY1 + F.BodyY2) / 2;
    Nm := LowerCase(F.Name);
    SMD := F.HasSMD;
    case F.Body of
      bkResistor, bkDiode:
        if SMD then
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 1.1)
        else if LX >= 1.5 * LY then Axial(Comp, Col, F.Body)
        else
        begin
          { resistor em pe }
          D := Min(LX, LY);
          LCyl(Comp, Col, F.BodyX1 + D / 2, CY, D / 2, 0.5, 7);
          Legs(Comp, 0.5, 0.3);
          if Length(F.Pads) >= 2 then
          begin
            LCyl(Comp, COL_PIN, F.Pads[1].X, F.Pads[1].Y, 0.3, 0, 8.5);
            LHCyl(Comp, COL_PIN, F.Pads[0].X, F.Pads[0].Y, F.Pads[1].X, F.Pads[1].Y, 0.3, 8.5);
          end;
        end;
      bkCapElectrolytic:
        if LX >= 1.5 * LY then Axial(Comp, Col, F.Body)
        else
        begin
          D := LX;
          if Pos('tantalo', Nm) > 0 then Hh := D * 1.2 + 1
          else Hh := EnsureRange(D * 1.4 + 4, 5, 40);
          LCyl(Comp, Col, CX, CY, D / 2, 0.3, Hh);
          LCyl(Comp, $C0C4C8, CX, CY, D / 2 * 0.86, Hh, Hh + 0.08);
          { faixa do negativo (lado do pad 2) }
          LBox(Comp, $D8D8D8, F.BodyX2 - D * 0.12, CY - D * 0.18, F.BodyX2 - D * 0.02, CY + D * 0.18, 0.6, Hh - 0.4);
          Legs(Comp, 0.3, 0.3);
        end;
      bkCapCeramic:
        begin
          { disco em pe (ceramico, varistor, NTC, PTC) }
          D := LX;
          Th := EnsureRange(D * 0.25, 1.8, 5);
          LHCyl(Comp, Col, CX, CY - Th / 2, CX, CY + Th / 2, D / 2, D / 2 + 2.2);
          Legs(Comp, 2.4, 0.28);
        end;
      bkLED:
        if SMD then
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 0.8, 0.9)
        else
        begin
          D := Min(LX, LY);
          LCyl(Comp, Col, CX, CY, D / 2 * 1.1, 1.0, 2.0, 0.92);
          LCyl(Comp, Col, CX, CY, D / 2, 2.0, D * 1.4 + 1.5, 0.85);
          LCyl(Comp, Col, CX, CY, D / 2 * 0.8, D * 1.4 + 1.5, D * 1.4 + 2.3, 0.85);
          LCyl(Comp, Col, CX, CY, D / 2 * 0.45, D * 1.4 + 2.3, D * 1.4 + 2.8, 0.85);
          Legs(Comp, 1.0, 0.25);
        end;
      bkLDR:
        begin
          LCyl(Comp, Col, CX, CY, Min(LX, LY) / 2, 1.0, 3.5);
          Legs(Comp, 1.0, 0.25);
        end;
      bkBuzzer:
        begin
          LCyl(Comp, Col, CX, CY, Min(LX, LY) / 2, 0, 9.5);
          LCyl(Comp, COL_HOLE, CX, CY, 1.0, 9.5, 9.55);
        end;
      bkCapFilm:
        if Abs(LX - LY) < 0.2 * Max(LX, LY) then
        begin
          { indutor radial (choque) }
          LCyl(Comp, Col, CX, CY, LX / 2, 0.3, LX * 1.2);
          Legs(Comp, 0.3, 0.3);
        end
        else
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0.4, Max(6, LY * 2.4));
          Legs(Comp, 0.4, 0.3);
        end;
      bkTransistor:
        if SMD then
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 1.1)
        else if LX > 6 then
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 2.5, 13.5);
          Legs(Comp, 2.5, 0.3);
        end
        else
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY1 + LY * 0.45, 3, 8);
          LCyl(Comp, Col, CX, F.BodyY1 + LY * 0.45, LX / 2, 3, 8);
          Legs(Comp, 3, 0.25);
        end;
      bkPower:
        if SMD then
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 1.6);
        end
        else if Abs(LX - LY) < 0.2 * Max(LX, LY) then
        begin
          { ponte retificadora redonda / quadrada }
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0.5, 6);
          Legs(Comp, 0.5, 0.35);
        end
        else
        begin
          { TO-220 em pe: corpo plastico e aba metalica do lado +Y }
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2 - 1.3, 3, 12);
          LBox(Comp, $C8CCD0, F.BodyX1 + 0.2, F.BodyY2 - 1.3, F.BodyX2 - 0.2, F.BodyY2, 3, 18.5);
          LHCyl(Comp, COL_HOLE, CX, F.BodyY2 - 1.4, CX, F.BodyY2 + 0.1, 1.8, 15.2);
          Legs(Comp, 3, 0.4);
        end;
      bkIC:
        if SMD then
        begin
          LBox(Comp, COL_BLACK, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0.1, 1.5);
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Comp.PadSize(Q, PW, PH);
            Box(COL_PIN, PP.X - PW * 0.3, PP.Y - PH * 0.3, PP.X + PW * 0.3, PP.Y + PH * 0.3,
              Comp.Flipped, 0, 0.3);
          end;
          LCyl(Comp, $4A4A4A, F.BodyX1 + 0.9, F.BodyY1 + 0.9, 0.35, 1.5, 1.52);
        end
        else
        begin
          LBox(Comp, COL_BLACK, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0.6, 4.0);
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Box(COL_PIN, PP.X - 0.3, PP.Y - 0.3, PP.X + 0.3, PP.Y + 0.3, Comp.Flipped, 0, 1.8);
          end;
          { entalhe do pino 1 }
          LCyl(Comp, $4A4A4A, F.BodyX1 + 0.2, CY, Min(0.8, LY / 4), 4.0, 4.03);
        end;
      bkHeader:
        if (Pos('barra femea', Nm) = 1) or (Pos('soquete ', Nm) = 1) then
        begin
          if Pos('zif', Nm) > 0 then Hh := 10
          else if Pos('soquete dip', Nm) = 1 then Hh := 3.2
          else if Pos('soquete', Nm) = 1 then Hh := 3
          else Hh := 8.5;
          if Pos('zif', Nm) > 0 then
            LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, Hh)
          else
            LBox(Comp, COL_BLACK, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, Hh);
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Box(COL_HOLE, PP.X - 0.5, PP.Y - 0.5, PP.X + 0.5, PP.Y + 0.5, Comp.Flipped, Hh, Hh + 0.03);
          end;
          if Pos('zif', Nm) > 0 then
            LHCyl(Comp, $C8CCD0, F.BodyX1 + 1.5, F.BodyY1 + 1, F.BodyX1 + 1.5, F.BodyY2 + 4, 0.6, Hh + 1);
        end
        else if Pos('jst', Nm) = 1 then
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 7);
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Box($D9B44A, PP.X - 0.32, PP.Y - 0.32, PP.X + 0.32, PP.Y + 0.32, Comp.Flipped, 0, 6);
          end;
        end
        else
        begin
          { barra de pinos macho: base plastica e pinos dourados }
          LBox(Comp, COL_BLACK, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 2.5);
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Box($D9B44A, PP.X - 0.32, PP.Y - 0.32, PP.X + 0.32, PP.Y + 0.32, Comp.Flipped, 0, 8.5);
          end;
        end;
      bkTerminal:
        if SameText(F.Category, 'Modulos') then
        begin
          { modulo/placa sobre barras de pinos }
          for Q := 0 to Comp.PadCount - 1 do
          begin
            PP := Comp.PadPos(Q);
            Box(COL_BLACK, PP.X - 1.27, PP.Y - 1.27, PP.X + 1.27, PP.Y + 1.27, Comp.Flipped, 0, 2.5);
            Box($D9B44A, PP.X - 0.32, PP.Y - 0.32, PP.X + 0.32, PP.Y + 0.32, Comp.Flipped, 2.5, 8.5);
          end;
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 8.5, 10.1);
          if Pos('lcd', Nm) > 0 then
            LBox(Comp, $1E3A28, F.BodyX1 + LX * 0.08, CY - LY * 0.3, F.BodyX2 - LX * 0.08, CY + LY * 0.3, 10.1, 17)
          else if (Pos('esp', Nm) > 0) or (Pos('nrf', Nm) > 0) then
            LBox(Comp, $B8BCC0, CX - LX * 0.2, CY - LY * 0.32, CX + LX * 0.3, CY + LY * 0.32, 10.1, 12.6)
          else if (Pos('oled', Nm) > 0) or (Pos('matriz', Nm) > 0) or (Pos('display', Nm) > 0) then
            LBox(Comp, $101820, F.BodyX1 + LX * 0.05, F.BodyY1 + LY * 0.15, F.BodyX2 - LX * 0.05, F.BodyY2 - LY * 0.05, 10.1, 12)
          else
            LBox(Comp, COL_BLACK, CX - LX * 0.15, CY - LY * 0.15, CX + LX * 0.15, CY + LY * 0.15, 10.1, 11.2);
        end
        else
        begin
          if Pos('rele', Nm) = 1 then Hh := 15.5
          else if (Pos('jack', Nm) = 1) or (Pos('usb', Nm) = 1) then Hh := 11
          else if Pos('bateria', Nm) = 1 then Hh := 3
          else if Pos('porta-fusivel', Nm) = 1 then Hh := 9
          else Hh := 10;
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, Hh);
          if Pos('borne', Nm) = 1 then
            for Q := 0 to Comp.PadCount - 1 do
            begin
              PP := Comp.PadPos(Q);
              Cyl($C8CCD0, PP.X, PP.Y, 1.6, Comp.Flipped, Hh, Hh + 0.3);
              Box(COL_HOLE, PP.X - 1.3, PP.Y - 0.25, PP.X + 1.3, PP.Y + 0.25, Comp.Flipped, Hh + 0.3, Hh + 0.33);
            end;
        end;
      bkPot:
        if Pos('potenciometro', Nm) = 1 then
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 1.5, 10);
          LCyl(Comp, $C8CCD0, CX, F.BodyY1 + LY * 0.6, 3.5, 10, 12);
          LCyl(Comp, $3A3A3A, CX, F.BodyY1 + LY * 0.6, 3, 12, 25);
          Legs(Comp, 1.5, 0.4);
        end
        else
        begin
          D := Min(LX, LY);
          LCyl(Comp, Col, CX, CY, D / 2, 0.5, 5);
          LBox(Comp, $3A3A3A, CX - D * 0.32, CY - 0.25, CX + D * 0.32, CY + 0.25, 5, 5.05);
          LBox(Comp, $3A3A3A, CX - 0.25, CY - D * 0.32, CX + 0.25, CY + D * 0.32, 5, 5.05);
          Legs(Comp, 0.5, 0.3);
        end;
      bkCrystal:
        begin
          if Pos('oscilador', Nm) = 1 then Hh := 5
          else if Pos('/s', Nm) > 0 then Hh := 3.5
          else if Pos('ressonador', Nm) = 1 then Hh := 7
          else Hh := 13.5;
          if Abs(LX - LY) < 0.2 * Max(LX, LY) then
            LCyl(Comp, Col, CX, CY, LX / 2, 0.5, 6.5)
          else
            LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0.3, Hh);
          Legs(Comp, 0.5, 0.25);
        end;
      bkSwitch:
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 3.5);
          LCyl(Comp, $5A5A5A, CX, CY, Min(LX, LY) / 3.4, 3.5, 5.0);
        end;
      bkChip:
        begin
          LBox(Comp, Col, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY2, 0, 0.6);
          if LX >= LY then
          begin
            LBox(Comp, COL_PIN, F.BodyX1, F.BodyY1, F.BodyX1 + LX * 0.18, F.BodyY2, 0, 0.62);
            LBox(Comp, COL_PIN, F.BodyX2 - LX * 0.18, F.BodyY1, F.BodyX2, F.BodyY2, 0, 0.62);
          end
          else
          begin
            LBox(Comp, COL_PIN, F.BodyX1, F.BodyY1, F.BodyX2, F.BodyY1 + LY * 0.18, 0, 0.62);
            LBox(Comp, COL_PIN, F.BodyX1, F.BodyY2 - LY * 0.18, F.BodyX2, F.BodyY2, 0, 0.62);
          end;
        end;
    end;
  end;

  procedure Silk(Comp: TMPComponent);
  var
    Q, S: Integer;
    SK: TMPSilk;
    Hh: Double;
    Q1, Q2: TMPPoint;

    procedure Seg(AX, AY, BX, BY: Double);
    begin
      Q1 := Comp.LocalToWorld(AX, AY);
      Q2 := Comp.LocalToWorld(BX, BY);
      AddLine(V3(Q1.X, Hh, -Q1.Y), V3(Q2.X, Hh, -Q2.Y), SilkC);
    end;

  begin
    Hh := SideY(Comp.Flipped, 0.05);
    for Q := 0 to High(Comp.Footprint.Silk) do
    begin
      SK := Comp.Footprint.Silk[Q];
      case SK.Kind of
        skLine: Seg(SK.X1, SK.Y1, SK.X2, SK.Y2);
        skRect:
          begin
            Seg(SK.X1, SK.Y1, SK.X2, SK.Y1);
            Seg(SK.X2, SK.Y1, SK.X2, SK.Y2);
            Seg(SK.X2, SK.Y2, SK.X1, SK.Y2);
            Seg(SK.X1, SK.Y2, SK.X1, SK.Y1);
          end;
        skCircle:
          for S := 0 to 23 do
            Seg(SK.X1 + SK.R * Cos(S * Pi / 12), SK.Y1 + SK.R * Sin(S * Pi / 12),
              SK.X1 + SK.R * Cos((S + 1) * Pi / 12), SK.Y1 + SK.R * Sin((S + 1) * Pi / 12));
      end;
    end;
  end;

begin
  Clear;
  BoardW := Doc.BoardW;
  BoardH := Doc.BoardH;
  Mask := MPMaskColor(Finish);
  if Finish = bfBareCopper then
  begin
    TrackC := COL_COPPER;
    PadC := COL_COPPER;
    SilkC := $303030;
  end
  else
  begin
    { cobre sob a mascara: tom mais claro da propria mascara }
    TrackC := MPRGBMix(Mask, COL_COPPER, 0.28);
    if Finish = bfWhite then TrackC := MPRGBMix(Mask, COL_COPPER, 0.15);
    PadC := COL_GOLD;
    if Finish = bfWhite then SilkC := $202020 else SilkC := $F2F2F2;
  end;
  MaskColor := Mask;
  TrackColor := TrackC;
  PadColor := PadC;
  if (BoardW > 0) and (BoardH > 0) then
  begin
    AddMesh(CadMakeBox(V3(0, 0, -BoardH), V3(BoardW, FThick, 0), NextName), Mask);
  end;
  for I := 0 to Doc.AreaCount - 1 do
  begin
    A := Doc.Area(I);
    if A.Layer in [mlTopCopper, mlBottomCopper] then
      FlatPoly(TrackC, A.Points, OnBottom(A.Layer), 0.02);
  end;
  for I := 0 to Doc.TrackCount - 1 do
  begin
    T := Doc.Track(I);
    if T.Layer in [mlTopCopper, mlBottomCopper] then Track(T, TrackC);
  end;
  for I := 0 to Doc.ComponentCount - 1 do
  begin
    C := Doc.Component(I);
    FP := C.Footprint;
    if FP = nil then Continue;
    for J := 0 to C.PadCount - 1 do
    begin
      Pt := C.PadPos(J);
      C.PadSize(J, W, H);
      if FP.Pads[J].Drill > 0 then
      begin
        if FP.Pads[J].Plated then
          for K := 0 to 1 do
            PadShape(PadC, Pt.X, Pt.Y, W, H, FP.Pads[J].Shape, K = 1, 0.06);
        R := FP.Pads[J].Drill / 2;
        Cyl(COL_HOLE, Pt.X, Pt.Y, R, False, 0.06, 0.08);
        Cyl(COL_HOLE, Pt.X, Pt.Y, R, True, 0.06, 0.08);
      end
      else
      begin
        Bot := C.SMDLayer = mlBottomCopper;
        PadShape(PadC, Pt.X, Pt.Y, W, H, FP.Pads[J].Shape, Bot, 0.06);
      end;
    end;
    Silk(C);
    FComp := I;
    Body(C);
    FComp := -1;
  end;
end;

end.
