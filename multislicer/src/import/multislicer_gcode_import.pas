unit multislicer_gcode_import;
{$mode objfpc}{$H+}
{ Leitura de G-code FDM para a previa (etapa Previa).

  Converte os movimentos com extrusao em camadas e trajetorias
  (TLayerDataArray), as mesmas que o fatiador gera, para mostrar um G-code
  pronto (do MultiSlicer, Cura, PrusaSlicer, OrcaSlicer, Bambu Studio...).

  - G0/G1 e arcos G2/G3 (I/J, dividido em segmentos de ~0,5 mm);
  - G90/G91 (posicao), M82/M83 (extrusao), G92 (redefine X/Y/Z/E);
  - G20/G21 (polegada/mm);
  - papel da trajetoria pelos comentarios ;TYPE: (PrusaSlicer/Orca/Cura)
    e ;FEATURE: (Bambu Studio); sem comentario = parede interna;
  - camada nova quando a extrusao acontece numa altura Z nova (z-hop e
    deslocamentos nao criam camada).

  Tempo estimado: comprimento / avanco de cada movimento (sem aceleracao),
  ou o tempo do cabecalho quando o fatiador o informa. }
interface
uses Classes, SysUtils, Math, multislicer_pipeline, multisuite_geometry;

type
  TGCodeImportInfo = record
    Layers, Lines, Moves: Integer;
    EstimatedSeconds: Double;
    FilamentMM: Double;
    MinZ, MaxZ: Double;
    MinX, MinY, MaxX, MaxY: Double;
    Slicer: string;                   { fatiador que gerou, se o cabecalho disser }
  end;

{ Lines = conteudo do arquivo; devolve as camadas com extrusao }
function ParseGCodeLayers(Lines: TStrings; out Info: TGCodeImportInfo): TLayerDataArray;
function LoadGCodeLayers(const FN: string; out Info: TGCodeImportInfo): TLayerDataArray;
{ papel a partir do texto de ;TYPE: / ;FEATURE: }
function GCodeRoleFromType(const T: string): TPathRole;

implementation

function InvFloat(const S: string; Def: Double): Double;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(S, Def, FS);
end;

function GCodeRoleFromType(const T: string): TPathRole;
var S: string;
begin
  S := LowerCase(Trim(T));
  if (Pos('support', S) > 0) and ((Pos('interface', S) > 0) or (Pos('transition', S) > 0)) then
    Exit(prSupportInterface);
  if Pos('support', S) > 0 then Exit(prSupport);
  if Pos('raft', S) > 0 then Exit(prRaft);
  if (S = 'brim') then Exit(prBrim);
  if (Pos('skirt', S) > 0) or (Pos('brim', S) > 0) then Exit(prSkirt);
  if (Pos('external', S) > 0) or (Pos('outer', S) > 0) or (S = 'wall-outer') then Exit(prOuterWall);
  if (Pos('perimeter', S) > 0) or (Pos('wall', S) > 0) then Exit(prInnerWall);
  if (Pos('solid', S) > 0) or (Pos('top', S) > 0) or (Pos('bottom', S) > 0) or
     (Pos('skin', S) > 0) or (Pos('bridge', S) > 0) or (Pos('ironing', S) > 0) or
     (Pos('surface', S) > 0) then Exit(prSolidInfill);
  if (Pos('infill', S) > 0) or (S = 'fill') then Exit(prSparseInfill);
  Result := prInnerWall;
end;

{ tempo do cabecalho: "; estimated printing time (normal mode) = 1h 2m 3s",
  ";TIME:3723" (Cura), "; total estimated time: 1h 2m" (Bambu) }
function HeaderSeconds(const C: string; out Secs: Double): Boolean;
var L, Num: string; I: Integer; V: Double;
begin
  Result := False;
  Secs := 0;
  L := LowerCase(C);
  if Pos('time:', L) = 1 then
  begin
    Secs := InvFloat(Trim(Copy(C, 6, MaxInt)), -1);
    Result := Secs > 0;
    Exit;
  end;
  if (Pos('estimated printing time', L) = 0) and (Pos('total estimated time', L) = 0) then Exit;
  I := Pos('=', L);
  if I = 0 then I := Pos(':', L);
  if I = 0 then Exit;
  L := Copy(L, I + 1, MaxInt);
  Num := '';
  for I := 1 to Length(L) do
    case L[I] of
      '0'..'9', '.': Num := Num + L[I];
      'd', 'h', 'm', 's':
        if Num <> '' then
        begin
          V := InvFloat(Num, 0);
          case L[I] of
            'd': Secs := Secs + V * 86400;
            'h': Secs := Secs + V * 3600;
            'm': Secs := Secs + V * 60;
            's': Secs := Secs + V;
          end;
          Num := '';
        end;
    end;
  Result := Secs > 0;
end;

