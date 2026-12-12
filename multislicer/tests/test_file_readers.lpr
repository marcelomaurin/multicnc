program test_file_readers;
{ Leitores do MultiSlicer: OBJ (malha), G-code (camadas da previa) e
  CTB/CBDDLP (camadas de resina). O CTB e montado aqui mesmo, byte a byte,
  no formato do CHITUBOX (cabecalho, tabela de camadas e RLE), com e sem a
  chave de embaralhamento. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, multislicer_types, multislicer_mesh, multislicer_obj,
  multislicer_pipeline, multislicer_gcode_import, multislicer_ctb, multislicer_stl;

var Failures: Integer = 0;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if Cond then Writeln('ok   ', Msg)
  else begin Writeln('FAIL ', Msg); Inc(Failures); end;
end;

function TempName(const Ext: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir) + 'ms_readers_' + IntToStr(GetProcessID) + Ext;
end;

{ ---------------- OBJ ---------------- }

procedure TestOBJ;
var L: TStringList; M: TMesh; FN: string;
begin
  FN := TempName('.obj');
  L := TStringList.Create; M := TMesh.Create;
  try
    { cubo 10 mm: faces quadradas, indices com barras e negativos }
    L.Add('# cubo'); L.Add('o Cubo');
    L.Add('v 0 0 0'); L.Add('v 10 0 0'); L.Add('v 10 10 0'); L.Add('v 0 10 0');
    L.Add('v 0 0 10'); L.Add('v 10 0 10'); L.Add('v 10 10 10'); L.Add('v 0 10 10');
    L.Add('vn 0 0 1'); L.Add('vt 0 0');
    L.Add('f 1/1/1 4/1/1 3/1/1 2/1/1');
    L.Add('f 5//1 6//1 7//1 8//1');
    L.Add('f 1 2 6 5'); L.Add('f 2 3 7 6'); L.Add('f 3 4 8 7');
    L.Add('f -8 -4 -1 -5');   { 1 5 8 4 }
    L.SaveToFile(FN);
    Check(TOBJImporter.Load(FN, M), 'OBJ loads');
    Check(M.Count = 12, Format('OBJ cube = 12 triangles (got %d)', [M.Count]));
    Check(SameValue(M.MaxZ, 10) and SameValue(M.MinZ, 0), 'OBJ cube height 10 mm');
    L.Clear; L.Add('v 0 0 0'); L.Add('f 1 2 3'); L.SaveToFile(FN);
    try
      TOBJImporter.Load(FN, M);
      Check(False, 'OBJ with bad index raises');
    except
      on E: Exception do Check(Pos('indice', E.Message) > 0, 'OBJ with bad index raises');
    end;
  finally
    L.Free; M.Free; DeleteFile(FN);
  end;
end;

{ ---------------- G-code ---------------- }

procedure AddBox(M: TMesh; X0, Y0, Z0, X1, Y1, Z1: Double);
  function V(X, Y, Z: Double): TVec3; begin Result.X := X; Result.Y := Y; Result.Z := Z; end;
  procedure Q(const A, B, C, D: TVec3);
  var T: TTriangle;
  begin
    T.A := A; T.B := B; T.C := C; M.Add(T);
    T.A := A; T.B := C; T.C := D; M.Add(T);
  end;
begin
  Q(V(X0,Y0,Z0), V(X0,Y1,Z0), V(X1,Y1,Z0), V(X1,Y0,Z0));
  Q(V(X0,Y0,Z1), V(X1,Y0,Z1), V(X1,Y1,Z1), V(X0,Y1,Z1));
  Q(V(X0,Y0,Z0), V(X1,Y0,Z0), V(X1,Y0,Z1), V(X0,Y0,Z1));
  Q(V(X1,Y0,Z0), V(X1,Y1,Z0), V(X1,Y1,Z1), V(X1,Y0,Z1));
  Q(V(X1,Y1,Z0), V(X0,Y1,Z0), V(X0,Y1,Z1), V(X1,Y1,Z1));
  Q(V(X0,Y1,Z0), V(X0,Y0,Z0), V(X0,Y0,Z1), V(X0,Y1,Z1));
end;

function DefaultSettings: TSliceSettings;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Printer.Name := 'Teste'; Result.Printer.BedX := 220; Result.Printer.BedY := 220; Result.Printer.MaxZ := 250;
  Result.Printer.Nozzle := 0.4; Result.Printer.FilamentDiameter := 1.75;
  Result.Printer.HotendTemp := 210; Result.Printer.BedTemp := 60;
  Result.LayerHeight := 0.2; Result.FirstLayerHeight := 0.2; Result.LineWidth := 0.45;
  Result.Walls := 2; Result.TopLayers := 3; Result.BottomLayers := 3; Result.InfillDensity := 0.2;
  Result.WallSpeed := 40; Result.OuterWallSpeed := 30; Result.InfillSpeed := 60; Result.FirstLayerSpeed := 20;
  Result.TravelSpeed := 150; Result.RetractLength := 0.8; Result.RetractSpeed := 35; Result.RetractMinTravel := 1;
  Result.SkirtLoops := 1; Result.SkirtDistance := 3; Result.FanFromLayer := 2; Result.FilamentDensity := 1.24;
  Result.FanPercent := 100; Result.MaxVolumetricFlow := 15; Result.MaxPrintSpeed := 150; Result.MaxTravelSpeed := 200;
  Result.MaxZSpeed := 5; Result.MaxHotendTemp := 260; Result.MaxBedTemp := 110; Result.FlowPercent := 100;
  Result.HeatedBed := True; Result.Adhesion := adSkirt; Result.ObjectName := 'caixa';
end;

procedure TestGCode;
var
  M: TMesh; E: TModernSlicer; G, L: TStringList; R: TSliceReport;
  Info: TGCodeImportInfo; Lay: TLayerDataArray; I, J, Walls: Integer; HasArc: Boolean;
begin
  M := TMesh.Create; E := TModernSlicer.Create; G := TStringList.Create; L := TStringList.Create;
  try
    { G-code do proprio MultiSlicer: mesmas camadas do fatiador }
    AddBox(M, 50, 50, 0, 70, 70, 4);
    R := E.Slice(M, DefaultSettings, G);
    Lay := ParseGCodeLayers(G, Info);
    Check(Info.Layers = R.Layers, Format('MultiSlicer G-code: %d layers read, slicer made %d', [Info.Layers, R.Layers]));
    Check(SameValue(Info.MaxZ, R.MaxZ, 0.01), Format('MultiSlicer G-code top Z %.2f', [Info.MaxZ]));
    Check(SameValue(Info.MinX, 50, 4) and SameValue(Info.MaxX, 70, 4), 'G-code XY area near the box (skirt included)');
    Check(Abs(Info.FilamentMM - R.FilamentMM) < Max(1, R.FilamentMM * 0.02),
      Format('filament %.1f mm vs slicer %.1f mm', [Info.FilamentMM, R.FilamentMM]));
    Walls := 0;
    for I := 0 to High(Lay[2].Paths) do if Lay[2].Paths[I].Role = prOuterWall then Inc(Walls);
    Check(Walls > 0, 'outer wall role read from ;TYPE:');
    Check(Info.EstimatedSeconds > 10, 'time estimated');

    { estilo Cura: ;TYPE:WALL-OUTER, relativo (M83), arco G2, z-hop }
    L.Add(';FLAVOR:Marlin'); L.Add(';TIME:600'); L.Add('G21'); L.Add('G90'); L.Add('M83');
    L.Add('G1 Z0.3 F600'); L.Add(';LAYER:0'); L.Add(';TYPE:WALL-OUTER');
    L.Add('G0 X10 Y10'); L.Add('G1 X20 Y10 E0.5 F1200'); L.Add('G1 X20 Y20 E0.5');
    L.Add(';TYPE:FILL'); L.Add('G1 X10 Y20 E0.5');
    L.Add('G1 Z0.7'); L.Add('G0 X15 Y15'); L.Add('G1 Z0.5');      { z-hop: nao e camada }
    L.Add(';LAYER:1'); L.Add(';TYPE:SKIN');
    L.Add('G0 X30 Y20'); L.Add('G2 X20 Y30 I-10 J0 E1.0');        { quarto de circulo, raio 10 }
    Lay := ParseGCodeLayers(L, Info);
    Check(Info.Layers = 2, Format('Cura style: 2 layers (got %d)', [Info.Layers]));
    Check(SameValue(Lay[0].Z, 0.3) and SameValue(Lay[1].Z, 0.5) and SameValue(Lay[1].Height, 0.2, 1e-6), 'layer Z and height');
    Check((Length(Lay[0].Paths) = 2) and (Lay[0].Paths[0].Role = prOuterWall) and (Lay[0].Paths[1].Role = prSparseInfill),
      'Cura roles WALL-OUTER and FILL');
    HasArc := (Length(Lay[1].Paths) = 1) and (Lay[1].Paths[0].Role = prSolidInfill) and (Length(Lay[1].Paths[0].Points) > 10);
    if HasArc then
      for J := 0 to High(Lay[1].Paths[0].Points) do
        with Lay[1].Paths[0].Points[J] do
          if Abs(Hypot(X - 20, Y - 20) - 10) > 0.01 then HasArc := False;
    Check(HasArc, 'G2 arc split into points on the circle');
    Check(SameValue(Info.EstimatedSeconds, 600), 'header ;TIME: used');
    Check(SameValue(Info.FilamentMM, 2.5, 1e-6), 'relative E summed');
  finally
    M.Free; E.Free; G.Free; L.Free;
  end;
end;

{ ---------------- CTB ---------------- }

type
  TLayerImg = array of Byte;

{ RLE do CTB: 7 bits de cinza; bit 7 = segue comprimento (1..4 bytes) }
procedure EncodeCtb(const Img: TLayerImg; Dst: TStream);
var I, Run: Integer; G: Byte;
  procedure PutB(V: Byte); begin Dst.WriteByte(V); end;
begin
  I := 0;
  while I <= High(Img) do
  begin
    G := Img[I] shr 1;
    Run := 1;
    while (I + Run <= High(Img)) and ((Img[I + Run] shr 1) = G) and (Run < $FFFFFFF) do Inc(Run);
    if Run = 1 then PutB(G)
    else
    begin
      PutB(G or $80);
      if Run <= $7F then PutB(Run)
      else if Run <= $3FFF then begin PutB($80 or (Run shr 8)); PutB(Run and $FF); end
      else if Run <= $1FFFFF then begin PutB($C0 or (Run shr 16)); PutB((Run shr 8) and $FF); PutB(Run and $FF); end
      else begin PutB($E0 or (Run shr 24)); PutB((Run shr 16) and $FF); PutB((Run shr 8) and $FF); PutB(Run and $FF); end;
    end;
    Inc(I, Run);
  end;

end;

procedure W32(S: TStream; V: LongWord); begin S.WriteDWord(NtoLE(V)); end;
procedure WF(S: TStream; V: Single); begin S.WriteBuffer(V, 4); end;
procedure W16(S: TStream; V: Word); begin S.WriteWord(NtoLE(V)); end;

{ camada I: retangulo que cresce, borda cinza }
function MakeLayer(W, H, I: Integer): TLayerImg;
var X, Y: Integer;
begin
  Result := nil;
  SetLength(Result, W * H);
  for Y := 10 to 10 + 5 + I do
    for X := 20 to 60 do
      Result[Y * W + X] := 255;
  for X := 20 to 60 do Result[(11 + 5 + I) * W + X] := 128;
end;

procedure WriteCtb(const FN: string; W, H, N: Integer; Key: LongWord; Version: LongWord);
var
  F: TFileStream; Data: array of TBytes; M: TMemoryStream; I, TablePos, DataPos: Integer;
  Img: TLayerImg; B: TBytes;
begin
  SetLength(Data, N);
  for I := 0 to N - 1 do
  begin
    Img := MakeLayer(W, H, I);
    M := TMemoryStream.Create;
    try
      EncodeCtb(Img, M);
      B := nil; SetLength(B, M.Size);
      Move(M.Memory^, B[0], M.Size);
    finally
      M.Free;
    end;
    CtbLayerCrypt(Key, I, B);   { embaralha (a operacao e simetrica) }
    Data[I] := B;
  end;
  F := TFileStream.Create(FN, fmCreate);
  try
    TablePos := 112;
    DataPos := TablePos + N * 36;
    W32(F, CTB_MAGIC_CTB); W32(F, Version);
    WF(F, 68.04); WF(F, 120.96); WF(F, 150);           { mesa }
    W32(F, 0); W32(F, 0);
    WF(F, N * 0.05); WF(F, 0.05); WF(F, 2.5); WF(F, 30); WF(F, 1);
    W32(F, 2); W32(F, W); W32(F, H);
    W32(F, 0); W32(F, TablePos); W32(F, N); W32(F, 0); W32(F, 1234); W32(F, 1);
    W32(F, 0); W32(F, 0); W32(F, 4);
    W16(F, 255); W16(F, 255);
    W32(F, Key); W32(F, 0); W32(F, 0);
    for I := 0 to N - 1 do
    begin
      WF(F, (I + 1) * 0.05); WF(F, IfThen(I < 2, 30, 2.5)); WF(F, 1);
      W32(F, DataPos); W32(F, Length(Data[I])); W32(F, 0); W32(F, 84); W32(F, 0); W32(F, 0);
      Inc(DataPos, Length(Data[I]));
    end;
    for I := 0 to N - 1 do F.WriteBuffer(Data[I][0], Length(Data[I]));
  finally
    F.Free;
  end;
end;

procedure TestCtb(Key: LongWord);
var FN: string; C: TCtbFile; Img: TBytes; Ref: TLayerImg; I, K, Bad: Integer;
begin
  FN := TempName('.ctb');
  WriteCtb(FN, 96, 64, 6, Key, 3);
  C := TCtbFile.Create;
  try
    C.LoadFromFile(FN);
    Check((C.ResX = 96) and (C.ResY = 64) and (C.LayerCount = 6), Format('CTB key=%x header: %dx%d, %d layers', [Key, C.ResX, C.ResY, C.LayerCount]));
    Check(SameValue(C.LayerHeight, 0.05, 1e-6) and (C.BottomLayers = 2) and SameValue(C.LayerZ(5), 0.3, 1e-5), 'CTB layer data');
    Bad := 0;
    for I := 0 to C.LayerCount - 1 do
    begin
      C.DecodeLayer(I, Img);
      Ref := MakeLayer(96, 64, I);
      for K := 0 to High(Ref) do
        if Abs(Integer(Img[K]) - Integer(Ref[K])) > 1 then Inc(Bad);
    end;
    Check(Bad = 0, Format('CTB key=%x: all pixels match (%d wrong)', [Key, Bad]));
  finally
    C.Free; DeleteFile(FN);
  end;
end;

procedure TestCtbErrors;
var FN: string; F: TFileStream; C: TCtbFile; I: Integer;
begin
  FN := TempName('.ctb');
  F := TFileStream.Create(FN, fmCreate);
  try
    F.WriteDWord(NtoLE(LongWord(CTB_MAGIC_ENCRYPTED)));
    for I := 1 to 40 do F.WriteDWord(0);
  finally
    F.Free;
  end;
  C := TCtbFile.Create;
  try
    try
      C.LoadFromFile(FN);
      Check(False, 'encrypted CTB is refused');
    except
      on E: ECtbError do Check(Pos('criptografado', E.Message) > 0, 'encrypted CTB is refused with a clear message');
    end;
  finally
    C.Free; DeleteFile(FN);
  end;
end;

begin
  TestOBJ;
  TestGCode;
  TestCtb(0);
  TestCtb($12345678);
  TestCtbErrors;
  if Failures > 0 then
  begin
    Writeln(Failures, ' falha(s)');
    Halt(1);
  end;
  Writeln('Leitores OBJ, G-code e CTB: OK');
end.
