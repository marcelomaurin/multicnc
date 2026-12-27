unit multicad_hlr;

{ MultiCAD - Remocao de linhas ocultas (HLR), linhas de centro automaticas,
  corte por plano e hachura a 45 graus para o desenho 2D (CAD2). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, multicad_types, multicad_mesh, multicad_sheet, multicad_triangulate;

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
procedure CadComputeHlrWithBasis(const Meshes: array of TCadMesh;
  const Right, Up, Fwd: TCadVec3; ShowHidden, SkipCenterlines: Boolean;
  out Segs: THlrSegs; out MinX, MinY, MaxX, MaxY: Double);
const
  FEATURE_ANGLE = 20.0;
  GRID_N = 64;
  DEPTH_TOL = 0.001;
var
  Tris: array of TProjTri;
  NTris: Integer;
  RawEdges: array of record P1, P2: TCadVec3; IsSharp: Boolean; end;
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
        RawEdges[NRaw].IsSharp := (B < 0) or (Cs < CosLim);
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
  { Junta arestas 3D em lacos fechados e aceita como circulo somente se todos
    os vertices forem coplanares e equidistantes do centro (tol 0,02 mm).
    De frente: duas linhas cruzadas (+3 mm). De lado: um eixo (+3 mm).
    Isometrica: nenhuma. }
  type
    TCirc3D = record
      Center, Axis: TCadVec3;
      R: Double;
    end;
    TAxisPair = record
      U1, V1, U2, V2: Double;
    end;
  var
    Used: array of Boolean;
    LoopPts: array of TCadVec3;
    Circs: array of TCirc3D;
    Axes: array of TAxisPair;
    NCirc, NAxes, EI, EJ, NPts, CK: Integer;
    CurP, StartP, NextP, PrevDir, CandDir, Nrm3, C3, PA, PB, PC, AB, AC, N1, N2: TCadVec3;
    BestScore, Score, R3, Den, U1, V1, D1, U2, V2, D2, DotFwd: Double;
    FoundNext, IsCirc, Dup: Boolean;
    AxisUsed: array of Boolean;
    MinT, MaxT, TProj, AxisLen, CrossDist: Double;
    C0, Ax: TCadVec3;
    Buckets: array of array of Integer;
    BCount, BIdx, BI: Integer;

    function SamePt3(const A, B: TCadVec3): Boolean; inline;
    begin
      Result := (Abs(A.X - B.X) < 1e-3) and (Abs(A.Y - B.Y) < 1e-3) and (Abs(A.Z - B.Z) < 1e-3);
    end;

    function PtHash(const P: TCadVec3): Integer; inline;
    var
      HX, HY, HZ: QWord;
    begin
      HX := QWord(Round(P.X * 100.0));
      HY := QWord(Round(P.Y * 100.0));
      HZ := QWord(Round(P.Z * 100.0));
      Result := Integer(((HX * 73856093) xor (HY * 19349663) xor (HZ * 83492791)) and QWord(BCount - 1));
    end;

    procedure AddToBucket(const P: TCadVec3; EdgeIdx: Integer);
    var
      B, L: Integer;
    begin
      B := PtHash(P);
      L := Length(Buckets[B]);
      SetLength(Buckets[B], L + 1);
      Buckets[B][L] := EdgeIdx;
    end;

  begin
    if SkipCenterlines then Exit;
    if NRaw < 12 then Exit;
    SetLength(Used, NRaw);
    for EI := 0 to NRaw - 1 do Used[EI] := False;
    BCount := 16;
    while BCount < NRaw * 2 do BCount := BCount * 2;
    SetLength(Buckets, BCount);
    for EI := 0 to NRaw - 1 do
      if RawEdges[EI].IsSharp then
      begin
        AddToBucket(RawEdges[EI].P1, EI);
        AddToBucket(RawEdges[EI].P2, EI);
      end;
    NCirc := 0; Circs := nil;
    LoopPts := nil;

    for EI := 0 to NRaw - 1 do
    begin
      if Used[EI] or not RawEdges[EI].IsSharp then Continue;
      Used[EI] := True;
      StartP := RawEdges[EI].P1;
      CurP := RawEdges[EI].P2;
      PrevDir := VSub(CurP, StartP);
      if VLen(PrevDir) < 1e-5 then Continue;
      PrevDir := VNorm(PrevDir);

      NPts := 2;
      if Length(LoopPts) < 64 then SetLength(LoopPts, 64);
      LoopPts[0] := StartP;
      LoopPts[1] := CurP;

      while not SamePt3(CurP, StartP) do
      begin
        FoundNext := False;
        BestScore := -2.0;
        NextP := CurP;
        CK := -1;
        BIdx := PtHash(CurP);
        for BI := 0 to High(Buckets[BIdx]) do
        begin
          EJ := Buckets[BIdx][BI];
          if Used[EJ] or not RawEdges[EJ].IsSharp then Continue;
          if SamePt3(RawEdges[EJ].P1, CurP) then
          begin
            CandDir := VSub(RawEdges[EJ].P2, CurP);
            if VLen(CandDir) > 1e-5 then
            begin
              Score := VDot(PrevDir, VNorm(CandDir));
              if Score > BestScore then
              begin
                BestScore := Score;
                NextP := RawEdges[EJ].P2;
                CK := EJ;
                FoundNext := True;
              end;
            end;
          end
          else if SamePt3(RawEdges[EJ].P2, CurP) then
          begin
            CandDir := VSub(RawEdges[EJ].P1, CurP);
            if VLen(CandDir) > 1e-5 then
            begin
              Score := VDot(PrevDir, VNorm(CandDir));
              if Score > BestScore then
              begin
                BestScore := Score;
                NextP := RawEdges[EJ].P1;
                CK := EJ;
                FoundNext := True;
              end;
            end;
          end;
        end;
        if (not FoundNext) or (CK < 0) then Break;
        Used[CK] := True;
        PrevDir := VNorm(VSub(NextP, CurP));
        CurP := NextP;
        if SamePt3(CurP, StartP) then Break;
        if NPts >= Length(LoopPts) then SetLength(LoopPts, NPts * 2);
        LoopPts[NPts] := CurP;
        Inc(NPts);
        if NPts > NRaw then Break;
      end;

      if SamePt3(CurP, StartP) and (NPts >= 12) then
      begin
        { circuncentro 3D de 3 pontos bem espacados }
        PA := LoopPts[0];
        PB := LoopPts[NPts div 3];
        PC := LoopPts[(2 * NPts) div 3];
        AB := VSub(PB, PA);
        AC := VSub(PC, PA);
        Nrm3 := VCross(AB, AC);
        Den := 2.0 * VDot(Nrm3, Nrm3);
        if Den > 1e-10 then
        begin
          N1 := VScale(VCross(Nrm3, AB), VDot(AC, AC));
          N2 := VScale(VCross(AC, Nrm3), VDot(AB, AB));
          C3 := VAdd(PA, VScale(VAdd(N1, N2), 1.0 / Den));
          R3 := VLen(VSub(PA, C3));
          Nrm3 := VNorm(Nrm3);
          IsCirc := (R3 >= 0.5) and (R3 <= 500.0);
          if IsCirc then
          begin
            for CK := 0 to NPts - 1 do
              if (Abs(VLen(VSub(LoopPts[CK], C3)) - R3) > 0.02) or
                 (Abs(VDot(VSub(LoopPts[CK], C3), Nrm3)) > 0.02) then
              begin
                IsCirc := False;
                Break;
              end;
          end;
          if IsCirc then
          begin
            if NCirc >= Length(Circs) then SetLength(Circs, Max(16, NCirc * 2));
            Circs[NCirc].Center := C3;
            Circs[NCirc].Axis := Nrm3;
            Circs[NCirc].R := R3;
            Inc(NCirc);
          end;
        end;
      end;
    end;

    { De frente: 2 linhas cruzadas; de lado: agrupa pares colineares e gera 1 eixo }
    SetLength(AxisUsed, NCirc);
    for EI := 0 to NCirc - 1 do AxisUsed[EI] := False;
    NAxes := 0; Axes := nil;

    for EI := 0 to NCirc - 1 do
    begin
      DotFwd := Abs(VDot(Circs[EI].Axis, Fwd));
      if DotFwd > 0.99 then
      begin
        { circulo de frente na vista }
        ProjPt(Circs[EI].Center, Right, Up, Fwd, U1, V1, D1);
        Dup := False;
        for CK := 0 to EI - 1 do
          if Abs(VDot(Circs[CK].Axis, Fwd)) > 0.99 then
          begin
            ProjPt(Circs[CK].Center, Right, Up, Fwd, U2, V2, D2);
            if Hypot(U1 - U2, V1 - V2) < 0.05 then begin Dup := True; Break; end;
          end;
        if not Dup then
        begin
          AddSeg(OutSegs, OutN, U1 - Circs[EI].R - 3.0, V1, U1 + Circs[EI].R + 3.0, V1, 'CENTRO');
          AddSeg(OutSegs, OutN, U1, V1 - Circs[EI].R - 3.0, U1, V1 + Circs[EI].R + 3.0, 'CENTRO');
        end;
      end
      else if (DotFwd < 0.05) and not AxisUsed[EI] then
      begin
        { circulo de lado: agrupa todos os circulos co-axiais para tracar 1 eixo }
        AxisUsed[EI] := True;
        C0 := Circs[EI].Center;
        Ax := Circs[EI].Axis;
        MinT := 0.0; MaxT := 0.0;
        for EJ := EI + 1 to NCirc - 1 do
        begin
          if AxisUsed[EJ] then Continue;
          if Abs(VDot(Circs[EJ].Axis, Ax)) > 0.99 then
          begin
            TProj := VDot(VSub(Circs[EJ].Center, C0), Ax);
            CrossDist := VLen(VSub(VSub(Circs[EJ].Center, C0), VScale(Ax, TProj)));
            if CrossDist < 0.05 then
            begin
              AxisUsed[EJ] := True;
              MinT := Min(MinT, TProj);
              MaxT := Max(MaxT, TProj);
            end;
          end;
        end;
        AxisLen := MaxT - MinT;
        if AxisLen > 0.1 then
        begin
          ProjPt(VAdd(C0, VScale(Ax, MinT - 3.0)), Right, Up, Fwd, U1, V1, D1);
          ProjPt(VAdd(C0, VScale(Ax, MaxT + 3.0)), Right, Up, Fwd, U2, V2, D2);
          Dup := False;
          for CK := 0 to NAxes - 1 do
            if ((Hypot(Axes[CK].U1 - U1, Axes[CK].V1 - V1) < 0.05) and (Hypot(Axes[CK].U2 - U2, Axes[CK].V2 - V2) < 0.05)) or
               ((Hypot(Axes[CK].U1 - U2, Axes[CK].V1 - V2) < 0.05) and (Hypot(Axes[CK].U2 - U1, Axes[CK].V2 - V1) < 0.05)) then
            begin Dup := True; Break; end;
          if not Dup then
          begin
            if NAxes >= Length(Axes) then SetLength(Axes, Max(16, NAxes * 2));
            Axes[NAxes].U1 := U1; Axes[NAxes].V1 := V1;
            Axes[NAxes].U2 := U2; Axes[NAxes].V2 := V2;
            Inc(NAxes);
            AddSeg(OutSegs, OutN, U1, V1, U2, V2, 'CENTRO');
          end;
        end;
      end;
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

procedure CadComputeViewHLR(const Meshes: array of TCadMesh; V: TCadDrawViewKind;
  ShowHidden: Boolean; out Segs: THlrSegs; out MinX, MinY, MaxX, MaxY: Double);
var
  Right, Up, Fwd: TCadVec3;
begin
  CadViewBasis(V, Right, Up, Fwd);
  CadComputeHlrWithBasis(Meshes, Right, Up, Fwd, ShowHidden, V = dvkIso, Segs, MinX, MinY, MaxX, MaxY);
end;
{$pop}

procedure CadComputeSectionCut(const Meshes: array of TCadMesh;
  ParentView: TCadDrawViewKind; X1, Y1, X2, Y2: Double; FlipSide, NoHatch: Boolean;
  out Segs: THlrSegs; out HatchArea: Double; out MinX, MinY, MaxX, MaxY: Double);
type
  TSeg2 = record A, B: TCadVec2; end;
const
  CAP_FACE_ID = 999999;
var
  PRight, PUp, PFwd, CutN, CutU, CutV, P0, P3A, P3B, P3C: TCadVec3;
  LDX, LDY, LLen, T, D0, D1, D2, Ox, Oy: Double;
  I, TrI, OutN, NS, J, K, PolyN, CapFace: Integer;
  M: TCadMesh;
  Clipped: array of TCadMesh;
  Tr: TCadTri;
  Pts: array[0..2] of TCadVec3;
  Ds: array[0..2] of Double;
  Poly: array[0..3] of TCadVec3;
  CutPts: array[0..1] of TCadVec2;
  CutSegs: array of TSeg2;
  NCut, CrossCount: Integer;
  UsedSeg: array of Boolean;
  Loops: array of TCadPoly2;
  LoopIsHole: array of Boolean;
  NLoops, CurIdx, Nest: Integer;
  CurLoop, TriPts: TCadPoly2;
  Holes: TCadPoly2Array;
  TriIdx: TCadTriIdxArray;
  TriErr: string;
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

  function PtInPoly(const Pt: TCadVec2; const P: TCadPoly2): Boolean;
  var
    PI, PJ: Integer;
  begin
    Result := False;
    PJ := High(P);
    for PI := 0 to High(P) do
    begin
      if ((P[PI].Y > Pt.Y) <> (P[PJ].Y > Pt.Y)) and
         (Pt.X < (P[PJ].X - P[PI].X) * (Pt.Y - P[PI].Y) / (P[PJ].Y - P[PI].Y) + P[PI].X) then
        Result := not Result;
      PJ := PI;
    end;
  end;

  procedure ReversePoly(var P: TCadPoly2);
  var
    L, R: Integer;
    TmpP: TCadVec2;
  begin
    L := 0; R := High(P);
    while L < R do
    begin
      TmpP := P[L]; P[L] := P[R]; P[R] := TmpP;
      Inc(L); Dec(R);
    end;
  end;

  procedure ClipTriToMesh(AMesh: TCadMesh; const A, B, C: TCadVec3; FaceId: Integer);
  var
    VIn: array[0..2] of TCadVec3;
    DIn: array[0..2] of Double;
    EI, ENext: Integer;
    DA, DB, F: Double;
  begin
    VIn[0] := A; VIn[1] := B; VIn[2] := C;
    for EI := 0 to 2 do
    begin
      DIn[EI] := VDot(VSub(VIn[EI], P0), CutN);
      if Abs(DIn[EI]) < 1e-6 then DIn[EI] := -1e-6;
    end;
    if (DIn[0] > 0) and (DIn[1] > 0) and (DIn[2] > 0) then Exit;
    if (DIn[0] <= 0) and (DIn[1] <= 0) and (DIn[2] <= 0) then
    begin
      AMesh.AddTriP(A, B, C, FaceId);
      Exit;
    end;
    PolyN := 0;
    for EI := 0 to 2 do
    begin
      ENext := (EI + 1) mod 3;
      DA := DIn[EI]; DB := DIn[ENext];
      if DA <= 0 then
      begin
        Poly[PolyN] := VIn[EI]; Inc(PolyN);
        if DB > 0 then
        begin
          F := DA / (DA - DB);
          Poly[PolyN] := VAdd(VIn[EI], VScale(VSub(VIn[ENext], VIn[EI]), F));
          Inc(PolyN);
        end;
      end
      else if DB <= 0 then
      begin
        F := DA / (DA - DB);
        Poly[PolyN] := VAdd(VIn[EI], VScale(VSub(VIn[ENext], VIn[EI]), F));
        Inc(PolyN);
      end;
    end;
    if PolyN >= 3 then AMesh.AddTriP(Poly[0], Poly[1], Poly[2], FaceId);
    if PolyN = 4 then AMesh.AddTriP(Poly[0], Poly[2], Poly[3], FaceId);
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
        end;
      end;
    end;
  end;

  if NCut = 0 then Exit;

  { Recorta as malhas pelo plano, fecha a face cortada e roda o HLR padrao }
  SetLength(Clipped, Length(Meshes));
  for I := 0 to High(Meshes) do
    Clipped[I] := nil;
  try
    for I := 0 to High(Meshes) do
    begin
      M := Meshes[I];
      if M = nil then Continue;
      Clipped[I] := TCadMesh.Create(M.Tolerance);
      for J := 0 to M.FaceCount - 1 do
        Clipped[I].AddFace(M.Faces[J]);
      for TrI := 0 to M.TriCount - 1 do
      begin
        Tr := M.Tris[TrI];
        ClipTriToMesh(Clipped[I], M.Verts[Tr.A], M.Verts[Tr.B], M.Verts[Tr.C], Tr.Face);
      end;
    end;

    { Agrupa CutSegs em lacos fechados e tampa a face cortada }
    SetLength(UsedSeg, NCut);
    for I := 0 to NCut - 1 do UsedSeg[I] := False;
    Loops := nil;
    NLoops := 0;
    for I := 0 to NCut - 1 do
    begin
      if UsedSeg[I] then Continue;
      UsedSeg[I] := True;
      SetLength(CurLoop, 2);
      CurLoop[0] := CutSegs[I].A;
      CurLoop[1] := CutSegs[I].B;
      repeat
        CurIdx := -1;
        for J := 0 to NCut - 1 do
        begin
          if UsedSeg[J] then Continue;
          if Hypot(CutSegs[J].A.X - CurLoop[High(CurLoop)].X, CutSegs[J].A.Y - CurLoop[High(CurLoop)].Y) < 1e-3 then
          begin
            UsedSeg[J] := True;
            CurIdx := Length(CurLoop);
            SetLength(CurLoop, CurIdx + 1);
            CurLoop[CurIdx] := CutSegs[J].B;
            Break;
          end
          else if Hypot(CutSegs[J].B.X - CurLoop[High(CurLoop)].X, CutSegs[J].B.Y - CurLoop[High(CurLoop)].Y) < 1e-3 then
          begin
            UsedSeg[J] := True;
            CurIdx := Length(CurLoop);
            SetLength(CurLoop, CurIdx + 1);
            CurLoop[CurIdx] := CutSegs[J].A;
            Break;
          end;
        end;
        if (CurIdx < 0) or
           (Hypot(CurLoop[High(CurLoop)].X - CurLoop[0].X, CurLoop[High(CurLoop)].Y - CurLoop[0].Y) < 1e-3) then
          Break;
      until False;
      if (Length(CurLoop) >= 3) and
         (Hypot(CurLoop[High(CurLoop)].X - CurLoop[0].X, CurLoop[High(CurLoop)].Y - CurLoop[0].Y) < 1e-3) then
      begin
        SetLength(CurLoop, Length(CurLoop) - 1);
        if (Length(CurLoop) >= 3) and (Abs(CadPoly2Area(CurLoop)) > 1e-4) then
        begin
          SetLength(Loops, NLoops + 1);
          Loops[NLoops] := CurLoop;
          Inc(NLoops);
        end;
      end;
    end;

    SetLength(LoopIsHole, NLoops);
    for I := 0 to NLoops - 1 do
    begin
      Nest := 0;
      for J := 0 to NLoops - 1 do
        if (I <> J) and PtInPoly(Loops[I][0], Loops[J]) then Inc(Nest);
      LoopIsHole[I] := (Nest mod 2) = 1;
      if LoopIsHole[I] then
      begin
        if CadPoly2Area(Loops[I]) > 0 then ReversePoly(Loops[I]);
      end
      else
      begin
        if CadPoly2Area(Loops[I]) < 0 then ReversePoly(Loops[I]);
      end;
    end;

    if (Length(Clipped) > 0) and (Clipped[0] <> nil) then
      CapFace := Clipped[0].AddFace(CadFaceInfo('Corte', skPlane, P0, CutN))
    else
      CapFace := -1;
    for I := 0 to NLoops - 1 do
    begin
      if LoopIsHole[I] then Continue;
      Holes := nil;
      for J := 0 to NLoops - 1 do
        if LoopIsHole[J] and PtInPoly(Loops[J][0], Loops[I]) then
        begin
          K := Length(Holes);
          SetLength(Holes, K + 1);
          Holes[K] := Loops[J];
        end;
      if CadTriangulate(Loops[I], Holes, TriPts, TriIdx, TriErr) and (CapFace >= 0) then
      begin
        for K := 0 to High(TriIdx) do
        begin
          P3A := VAdd(P0, VAdd(VScale(CutU, TriPts[TriIdx[K].A].X), VScale(CutV, TriPts[TriIdx[K].A].Y)));
          P3B := VAdd(P0, VAdd(VScale(CutU, TriPts[TriIdx[K].B].X), VScale(CutV, TriPts[TriIdx[K].B].Y)));
          P3C := VAdd(P0, VAdd(VScale(CutU, TriPts[TriIdx[K].C].X), VScale(CutV, TriPts[TriIdx[K].C].Y)));
          Clipped[0].AddTriP(P3A, P3B, P3C, CapFace);
        end;
      end;
    end;

    CadComputeHlrWithBasis(Clipped, CutU, CutV, CutN, False, True, Segs, MinX, MinY, MaxX, MaxY);
    Ox := VDot(P0, CutU);
    Oy := VDot(P0, CutV);
    for I := 0 to High(Segs) do
    begin
      Segs[I].X1 := Segs[I].X1 - Ox;
      Segs[I].Y1 := Segs[I].Y1 - Oy;
      Segs[I].X2 := Segs[I].X2 - Ox;
      Segs[I].Y2 := Segs[I].Y2 - Oy;
    end;
    if Length(Segs) > 0 then
    begin
      MinX := MinX - Ox; MaxX := MaxX - Ox;
      MinY := MinY - Oy; MaxY := MaxY - Oy;
    end;
    OutN := Length(Segs);
  finally
    for I := 0 to High(Clipped) do
      Clipped[I].Free;
  end;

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
