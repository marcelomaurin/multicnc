unit multicad_hlr;

{ MultiCAD - Remocao de linhas ocultas (HLR), linhas de centro automaticas,
  corte por plano e hachura a 45 graus para o desenho 2D (CAD2). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, multicad_types, multicad_mesh, multicad_sheet;

type
  THlrSeg = record
    X1, Y1, X2, Y2: Double;
    Layer: string;              { VISIVEL, OCULTA, CENTRO, HACHURA }
  end;
  THlrSegs = array of THlrSeg;

  THlrHatchArea = record
    Area: Double;               { mm2 }
    LoopCount: Integer;
  end;

procedure CadViewBasis(V: TCadDrawViewKind; out Right, Up, Fwd: TCadVec3);

procedure CadComputeViewHLR(const Meshes: array of TCadMesh; V: TCadDrawViewKind;
  ShowHidden: Boolean; out Segs: THlrSegs; out MinX, MinY, MaxX, MaxY: Double);

procedure CadComputeSectionCut(const Meshes: array of TCadMesh;
  ParentView: TCadDrawViewKind; X1, Y1, X2, Y2: Double; FlipSide, NoHatch: Boolean;
  out Segs: THlrSegs; out HatchArea: Double; out MinX, MinY, MaxX, MaxY: Double);

implementation

type
  TProjTri = record
    U0, V0, D0: Double;
    U1, V1, D1: Double;
    U2, V2, D2: Double;
    MinU, MinV, MaxU, MaxV: Double;
    Area2: Double;
  end;

  TEdgeRec = record
    T1, T2: Integer;
    P1, P2: TCadVec3;
  end;

procedure CadViewBasis(V: TCadDrawViewKind; out Right, Up, Fwd: TCadVec3);
var
  A, B: TCadVec3;
begin
  case V of
    dvkFront:
      begin Right := V3(1, 0, 0); Up := V3(0, 1, 0); Fwd := V3(0, 0, 1); end;
    dvkBack:
      begin Right := V3(-1, 0, 0); Up := V3(0, 1, 0); Fwd := V3(0, 0, -1); end;
    dvkTop:
      begin Right := V3(1, 0, 0); Up := V3(0, 0, -1); Fwd := V3(0, 1, 0); end;
    dvkBottom:
      begin Right := V3(1, 0, 0); Up := V3(0, 0, 1); Fwd := V3(0, -1, 0); end;
    dvkLeft:
      begin Right := V3(0, 0, 1); Up := V3(0, 1, 0); Fwd := V3(-1, 0, 0); end;
    dvkRight:
      begin Right := V3(0, 0, -1); Up := V3(0, 1, 0); Fwd := V3(1, 0, 0); end;
  else
    { isometrica: mesma direcao (1,1,1) do Proj antigo }
    Fwd := VNorm(V3(1, 1, 1));
    A := V3(0, 1, 0);
    Right := VNorm(VCross(A, Fwd));
    B := VCross(Fwd, Right);
    Up := VNorm(B);
  end;
end;

function ProjPt(const P, Right, Up, Fwd: TCadVec3; out U, V, D: Double): Boolean; inline;
begin
  U := VDot(P, Right);
  V := VDot(P, Up);
  D := VDot(P, Fwd);
  Result := True;
end;

function SegTriIntersect2D(U1, V1, U2, V2, A1, B1, A2, B2: Double; out T: Double): Boolean; inline;
var
  DX, DY, EX, EY, Den, S: Double;
begin
  DX := U2 - U1; DY := V2 - V1;
  EX := A2 - A1; EY := B2 - B1;
  Den := DX * EY - DY * EX;
  if Abs(Den) < 1e-12 then Exit(False);
  T := ((A1 - U1) * EY - (B1 - V1) * EX) / Den;
  if (T <= 1e-5) or (T >= 1.0 - 1e-5) then Exit(False);
  S := ((A1 - U1) * DY - (B1 - V1) * DX) / Den;
  Result := (S >= -1e-5) and (S <= 1.0 + 1e-5);
end;

function PointInTriDepth(U, V: Double; const T: TProjTri; out Depth: Double): Boolean; inline;
var
  W0, W1, W2, Inv: Double;
begin
  if (U < T.MinU - 1e-6) or (U > T.MaxU + 1e-6) or
     (V < T.MinV - 1e-6) or (V > T.MaxV + 1e-6) then
    Exit(False);
  Inv := 1.0 / T.Area2;
  W0 := ((T.U1 - U) * (T.V2 - V) - (T.U2 - U) * (T.V1 - V)) * Inv;
  W1 := ((T.U2 - U) * (T.V0 - V) - (T.U0 - U) * (T.V2 - V)) * Inv;
  W2 := 1.0 - W0 - W1;
  if (W0 < -1e-5) or (W1 < -1e-5) or (W2 < -1e-5) then Exit(False);
  Depth := W0 * T.D0 + W1 * T.D1 + W2 * T.D2;
  Result := True;
end;

procedure AddSeg(var Segs: THlrSegs; var N: Integer; X1, Y1, X2, Y2: Double; const Layer: string);
begin
  if Hypot(X2 - X1, Y2 - Y1) < 1e-4 then Exit;
  if N >= Length(Segs) then SetLength(Segs, Max(256, N * 2));
  Segs[N].X1 := X1; Segs[N].Y1 := Y1;
  Segs[N].X2 := X2; Segs[N].Y2 := Y2;
  Segs[N].Layer := Layer;
  Inc(N);
end;

{$push}{$Q-}{$R-}
procedure CadComputeViewHLR(const Meshes: array of TCadMesh; V: TCadDrawViewKind;
  ShowHidden: Boolean; out Segs: THlrSegs; out MinX, MinY, MaxX, MaxY: Double);
const
  FEATURE_ANGLE = 20.0;
  GRID_N = 64;
  DEPTH_TOL = 0.001;
var
  Right, Up, Fwd: TCadVec3;
  Tris: array of TProjTri;
  NTris: Integer;
  RawEdges: array of record P1, P2: TCadVec3; end;
  NRaw: Integer;
  Grid: array of array of Integer;
  GMinU, GMinV, GMaxU, GMaxV, CellW, CellH, CosLim: Double;
  I, J, K, C0, C1, R0, R1, GX, GY, TIdx: Integer;
  M: TCadMesh;

  procedure ExtractMesh(AMesh: TCadMesh);
  var
    Edges: specialize TArray<TEdgeRec>;
    Keys: specialize TArray<Int64>;
    Hash: array of Integer;
    Nrm: array of TCadVec3;
    NE, EI, A, B, TrI, H, Slot: Integer;
    Key: Int64;
    Tr: TCadTri;
    P0, P1, P2, NVec: TCadVec3;
    PT: TProjTri;
    F1, F2, Draw: Boolean;
    Cs: Double;

    procedure RegEdge(VA, VB, Tri: Integer; const PA, PB: TCadVec3);
    begin
      if VA > VB then begin H := VA; VA := VB; VB := H; end;
      Key := Int64(VA) * 1000003 + VB;
      Slot := Integer(QWord(Key * 2654435761) and QWord(High(Hash)));
      while Hash[Slot] >= 0 do
      begin
        if Keys[Hash[Slot]] = Key then
        begin
          if Edges[Hash[Slot]].T2 < 0 then Edges[Hash[Slot]].T2 := Tri;
          Exit;
        end;
        Slot := (Slot + 1) and High(Hash);
      end;
      if NE >= Length(Edges) then
      begin
        SetLength(Edges, Max(256, NE * 2));
        SetLength(Keys, Length(Edges));
      end;
      Edges[NE].T1 := Tri;
      Edges[NE].T2 := -1;
      Edges[NE].P1 := PA;
      Edges[NE].P2 := PB;
      Keys[NE] := Key;
      Hash[Slot] := NE;
      Inc(NE);
    end;

  begin
    if (AMesh = nil) or (AMesh.TriCount = 0) then Exit;
    SetLength(Nrm, AMesh.TriCount);
    H := 16;
    while H < AMesh.TriCount * 4 do H := H * 2;
    SetLength(Hash, H);
    for EI := 0 to H - 1 do Hash[EI] := -1;
    NE := 0;
    for TrI := 0 to AMesh.TriCount - 1 do
    begin
      Tr := AMesh.Tris[TrI];
      P0 := AMesh.Verts[Tr.A];
      P1 := AMesh.Verts[Tr.B];
      P2 := AMesh.Verts[Tr.C];
      NVec := VCross(VSub(P1, P0), VSub(P2, P0));
      if VLen(NVec) > 1e-12 then Nrm[TrI] := VNorm(NVec) else Nrm[TrI] := V3(0, 0, 1);

      if VDot(Nrm[TrI], Fwd) > 1e-6 then
      begin
        ProjPt(P0, Right, Up, Fwd, PT.U0, PT.V0, PT.D0);
        ProjPt(P1, Right, Up, Fwd, PT.U1, PT.V1, PT.D1);
        ProjPt(P2, Right, Up, Fwd, PT.U2, PT.V2, PT.D2);
        PT.Area2 := (PT.U1 - PT.U0) * (PT.V2 - PT.V0) - (PT.U2 - PT.U0) * (PT.V1 - PT.V0);
        if Abs(PT.Area2) > 1e-10 then
        begin
          PT.MinU := Min(PT.U0, Min(PT.U1, PT.U2));
          PT.MaxU := Max(PT.U0, Max(PT.U1, PT.U2));
          PT.MinV := Min(PT.V0, Min(PT.V1, PT.V2));
          PT.MaxV := Max(PT.V0, Max(PT.V1, PT.V2));
          if NTris >= Length(Tris) then SetLength(Tris, Max(256, NTris * 2));
          Tris[NTris] := PT;
          Inc(NTris);
          GMinU := Min(GMinU, PT.MinU); GMaxU := Max(GMaxU, PT.MaxU);
          GMinV := Min(GMinV, PT.MinV); GMaxV := Max(GMaxV, PT.MaxV);
        end;
      end;
      RegEdge(Tr.A, Tr.B, TrI, P0, P1);
      RegEdge(Tr.B, Tr.C, TrI, P1, P2);
      RegEdge(Tr.C, Tr.A, TrI, P2, P0);
    end;

    for EI := 0 to NE - 1 do
    begin
      A := Edges[EI].T1;
      B := Edges[EI].T2;
      if B < 0 then Draw := True
      else
      begin
        Cs := VDot(Nrm[A], Nrm[B]);
        F1 := VDot(Nrm[A], Fwd) > 1e-6;
        F2 := VDot(Nrm[B], Fwd) > 1e-6;
        Draw := (Cs < CosLim) or (F1 <> F2);
      end;
      if Draw then
      begin
        if NRaw >= Length(RawEdges) then SetLength(RawEdges, Max(256, NRaw * 2));
        RawEdges[NRaw].P1 := Edges[EI].P1;
        RawEdges[NRaw].P2 := Edges[EI].P2;
        Inc(NRaw);
      end;
    end;
  end;

  procedure SplitAndClassify(const P1, P2: TCadVec3; var OutSegs: THlrSegs; var OutN: Integer);
  var
    U1, V1, D1, U2, V2, D2, UM, VM, DM, DT: Double;
    Ts: array of Double;
    NT, TI, SI, ACell, BCell, CMin, CMax, RMin, RMax, GX2, GY2: Integer;
    TVal, CurT: Double;
    Hidden, PrevHidden, HavePrev: Boolean;
    PrevU, PrevV, Ua, Va, Ub, Vb: Double;
    Visited: array of Boolean;
  begin
    ProjPt(P1, Right, Up, Fwd, U1, V1, D1);
    ProjPt(P2, Right, Up, Fwd, U2, V2, D2);
    if Hypot(U2 - U1, V2 - V1) < 1e-5 then Exit;

    SetLength(Ts, 2);
    Ts[0] := 0.0; Ts[1] := 1.0; NT := 2;

    CMin := EnsureRange(Floor((Min(U1, U2) - GMinU) / CellW), 0, GRID_N - 1);
    CMax := EnsureRange(Floor((Max(U1, U2) - GMinU) / CellW), 0, GRID_N - 1);
    RMin := EnsureRange(Floor((Min(V1, V2) - GMinV) / CellH), 0, GRID_N - 1);
    RMax := EnsureRange(Floor((Max(V1, V2) - GMinV) / CellH), 0, GRID_N - 1);

    for GY2 := RMin to RMax do
      for GX2 := CMin to CMax do
      begin
        ACell := GY2 * GRID_N + GX2;
        for TI := 0 to High(Grid[ACell]) do
        begin
          BCell := Grid[ACell][TI];
          if SegTriIntersect2D(U1, V1, U2, V2, Tris[BCell].U0, Tris[BCell].V0, Tris[BCell].U1, Tris[BCell].V1, TVal) then
          begin
            if NT >= Length(Ts) then SetLength(Ts, NT * 2);
            Ts[NT] := TVal; Inc(NT);
          end;
          if SegTriIntersect2D(U1, V1, U2, V2, Tris[BCell].U1, Tris[BCell].V1, Tris[BCell].U2, Tris[BCell].V2, TVal) then
          begin
            if NT >= Length(Ts) then SetLength(Ts, NT * 2);
            Ts[NT] := TVal; Inc(NT);
          end;
          if SegTriIntersect2D(U1, V1, U2, V2, Tris[BCell].U2, Tris[BCell].V2, Tris[BCell].U0, Tris[BCell].V0, TVal) then
          begin
            if NT >= Length(Ts) then SetLength(Ts, NT * 2);
            Ts[NT] := TVal; Inc(NT);
          end;
        end;
      end;

    { ordena Ts }
    for TI := 0 to NT - 2 do
      for SI := TI + 1 to NT - 1 do
        if Ts[SI] < Ts[TI] then
        begin
          CurT := Ts[TI]; Ts[TI] := Ts[SI]; Ts[SI] := CurT;
        end;

    HavePrev := False;
    PrevHidden := False;
    PrevU := 0; PrevV := 0;
    Visited := nil;
    for TI := 0 to NT - 2 do
    begin
      if Ts[TI + 1] - Ts[TI] < 1e-4 then Continue;
      CurT := 0.5 * (Ts[TI] + Ts[TI + 1]);
      UM := U1 + (U2 - U1) * CurT;
      VM := V1 + (V2 - V1) * CurT;
      DM := D1 + (D2 - D1) * CurT;
      GX2 := EnsureRange(Floor((UM - GMinU) / CellW), 0, GRID_N - 1);
      GY2 := EnsureRange(Floor((VM - GMinV) / CellH), 0, GRID_N - 1);
      ACell := GY2 * GRID_N + GX2;
      Hidden := False;
      for SI := 0 to High(Grid[ACell]) do
      begin
        BCell := Grid[ACell][SI];
        if PointInTriDepth(UM, VM, Tris[BCell], DT) and (DT > DM + DEPTH_TOL) then
        begin
          Hidden := True;
          Break;
        end;
      end;

      Ua := U1 + (U2 - U1) * Ts[TI];
      Va := V1 + (V2 - V1) * Ts[TI];
      Ub := U1 + (U2 - U1) * Ts[TI + 1];
      Vb := V1 + (V2 - V1) * Ts[TI + 1];

      if HavePrev and (Hidden = PrevHidden) then
      begin
        PrevU := PrevU; { mantem inicio }
      end
      else
      begin
        if HavePrev then
        begin
          if not PrevHidden then
            AddSeg(OutSegs, OutN, PrevU, PrevV, Ua, Va, 'VISIVEL')
          else if ShowHidden then
            AddSeg(OutSegs, OutN, PrevU, PrevV, Ua, Va, 'OCULTA');
        end;
        PrevU := Ua; PrevV := Va;
        PrevHidden := Hidden;
        HavePrev := True;
      end;
      if TI = NT - 2 then
      begin
        if not PrevHidden then
          AddSeg(OutSegs, OutN, PrevU, PrevV, Ub, Vb, 'VISIVEL')
        else if ShowHidden then
          AddSeg(OutSegs, OutN, PrevU, PrevV, Ub, Vb, 'OCULTA');
      end;
    end;
    if HavePrev and (NT >= 2) and (Ts[NT - 1] - Ts[NT - 2] < 1e-4) then
    begin
      if not PrevHidden then
        AddSeg(OutSegs, OutN, PrevU, PrevV, U2, V2, 'VISIVEL')
      else if ShowHidden then
        AddSeg(OutSegs, OutN, PrevU, PrevV, U2, V2, 'OCULTA');
    end;
  end;

  procedure AddAutoCenterlines(var OutSegs: THlrSegs; var OutN: Integer);
  { Detecta circulos completos em 2D (furos/cilindros) a partir de pares de
    arestas circulares ou caixa de centro e gera linhas de centro (+3 mm). }
  type
    TCircleCand = record CX, CY, R: Double; end;
  var
    Cands: array of TCircleCand;
    NC, CI, CJ, CK, Hit: Integer;
    U1, V1, D1, U2, V2, D2, CX, CY, R, Dist: Double;
    Dup: Boolean;
  begin
    { Procura centros de circulos a partir de 3 pontos de arestas curtas consecutivas }
    NC := 0;
    Cands := nil;
    for CI := 0 to NRaw - 2 do
    begin
      ProjPt(RawEdges[CI].P1, Right, Up, Fwd, U1, V1, D1);
      ProjPt(RawEdges[CI].P2, Right, Up, Fwd, U2, V2, D2);
      Dist := Hypot(U2 - U1, V2 - V1);
      if (Dist < 0.05) or (Dist > 15.0) then Continue;
      { ponto medio + normal para centro aproximado nao basta sem 3 pontos;
        verifica se existem arestas opostas formando diametro }
      for CJ := CI + 1 to Min(NRaw - 1, CI + 96) do
      begin
        ProjPt(RawEdges[CJ].P1, Right, Up, Fwd, CX, CY, D1);
        if Abs(Hypot(CX - U1, CY - V1) - Hypot(CX - U2, CY - V2)) < 0.02 then
        begin
          R := Hypot(CX - U1, CY - V1) * 0.5;
          if (R >= 1.5) and (R <= 200.0) then
          begin
            { centro candidato no ponto medio entre P1(CI) e P1(CJ) }
            CX := 0.5 * (U1 + CX);
            CY := 0.5 * (V1 + CY);
            Dup := False;
            for CK := 0 to NC - 1 do
              if (Hypot(Cands[CK].CX - CX, Cands[CK].CY - CY) < 0.5) and (Abs(Cands[CK].R - R) < 0.5) then
              begin Dup := True; Break; end;
            if not Dup then
            begin
              { valida que ha pelo menos 4 vertices de aresta no raio R }
              Hit := 0;
              for CK := 0 to NRaw - 1 do
              begin
                ProjPt(RawEdges[CK].P1, Right, Up, Fwd, U1, V1, D1);
                if Abs(Hypot(U1 - CX, V1 - CY) - R) < 0.15 then Inc(Hit);
                if Hit >= 12 then Break;
              end;
              if Hit >= 12 then
              begin
                if NC >= Length(Cands) then SetLength(Cands, Max(16, NC * 2));
                Cands[NC].CX := CX; Cands[NC].CY := CY; Cands[NC].R := R;
                Inc(NC);
              end;
            end;
          end;
          Break;
        end;
      end;
    end;
    for CI := 0 to NC - 1 do
    begin
      AddSeg(OutSegs, OutN, Cands[CI].CX - Cands[CI].R - 3.0, Cands[CI].CY,
        Cands[CI].CX + Cands[CI].R + 3.0, Cands[CI].CY, 'CENTRO');
      AddSeg(OutSegs, OutN, Cands[CI].CX, Cands[CI].CY - Cands[CI].R - 3.0,
        Cands[CI].CX, Cands[CI].CY + Cands[CI].R + 3.0, 'CENTRO');
    end;
  end;

  procedure FilterHiddenUnderVisible(var OutSegs: THlrSegs; var OutN: Integer);
  var
    I2, J2, Kept: Integer;
    Covered: Boolean;
    MX, MY, VX, VY, L2, T, Dist: Double;
  begin
    Kept := 0;
    for I2 := 0 to OutN - 1 do
    begin
      if OutSegs[I2].Layer = 'OCULTA' then
      begin
        MX := 0.5 * (OutSegs[I2].X1 + OutSegs[I2].X2);
        MY := 0.5 * (OutSegs[I2].Y1 + OutSegs[I2].Y2);
        Covered := False;
        for J2 := 0 to OutN - 1 do
          if OutSegs[J2].Layer = 'VISIVEL' then
          begin
            VX := OutSegs[J2].X2 - OutSegs[J2].X1;
            VY := OutSegs[J2].Y2 - OutSegs[J2].Y1;
            L2 := VX * VX + VY * VY;
            if L2 < 1e-8 then Continue;
            T := ((MX - OutSegs[J2].X1) * VX + (MY - OutSegs[J2].Y1) * VY) / L2;
            if (T >= -0.01) and (T <= 1.01) then
            begin
              Dist := Hypot(MX - (OutSegs[J2].X1 + T * VX), MY - (OutSegs[J2].Y1 + T * VY));
              if Dist < 0.02 then
              begin
                Covered := True;
                Break;
              end;
            end;
          end;
        if Covered then Continue;
      end;
      OutSegs[Kept] := OutSegs[I2];
      Inc(Kept);
    end;
    OutN := Kept;
  end;

var
  OutN: Integer;
begin
  Segs := nil;
  OutN := 0;
  MinX := MaxDouble; MinY := MaxDouble; MaxX := -MaxDouble; MaxY := -MaxDouble;
  CadViewBasis(V, Right, Up, Fwd);
  CosLim := Cos(DegToRad(FEATURE_ANGLE));
  Tris := nil; NTris := 0;
  RawEdges := nil; NRaw := 0;
  GMinU := MaxDouble; GMinV := MaxDouble; GMaxU := -MaxDouble; GMaxV := -MaxDouble;

  for I := 0 to High(Meshes) do
  begin
    M := Meshes[I];
    ExtractMesh(M);
  end;

  if (NRaw = 0) or (GMinU > GMaxU) then Exit;
  MinX := GMinU; MinY := GMinV; MaxX := GMaxU; MaxY := GMaxV;
  CellW := Max(1e-3, (GMaxU - GMinU) / GRID_N);
  CellH := Max(1e-3, (GMaxV - GMinV) / GRID_N);
  SetLength(Grid, GRID_N * GRID_N);
  for TIdx := 0 to NTris - 1 do
  begin
    C0 := EnsureRange(Floor((Tris[TIdx].MinU - GMinU) / CellW), 0, GRID_N - 1);
    C1 := EnsureRange(Floor((Tris[TIdx].MaxU - GMinU) / CellW), 0, GRID_N - 1);
    R0 := EnsureRange(Floor((Tris[TIdx].MinV - GMinV) / CellH), 0, GRID_N - 1);
    R1 := EnsureRange(Floor((Tris[TIdx].MaxV - GMinV) / CellH), 0, GRID_N - 1);
    for GY := R0 to R1 do
      for GX := C0 to C1 do
      begin
        K := GY * GRID_N + GX;
        J := Length(Grid[K]);
        SetLength(Grid[K], J + 1);
        Grid[K][J] := TIdx;
      end;
  end;

  for I := 0 to NRaw - 1 do
    SplitAndClassify(RawEdges[I].P1, RawEdges[I].P2, Segs, OutN);

  if ShowHidden then
    FilterHiddenUnderVisible(Segs, OutN);

  AddAutoCenterlines(Segs, OutN);
  SetLength(Segs, OutN);
end;
{$pop}

procedure CadComputeSectionCut(const Meshes: array of TCadMesh;
  ParentView: TCadDrawViewKind; X1, Y1, X2, Y2: Double; FlipSide, NoHatch: Boolean;
  out Segs: THlrSegs; out HatchArea: Double; out MinX, MinY, MaxX, MaxY: Double);
type
  TSeg2 = record A, B: TCadVec2; end;
var
  PRight, PUp, PFwd, CutN, CutU, CutV, P0: TCadVec3;
  LDX, LDY, LLen, T, D0, D1, D2: Double;
  I, TrI, OutN, NS, J, K: Integer;
  M: TCadMesh;
  Tr: TCadTri;
  Pts: array[0..2] of TCadVec3;
  Ds: array[0..2] of Double;
  CutPts: array[0..1] of TCadVec2;
  CutSegs: array of TSeg2;
  NCut, CrossCount: Integer;
  YScan, Step, XMin, XMax, YMin, YMax, Ua, Ub, Tmp: Double;
  Xs: array of Double;
  NX: Integer;

  procedure AddCutPt(const A, B: TCadVec3; DA, DB: Double; var Cnt: Integer);
  var
    F: Double;
    P: TCadVec3;
  begin
    if Cnt >= 2 then Exit;
    F := DA / (DA - DB);
    P := VAdd(A, VScale(VSub(B, A), F));
    CutPts[Cnt] := V2(VDot(VSub(P, P0), CutU), VDot(VSub(P, P0), CutV));
    Inc(Cnt);
  end;

begin
  Segs := nil;
  OutN := 0;
  HatchArea := 0;
  MinX := MaxDouble; MinY := MaxDouble; MaxX := -MaxDouble; MaxY := -MaxDouble;
  LDX := X2 - X1; LDY := Y2 - Y1;
  LLen := Hypot(LDX, LDY);
  if LLen < 1e-4 then Exit;
  LDX := LDX / LLen; LDY := LDY / LLen;
  CadViewBasis(ParentView, PRight, PUp, PFwd);
  CutU := VAdd(VScale(PRight, LDX), VScale(PUp, LDY));
  CutV := PFwd;
  CutN := VNorm(VCross(CutU, CutV));
  if FlipSide then
  begin
    CutN := VScale(CutN, -1);
    CutU := VScale(CutU, -1);
  end;
  P0 := VAdd(VScale(PRight, X1), VScale(PUp, Y1));

  CutSegs := nil;
  NCut := 0;
  for I := 0 to High(Meshes) do
  begin
    M := Meshes[I];
    if M = nil then Continue;
    for TrI := 0 to M.TriCount - 1 do
    begin
      Tr := M.Tris[TrI];
      Pts[0] := M.Verts[Tr.A]; Pts[1] := M.Verts[Tr.B]; Pts[2] := M.Verts[Tr.C];
      Ds[0] := VDot(VSub(Pts[0], P0), CutN); if Abs(Ds[0]) < 1e-7 then Ds[0] := 1e-7;
      Ds[1] := VDot(VSub(Pts[1], P0), CutN); if Abs(Ds[1]) < 1e-7 then Ds[1] := 1e-7;
      Ds[2] := VDot(VSub(Pts[2], P0), CutN); if Abs(Ds[2]) < 1e-7 then Ds[2] := 1e-7;
      if ((Ds[0] > 0) and (Ds[1] > 0) and (Ds[2] > 0)) or
         ((Ds[0] < 0) and (Ds[1] < 0) and (Ds[2] < 0)) then Continue;
      CrossCount := 0;
      if (Ds[0] * Ds[1] < 0) then AddCutPt(Pts[0], Pts[1], Ds[0], Ds[1], CrossCount);
      if (Ds[1] * Ds[2] < 0) then AddCutPt(Pts[1], Pts[2], Ds[1], Ds[2], CrossCount);
      if (Ds[2] * Ds[0] < 0) then AddCutPt(Pts[2], Pts[0], Ds[2], Ds[0], CrossCount);
      if CrossCount = 2 then
      begin
        if Hypot(CutPts[1].X - CutPts[0].X, CutPts[1].Y - CutPts[0].Y) > 1e-4 then
        begin
          if NCut >= Length(CutSegs) then SetLength(CutSegs, Max(256, NCut * 2));
          CutSegs[NCut].A := CutPts[0];
          CutSegs[NCut].B := CutPts[1];
          Inc(NCut);
          AddSeg(Segs, OutN, CutPts[0].X, CutPts[0].Y, CutPts[1].X, CutPts[1].Y, 'VISIVEL');
          MinX := Min(MinX, Min(CutPts[0].X, CutPts[1].X));
          MaxX := Max(MaxX, Max(CutPts[0].X, CutPts[1].X));
          MinY := Min(MinY, Min(CutPts[0].Y, CutPts[1].Y));
          MaxY := Max(MaxY, Max(CutPts[0].Y, CutPts[1].Y));
        end;
      end;
    end;
  end;

  if NCut = 0 then Exit;

  { Area e hachura a 45 graus via scanline rotacionada }
  XMin := MaxDouble; XMax := -MaxDouble; YMin := MaxDouble; YMax := -MaxDouble;
  for I := 0 to NCut - 1 do
  begin
    { rotaciona -45 graus: u' = (x+y)/sqrt(2), v' = (-x+y)/sqrt(2) }
    Ua := (CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
    Ub := (-CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
    XMin := Min(XMin, Ua); XMax := Max(XMax, Ua);
    YMin := Min(YMin, Ub); YMax := Max(YMax, Ub);
    Ua := (CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
    Ub := (-CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
    XMin := Min(XMin, Ua); XMax := Max(XMax, Ua);
    YMin := Min(YMin, Ub); YMax := Max(YMax, Ub);
  end;

  { Calcula area aproximada por integracao de scanlines finas }
  Step := Max(0.25, (YMax - YMin) / 80.0);
  YScan := YMin + Step * 0.5;
  Xs := nil;
  while YScan < YMax do
  begin
    NX := 0;
    for I := 0 to NCut - 1 do
    begin
      D0 := (-CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
      D1 := (-CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
      if ((D0 <= YScan) and (D1 > YScan)) or ((D1 <= YScan) and (D0 > YScan)) then
      begin
        T := (YScan - D0) / (D1 - D0);
        Ua := (CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
        Ub := (CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
        if NX >= Length(Xs) then SetLength(Xs, Max(16, NX * 2));
        Xs[NX] := Ua + (Ub - Ua) * T;
        Inc(NX);
      end;
    end;
    for J := 0 to NX - 2 do
      for K := J + 1 to NX - 1 do
        if Xs[K] < Xs[J] then begin Tmp := Xs[J]; Xs[J] := Xs[K]; Xs[K] := Tmp; end;
    J := 0;
    while J + 1 < NX do
    begin
      HatchArea := HatchArea + (Xs[J + 1] - Xs[J]) * Step;
      Inc(J, 2);
    end;
    YScan := YScan + Step;
  end;

  if not NoHatch then
  begin
    Step := EnsureRange(Sqrt(Max(10.0, HatchArea)) / 12.0, 1.5, 6.0);
    YScan := YMin + Step * 0.5;
    while YScan < YMax do
    begin
      NX := 0;
      for I := 0 to NCut - 1 do
      begin
        D0 := (-CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
        D1 := (-CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
        if ((D0 <= YScan) and (D1 > YScan)) or ((D1 <= YScan) and (D0 > YScan)) then
        begin
          T := (YScan - D0) / (D1 - D0);
          Ua := (CutSegs[I].A.X + CutSegs[I].A.Y) * 0.7071067811865475;
          Ub := (CutSegs[I].B.X + CutSegs[I].B.Y) * 0.7071067811865475;
          if NX >= Length(Xs) then SetLength(Xs, Max(16, NX * 2));
          Xs[NX] := Ua + (Ub - Ua) * T;
          Inc(NX);
        end;
      end;
      for J := 0 to NX - 2 do
        for K := J + 1 to NX - 1 do
          if Xs[K] < Xs[J] then begin Tmp := Xs[J]; Xs[J] := Xs[K]; Xs[K] := Tmp; end;
      J := 0;
      while J + 1 < NX do
      begin
        { volta de +45 graus: x = (u' - v')/sqrt(2), y = (u' + v')/sqrt(2) }
        AddSeg(Segs, OutN,
          (Xs[J] - YScan) * 0.7071067811865475, (Xs[J] + YScan) * 0.7071067811865475,
          (Xs[J + 1] - YScan) * 0.7071067811865475, (Xs[J + 1] + YScan) * 0.7071067811865475,
          'HACHURA');
        Inc(J, 2);
      end;
      YScan := YScan + Step;
    end;
  end;
  SetLength(Segs, OutN);
end;

end.