function ParseGCodeLayers(Lines: TStrings; out Info: TGCodeImportInfo): TLayerDataArray;
var
  NL: Integer;
  X, Y, Z, E, F: Double;          { posicao atual (mm) e avanco (mm/min) }
  AbsXYZ, AbsE, Inch: Boolean;
  Role: TPathRole;
  CurZ: Double;                    { Z da camada aberta }
  HaveLayer, InPath: Boolean;
  Calc, HeadSecs: Double;
  Path: TExtrusionPath;

  procedure FlushPath;
  var L: Integer;
  begin
    if InPath and (Length(Path.Points) >= 2) and HaveLayer then
    begin
      L := Length(Result[NL - 1].Paths);
      SetLength(Result[NL - 1].Paths, L + 1);
      Result[NL - 1].Paths[L] := Path;
    end;
    InPath := False;
    Path.Points := nil;
  end;

  procedure AddPoint(PX, PY: Double);
  var N: Integer;
  begin
    N := Length(Path.Points);
    SetLength(Path.Points, N + 1);
    Path.Points[N].X := PX;
    Path.Points[N].Y := PY;
    if PX < Info.MinX then Info.MinX := PX;
    if PY < Info.MinY then Info.MinY := PY;
    if PX > Info.MaxX then Info.MaxX := PX;
    if PY > Info.MaxY then Info.MaxY := PY;
  end;

  { movimento com extrusao de (X,Y,Z) ate (NX,NY,NZ) }
  procedure Extrude(NX, NY, NZ: Double);
  var Prev: Double;
  begin
    if not HaveLayer or (Abs(NZ - CurZ) > 1e-4) then
    begin
      FlushPath;
      if HaveLayer then Prev := CurZ else Prev := 0;
      SetLength(Result, NL + 1);
      Result[NL].Z := NZ;
      Result[NL].Height := NZ - Prev;
      if Result[NL].Height <= 1e-4 then Result[NL].Height := NZ;
      Inc(NL);
      CurZ := NZ;
      HaveLayer := True;
      if NZ < Info.MinZ then Info.MinZ := NZ;
      if NZ > Info.MaxZ then Info.MaxZ := NZ;
    end;
    if InPath and (Path.Role <> Role) then FlushPath;
    if not InPath then
    begin
      Path.Role := Role;
      Path.Closed := False;
      Path.Points := nil;
      AddPoint(X, Y);
      InPath := True;
    end;
    AddPoint(NX, NY);
  end;

var
  I, P, K: Integer;
  Raw, S, Cmd, W: string;
  HasX, HasY, HasZ, HasE, HasI, HasJ: Boolean;
  VX, VY, VZ, VE, VF, VI, VJ, NX, NY, NZ, NE, Dist, Unitk: Double;
  G: Integer;
  { arco }
  CX, CY, R, A0, A1, Sweep, T: Double;
  Segs, J: Integer;
  Words: TStringList;
