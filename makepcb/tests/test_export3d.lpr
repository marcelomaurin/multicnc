program test_export3d;

{ Exportacao 3D da placa (makepcb_export3d): cada formato e lido de volta por
  quem vai usa-lo - o OpenCascade do MultiCAD para o STEP, o MultiCAD para o
  .mcad, o MultiAssembly para .massembly e .json - e a geometria conferida. }

{$mode objfpc}{$H+}

uses
  Interfaces, Classes, SysUtils, Math, fpjson, jsonparser, FPImage, FPReadPNG,
  multicad_types, multicad_mesh, multicad_occt, multicad_document, multicad_rebuild, multicad_feature,
  multicad_meshimport,
  multiassembly_types, multiassembly_geometry, multiassembly_project, multiassembly_library,
  makepcb_model, makepcb_library, makepcb_board3d, makepcb_export3d;

var
  Checks: Integer = 0;
  Dir: string;
  Lib: TMPLibrary;

procedure Check(Ok: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Writeln('FAIL: ', Msg);
    Halt(1);
  end;
end;

procedure Near(V, Expected, Tol: Double; const Msg: string);
begin
  Check(Abs(V - Expected) <= Tol, Format('%s: %.6f, esperado %.6f', [Msg, V, Expected]));
end;

procedure Step(const S: string; var T0: QWord);
begin
  if GetEnvironmentVariable('EXPORT3D_TIMES') <> '' then
  begin
    Writeln('  ', S, ': ', GetTickCount64 - T0, ' ms');
    Flush(Output);
  end;
  T0 := GetTickCount64;
end;

{ toda aresta aparece uma vez em cada sentido: malha fechada }
procedure CheckClosed(S: TMP3DSolid);
var
  T: TMP3DTris;
  M: TCadMesh;
  I, F: Integer;
  V: Double;
begin
  T := S.Triangles;
  M := TCadMesh.Create;
  try
    F := M.AddPlaneFace('f', V3(0, 0, 0), V3(0, 0, 1));
    V := 0;
    for I := 0 to High(T) do
    begin
      M.AddTriP(T[I].P[0], T[I].P[1], T[I].P[2], F);
      V := V + (T[I].P[0].X * (T[I].P[1].Y * T[I].P[2].Z - T[I].P[1].Z * T[I].P[2].Y) -
        T[I].P[0].Y * (T[I].P[1].X * T[I].P[2].Z - T[I].P[1].Z * T[I].P[2].X) +
        T[I].P[0].Z * (T[I].P[1].X * T[I].P[2].Y - T[I].P[1].Y * T[I].P[2].X)) / 6;
    end;
    Check(M.IsClosed, 'malha fechada: ' + S.Name);
    Check(Abs(V - S.Volume) < 0.03 * S.Volume + 1e-3, Format('volume da malha de %s: %.4f / %.4f', [S.Name, V, S.Volume]));
  finally
    M.Free;
  end;
end;

procedure CheckGLB(const FN: string; Doc: TMPDocument);
var
  F: TFileStream;
  H: array[0..4] of LongWord;
  B: array[0..1] of LongWord;
  Js: string;
  O, V, A: TJSONObject;
  D: TJSONData;
  Bin: TMemoryStream;
  Ms: TMemoryStream;
  Img: TFPMemoryImage;
  Rd: TFPReaderPNG;
  I, X, Y, Dif: Integer;
begin
  F := TFileStream.Create(FN, fmOpenRead);
  Bin := TMemoryStream.Create;
  try
    F.ReadBuffer(H, 20);
    Check((H[0] = $46546C67) and (H[1] = 2) and (H[2] = F.Size) and (H[4] = $4E4F534A) and (H[3] mod 4 = 0), 'GLB: cabecalho');
    SetLength(Js, H[3]);
    F.ReadBuffer(Js[1], H[3]);
    F.ReadBuffer(B, 8);
    Check((B[1] = $004E4942) and (B[0] mod 4 = 0) and (F.Position + B[0] = F.Size), 'GLB: bloco binario');
    Bin.CopyFrom(F, B[0]);
    D := GetJSON(Js);
    try
      O := TJSONObject(D);
      Check(O.FindPath('asset.version').AsString = '2.0', 'GLB: versao');
      for I := 0 to O.Arrays['bufferViews'].Count - 1 do
      begin
        V := O.Arrays['bufferViews'].Objects[I];
        Check((V.Integers['byteOffset'] mod 4 = 0) and
          (V.Integers['byteOffset'] + V.Integers['byteLength'] <= Integer(B[0])), 'GLB: bufferView');
      end;
      for I := 0 to O.Arrays['accessors'].Count - 1 do
      begin
        A := O.Arrays['accessors'].Objects[I];
        Check(A.Integers['count'] mod 3 = 0, 'GLB: triangulos');
      end;
      Check(O.Arrays['images'].Count = 2, 'GLB: textura das duas faces');
      for I := 0 to 1 do
      begin
        V := O.Arrays['bufferViews'].Objects[O.Arrays['images'].Objects[I].Integers['bufferView']];
        Ms := TMemoryStream.Create;
        Img := TFPMemoryImage.Create(1, 1);
        Rd := TFPReaderPNG.Create;
        try
          Bin.Position := V.Integers['byteOffset'];
          Ms.CopyFrom(Bin, V.Integers['byteLength']);
          Ms.SaveToFile(Dir + ChangeFileExt(ExtractFileName(FN), '') + '_face' + IntToStr(I) + '.png');
          Ms.Position := 0;
          Img.LoadFromStream(Ms, Rd);
          Check(Abs(Img.Width / Img.Height - Doc.BoardW / Doc.BoardH) < 0.02, 'GLB: proporcao da textura');
          Dif := 0;
          for Y := 0 to Img.Height - 1 do
            for X := 0 to Img.Width - 1 do
              if Img.Colors[X, Y].Green <> Img.Colors[1, 1].Green then Inc(Dif);
          Check(Dif > 100, 'GLB: textura com desenho na face ' + IntToStr(I));
        finally
          Rd.Free;
          Img.Free;
          Ms.Free;
        end;
      end;
      { metros, Y para cima }
      A := O.Arrays['accessors'].Objects[O.Arrays['meshes'].Objects[0].Arrays['primitives'].Objects[0].Objects['attributes'].Integers['POSITION']];
      Near(A.Arrays['max'].Floats[0], Doc.BoardW / 1000, 1e-6, 'GLB: largura em metros');
    finally
      D.Free;
    end;
  finally
    Bin.Free;
    F.Free;
  end;
end;

procedure CheckDXF(const FN: string; Model: TMP3DModel);
var
  L: TStringList;
  I, Polys, V, F, NV, NF, Loose, Big, BigFaces, P: Integer;
begin
  Loose := 0; Big := 0; BigFaces := 0;
  for I := 0 to Model.Count - 1 do
  begin
    P := 0;
    for V := 0 to High(Model.Solid(I).Loops) do Inc(P, Length(Model.Solid(I).Loops[V].P));
    { tampas em triangulos, laterais em quadrilateros }
    F := Length(Model.Solid(I).Triangles) - P;
    if (F > 32000) or (2 * P > 32000) then begin Inc(Big); Inc(BigFaces, F); end;
  end;
  L := TStringList.Create;
  try
    L.LoadFromFile(FN);
    Check(L.Count mod 2 = 0, 'DXF: pares codigo/valor');
    Check((L[L.Count - 2] = '0') and (L[L.Count - 1] = 'EOF'), 'DXF: EOF');
    Polys := 0; V := 0; F := 0; NV := 0; NF := 0;
    I := 0;
    while I < L.Count do
    begin
      if L[I] = '0' then
      begin
        if L[I + 1] = '3DFACE' then Inc(Loose);
        if L[I + 1] = 'POLYLINE' then
        begin
          Inc(Polys);
          NV := 0; NF := 0; V := 0; F := 0;
        end
        else if L[I + 1] = 'SEQEND' then Check((V = NV) and (F = NF), 'DXF: contagem da malha');
      end
      else if (L[I] = '70') and (L[I + 1] = '192') then Inc(V)
      else if (L[I] = '70') and (L[I + 1] = '128') then Inc(F)
      else if (L[I] = '71') and (NV = 0) then NV := StrToInt(L[I + 1])
      else if (L[I] = '72') and (NF = 0) and (Polys > 0) then NF := StrToInt(L[I + 1])
      else if (Polys > 0) and ((L[I] = '71') or (L[I] = '72') or (L[I] = '73') or (L[I] = '74')) then
        Check((Abs(StrToInt(L[I + 1])) >= 1) and (Abs(StrToInt(L[I + 1])) <= NV), 'DXF: vertice da face');
      Inc(I, 2);
    end;
    Check(Polys = Model.Count - Big, 'DXF: uma malha por solido');
    Check(Loose = BigFaces, Format('DXF: faces soltas %d de %d', [Loose, BigFaces]));
  finally
    L.Free;
  end;
end;

procedure RunBoard(Doc: TMPDocument; const Nm: string; Rebuild: Boolean);
var
  M: TMP3DModel;
  I, N, NB: Integer;
  V, W: Double;
  Base, Err: string;
  Sh, C: TOcctShape;
  Tri: TCadVec3Array;
  D: TCadDocument;
  RB: TCadRebuilder;
  P: TAssemblyProject;
  Part: TAssemblyComponent;
  Am: TAssemblyMesh;
  Bx: TCadBox3;
  T0, T1: QWord;
begin
  T0 := GetTickCount64; T1 := T0;
  M := TMP3DModel.Create(Doc, bfGreen);
  Step('modelo', T1);
  D := nil; RB := nil; P := nil;
  try
    Base := Dir + Nm;
    V := 0;
    N := 0;
    NB := 0;
    for I := 0 to M.Count - 1 do
    begin
      CheckClosed(M.Solid(I));
      V := V + M.Solid(I).Volume;
      Inc(N, Length(M.Solid(I).Triangles));
      if M.Solid(I).Layer = xlBoard then Inc(NB);
    end;
    Check(NB = 1, 'uma placa');
    Step('malhas fechadas', T1);
    M.SaveTo(Base + '.stl', m3STL);
    Step('m3STL', T1);
    M.SaveTo(Base + '.dxf', m3DXF);
    Step('m3DXF', T1);
    M.SaveTo(Base + '.step', m3STEP);
    Step('m3STEP', T1);
    M.SaveTo(Base + '.glb', m3GLB);
    Step('m3GLB', T1);
    M.SaveTo(Base + '.mcad', m3MultiCAD);
    Step('m3MultiCAD', T1);
    M.SaveTo(Base + '.massembly', m3Assembly);
    Step('m3Assembly', T1);
    M.SaveTo(Base + '.json', m3AssemblyPart);
    Step('m3AssemblyPart', T1);
    Writeln(Nm, ': ', M.Count, ' solidos, ', N, ' triangulos, 7 formatos em ', GetTickCount64 - T0, ' ms');

    { STL }
    Tri := CadReadMeshTriangles(Base + '.stl');
    Check(Length(Tri) = 3 * N, 'STL: triangulos');
    Bx := BoxEmpty;
    for I := 0 to High(Tri) do BoxAdd(Bx, Tri[I]);
    Near(Bx.Max.X - Bx.Min.X, Max(Doc.BoardW, Bx.Max.X) - Min(0, Bx.Min.X), 1e-3, 'STL: largura');
    Step('le STL', T1);
    CheckDXF(Base + '.dxf', M);
    Step('le DXF', T1);
    CheckGLB(Base + '.glb', Doc);
    Step('le GLB', T1);

    { STEP e MultiCAD: solidos validos, mesmo volume }
    { a leitura do STEP e de longe a parte lenta; EXPORT3D_STEP=0 a deixa de fora }
    if GetEnvironmentVariable('EXPORT3D_STEP') = '0' then Writeln(Nm, ': STEP e MultiCAD nao conferidos (EXPORT3D_STEP=0)')
    else if OcctAvailable then
    begin
      Sh := OcctCadRead(Base + '.step', 'S', 'step', Err);
      Check(Sh <> nil, 'STEP: leitura ' + Err);
      Step('le STEP', T1);
      Check(OcctComponents(Sh) = M.Count, Format('STEP: %d solidos de %d', [OcctComponents(Sh), M.Count]));
      for I := 0 to M.Count - 1 do
      begin
        C := OcctComponent(Sh, I);
        Check(OcctValid(C), 'STEP: solido valido ' + M.Solid(I).Name);
        W := OcctVolume(C);
        Near(W, M.Solid(I).Volume, 1e-4 * M.Solid(I).Volume + 1e-6, 'STEP: volume ' + M.Solid(I).Name);
        OcctFree(C);
      end;
      Near(OcctVolume(Sh), V, 1e-3 * V, 'STEP: volume total');
      OcctFree(Sh);
      Step('confere STEP', T1);
      D := TCadDocument.Create;
      Check(D.LoadFromFile(Base + '.mcad', Err), 'MultiCAD: ' + Err);
      { a biblioteca inteira tem milhares de corpos: basta abrir o arquivo }
      if Rebuild then
      begin
      RB := TCadRebuilder.Create(D);
      RB.Rebuild;
      Check(RB.BodyCount = M.Count, Format('MultiCAD: %d corpos de %d', [RB.BodyCount, M.Count]));
      Bx := BoxEmpty;
      for I := 0 to RB.Body(0).Mesh.VertCount - 1 do BoxAdd(Bx, RB.Body(0).Mesh.Verts[I]);
      Near(Bx.Max.Y, MP_BOARD_THICKNESS, 1e-6, 'MultiCAD: placa deitada, Y para cima');
      Near(Bx.Max.X, Doc.BoardW, 1e-6, 'MultiCAD: largura');
      end;
    end
    else Writeln('AVISO: OpenCascade ausente, STEP e MultiCAD nao conferidos: ', OcctLoadError);

    Step('MultiCAD', T1);
    { MultiAssembly }
    P := TAssemblyProject.Create;
    P.LoadFromFile(Base + '.massembly');
    Check(P.ComponentCount > 1, 'MultiAssembly: componentes');
    Check(P.Component(0).Kind = ackPCB, 'MultiAssembly: tipo placa');
    if P.ComponentCount > 1 then Check(P.Component(1).Kind = ackOther, 'MultiAssembly: tipo componente');
    for I := 0 to P.ComponentCount - 1 do
    begin
      Part := P.Component(I);
      Check(Length(Part.Geometry) > 0, 'MultiAssembly: geometria de ' + Part.ID);
      BuildMesh(Part.Geometry, Am);
      Near(Am.BoundsMin.X, 0, 0.02, 'MultiAssembly: canto X de ' + Part.ID);
      Near(Am.BoundsMin.Z, 0, 0.02, 'MultiAssembly: canto Z de ' + Part.ID);
      Check(Abs(Am.BoundsMax.X - Part.Size.X) < 0.35, 'MultiAssembly: tamanho X de ' + Part.ID);
      Near(Am.BoundsMax.Z, Part.Size.Z, 0.35, 'MultiAssembly: tamanho Z de ' + Part.ID);
    end;
    Part := TAssemblyLibrary.LoadComponentFromFile(Base + '.json', 'X1', 0, 0, 0);
    Check((Part.Kind = ackPCB) and (Length(Part.Geometry) > P.ComponentCount), 'MultiAssembly: peca da biblioteca');
    Step('MultiAssembly', T1);
  finally
    P.Free;
    RB.Free;
    D.Free;
    M.Free;
  end;
end;

{ um grupo de pecas da biblioteca, metade virada para baixo e girada }
function LibraryBoard(First, Last: Integer): TMPDocument;
var
  I: Integer;
  X, Y, RowH, W, H: Double;
  C: TMPComponent;
  R: TMPRect;
begin
  Result := TMPDocument.Create;
  Result.Name := 'Bibliot'#$C3#$A9'ca d''agua';
  Result.BoardW := 200;
  X := 5; Y := 5; RowH := 0;
  for I := First to Last do
  begin
    C := Result.AddComponent(Lib.Item(I), 0, 0);
    C.Rotation := (I mod 4) * 90;
    C.Flipped := Odd(I);
    R := C.Bounds;
    W := R.MaxX - R.MinX; H := R.MaxY - R.MinY;
    if X + W > 195 then begin X := 5; Y := Y + RowH + 5; RowH := 0; end;
    C.X := X - R.MinX; C.Y := Y - R.MinY;
    X := X + W + 5;
    RowH := Max(RowH, H);
  end;
  Result.BoardH := Y + RowH + 5;
end;

{ furo na borda e furos que se tocam: contorno recortado }
procedure EdgeHoles;
var
  Doc: TMPDocument;
  M: TMP3DModel;
  FP: TMPFootprint;
begin
  Doc := TMPDocument.Create;
  try
    Doc.BoardW := 30; Doc.BoardH := 20;
    FP := Lib.Find('Furo de fixacao M3');
    Doc.AddComponent(FP, 0, 10);
    Doc.AddComponent(FP, 15, 10);
    Doc.AddComponent(FP, 16, 10);
    M := TMP3DModel.Create(Doc, bfBlue);
    try
      CheckClosed(M.Solid(0));
      Check(M.Solid(0).Volume < 30 * 20 * MP_BOARD_THICKNESS - 10, 'furos descontados');
    finally
      M.Free;
    end;
    Doc.BoardW := 0;
    try
      TMP3DModel.Create(Doc, bfBlue).Free;
      Check(False, 'placa sem tamanho deveria falhar');
    except
      on E: Exception do Check(Pos('tamanho', E.Message) > 0, 'aviso de placa sem tamanho');
    end;
  finally
    Doc.Free;
  end;
end;

var
  Doc: TMPDocument;
  Root: string;
  G, Part, Parts, First: Integer;
const
  GROUP = 20;
begin
  { "parte total primeiro": comeca do grupo indicado }
  First := StrToIntDef(ParamStr(3), 1) - 1;
  { "parte total" divide a biblioteca para rodar em paralelo; sem nada, tudo }
  Part := StrToIntDef(ParamStr(1), 1) - 1;
  Parts := Max(1, StrToIntDef(ParamStr(2), 1));
  Root := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../');
  Dir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'export3d_out' + PathDelim;
  ForceDirectories(Dir);
  Lib := TMPLibrary.Create;
  try
    try
      if (Part = 0) and (First = 0) then
      begin
      Doc := TMPDocument.Create;
      try
        Doc.LoadFromFile(Root + 'models/makepcb/pisca_555_roteado.mpcb', @Lib.Find);
        RunBoard(Doc, 'pisca_555', True);
      finally
        Doc.Free;
      end;
      EdgeHoles;
      end;
      for G := First to (Lib.Count - 1) div GROUP do
      begin
        if (G - First) mod Parts <> Part then Continue;
        Doc := LibraryBoard(G * GROUP, Min(Lib.Count, (G + 1) * GROUP) - 1);
        try
          RunBoard(Doc, 'biblioteca' + IntToStr(G + 1), False);
        finally
          Doc.Free;
        end;
      end;
    except
      on E: Exception do
      begin
        Writeln('FAIL: ', E.ClassName, ': ', E.Message);
        Halt(1);
      end;
    end;
  finally
    Lib.Free;
  end;
  Writeln('PASS: ', Checks, ' checks (exportacao 3D)');
end.