begin
  Result := nil;
  NL := 0;
  FillChar(Info, SizeOf(Info), 0);
  Info.MinZ := MaxDouble; Info.MaxZ := -MaxDouble;
  Info.MinX := MaxDouble; Info.MinY := MaxDouble; Info.MaxX := -MaxDouble; Info.MaxY := -MaxDouble;
  X := 0; Y := 0; Z := 0; E := 0; F := 1800;
  AbsXYZ := True; AbsE := True; Inch := False;
  Role := prInnerWall;
  HaveLayer := False; InPath := False; CurZ := 0;
  Calc := 0; HeadSecs := 0;
  Words := TStringList.Create;
  try
    Info.Lines := Lines.Count;
    for I := 0 to Lines.Count - 1 do
    begin
      Raw := Lines[I];
      P := Pos(';', Raw);
      if P > 0 then
      begin
        S := Trim(Copy(Raw, P + 1, MaxInt));
        W := LowerCase(S);
        if (Pos('type:', W) = 1) then
        begin
          Role := GCodeRoleFromType(Copy(S, 6, MaxInt));
        end
        else if (Pos('feature:', W) = 1) then
          Role := GCodeRoleFromType(Copy(S, 9, MaxInt))
        else if (HeadSecs = 0) and HeaderSeconds(S, VF) then
          HeadSecs := VF
        else if (Info.Slicer = '') and (Pos('generated by', W) > 0) then
          Info.Slicer := Trim(Copy(S, Pos('generated by', W) + 12, 60))
        else if (Info.Slicer = '') and (Pos('flavor:', W) = 1) then
          Info.Slicer := 'Cura'
        else if (Info.Slicer = '') and (Pos('multislicer', W) > 0) then
          Info.Slicer := 'MultiSlicer';
        Raw := Copy(Raw, 1, P - 1);
      end;
      S := UpperCase(Trim(Raw));
      if S = '' then Continue;
      { palavras: G1 X10 Y20 ... (aceita "G1X10Y20") }
      Words.Clear;
      K := 1;
      while K <= Length(S) do
      begin
        if S[K] in ['A'..'Z'] then
        begin
          W := S[K];
          Inc(K);
          while (K <= Length(S)) and (S[K] in ['0'..'9', '.', '-', '+']) do
          begin
            W := W + S[K];
            Inc(K);
          end;
          Words.Add(W);
        end
        else Inc(K);
      end;
      if Words.Count = 0 then Continue;
      Cmd := Words[0];
      if Cmd = 'G90' then begin AbsXYZ := True; AbsE := True; Continue; end;
      if Cmd = 'G91' then begin AbsXYZ := False; AbsE := False; Continue; end;
      if Cmd = 'M82' then begin AbsE := True; Continue; end;
      if Cmd = 'M83' then begin AbsE := False; Continue; end;
      if Cmd = 'G20' then begin Inch := True; Continue; end;
      if Cmd = 'G21' then begin Inch := False; Continue; end;
      if Inch then Unitk := 25.4 else Unitk := 1;
      HasX := False; HasY := False; HasZ := False; HasE := False; HasI := False; HasJ := False;
      VX := 0; VY := 0; VZ := 0; VE := 0; VF := 0; VI := 0; VJ := 0;
      for K := 1 to Words.Count - 1 do
      begin
        W := Words[K];
        case W[1] of
          'X': begin HasX := True; VX := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
          'Y': begin HasY := True; VY := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
          'Z': begin HasZ := True; VZ := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
          'E': begin HasE := True; VE := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
          'F': F := InvFloat(Copy(W, 2, MaxInt), F) * Unitk;
          'I': begin HasI := True; VI := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
          'J': begin HasJ := True; VJ := InvFloat(Copy(W, 2, MaxInt), 0) * Unitk; end;
        end;
      end;
      if Cmd = 'G92' then
      begin
        if HasX then X := VX;
        if HasY then Y := VY;
        if HasZ then Z := VZ;
        if HasE then E := VE;
        if not (HasX or HasY or HasZ or HasE) then E := 0;
        Continue;
      end;
      if (Cmd = 'G0') or (Cmd = 'G00') then G := 0
      else if (Cmd = 'G1') or (Cmd = 'G01') then G := 1
      else if (Cmd = 'G2') or (Cmd = 'G02') then G := 2
      else if (Cmd = 'G3') or (Cmd = 'G03') then G := 3
      else Continue;

      if AbsXYZ then
      begin
        if HasX then NX := VX else NX := X;
        if HasY then NY := VY else NY := Y;
        if HasZ then NZ := VZ else NZ := Z;
      end
      else
      begin
        NX := X + VX; NY := Y + VY; NZ := Z + VZ;
      end;
      if HasE then
      begin
        if AbsE then NE := VE else NE := E + VE;
      end
      else NE := E;
      Inc(Info.Moves);

      Dist := Hypot(NX - X, NY - Y);
      if (G >= 2) and (HasI or HasJ) then
      begin
        CX := X + VI; CY := Y + VJ;
        R := Hypot(VI, VJ);
        A0 := ArcTan2(Y - CY, X - CX);
        A1 := ArcTan2(NY - CY, NX - CX);
        Sweep := A1 - A0;
        if G = 2 then begin if Sweep >= 0 then Sweep := Sweep - 2 * Pi; end
        else begin if Sweep <= 0 then Sweep := Sweep + 2 * Pi; end;
        Dist := Abs(Sweep) * R;
      end;
      if (F > 0) and (Dist > 0) then Calc := Calc + Dist / (F / 60)
      else if (F > 0) and (Abs(NZ - Z) > 0) then Calc := Calc + Abs(NZ - Z) / (F / 60);

      if (NE > E + 1e-6) and (Dist > 1e-6) then
      begin
        Info.FilamentMM := Info.FilamentMM + (NE - E);
        if (G >= 2) and (HasI or HasJ) then
        begin
          Segs := Max(2, Ceil(Dist / 0.5));
          for J := 1 to Segs do
          begin
            T := A0 + Sweep * J / Segs;
            if J = Segs then Extrude(NX, NY, NZ)
            else Extrude(CX + R * Cos(T), CY + R * Sin(T), NZ);
            { o ponto intermediario vira a origem do proximo segmento }
            if J < Segs then begin X := CX + R * Cos(T); Y := CY + R * Sin(T); end;
          end;
        end
        else
          Extrude(NX, NY, NZ);
      end
      else
      begin
        { deslocamento, retracao ou so Z: fecha a trajetoria }
        { E subindo parado = recuperacao da retracao: nao soma filamento }
        if (Dist > 1e-6) or (Abs(NZ - Z) > 1e-6) then FlushPath;
      end;
      X := NX; Y := NY; Z := NZ; E := NE;
    end;
    FlushPath;
  finally
    Words.Free;
  end;
  Info.Layers := NL;
  if HeadSecs > 0 then Info.EstimatedSeconds := HeadSecs else Info.EstimatedSeconds := Calc;
  if NL = 0 then
  begin
    Info.MinZ := 0; Info.MaxZ := 0;
    Info.MinX := 0; Info.MinY := 0; Info.MaxX := 0; Info.MaxY := 0;
  end;
end;

function LoadGCodeLayers(const FN: string; out Info: TGCodeImportInfo): TLayerDataArray;
var L: TStringList;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(FN);
    Result := ParseGCodeLayers(L, Info);
  finally
    L.Free;
  end;
end;

end.
