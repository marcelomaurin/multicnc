unit multiphysics_mcad_import;

{ Importa modelos .mcad do MultiCAD para o MultiPhysics:
  - reconstroi os corpos (TCadRebuilder) mantendo cada corpo como uma peca
    separada no TFEMMesh e no TPhysicsProject;
  - converte milimetros (MultiCAD) para metros (MultiPhysics);
  - preserva as cores por corpo e identifica pecas girantes pelo Rig do .mcad
    ou pelo nome da peca (Rotor, Eixo, Comutador, Ventoinha, Engrenagem). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics,
  multiphysics_types, multiphysics_vector, multiphysics_geometry, multiphysics_mesh, multiphysics_solid, multiphysics_solidmesh,
  multiphysics_project, multiphysics_assembly_import,
  multicad_types, multicad_document, multicad_rebuild, multicad_mesh, multicad_rig;

type
  TMCADPartInfo = record
    Name: string;
    Color: TColor;
    Rotating: Boolean;
    Origin, Axis: TVector3;
    SpeedFactor: Double;
  end;

  TMCADImportResult = record
    Ok: Boolean;
    Parts: array of TMCADPartInfo;
  end;

function ImportMCADFile(const FN: string; P: TPhysicsProject; AMesh: TFEMMesh;
  Log: TStrings; out Info: TMCADImportResult): Boolean;

{ superficie do corpo, em metros; nil se nao for fechada }
function SolidFromCad(M: TCadMesh): TSolidShape;
{ tamanho inicial dos elementos (m) para um volume total em m3 }
function SuggestedMeshSize(Volume: Double): Double;

implementation

function CadColorToLCL(C: Integer): TColor;
begin
  if C < 0 then Exit(clNone);
  Result := RGBToColor((C shr 16) and $FF, (C shr 8) and $FF, C and $FF);
end;

function IsRotatingName(const S: string): Boolean;
var
  L: string;
begin
  L := LowerCase(S);
  Result := (Pos('rotor', L) > 0) or (Pos('eixo', L) > 0) or (Pos('shaft', L) > 0) or
            (Pos('comutador', L) > 0) or (Pos('ventoinha', L) > 0) or (Pos('fan', L) > 0) or
            (Pos('engrenagem', L) > 0) or (Pos('gear', L) > 0) or (Pos('polia', L) > 0) or
            (Pos('armadura', L) > 0);
end;

function BodyDisplayName(B: TCadBody; Index: Integer): string;
var
  S: string;
  P: Integer;
begin
  Result := B.Name;
  if (B.Mesh <> nil) and (B.Mesh.FaceCount > 0) then
  begin
    S := B.Mesh.Faces[0].Name;
    P := Pos('/', S);
    if P > 1 then Result := Copy(S, 1, P - 1);
  end;
  if Result = '' then Result := 'Corpo' + IntToStr(Index + 1);
end;

function FindRigSegmentForBody(Rig: TCadRig; const BodyName: string; M: TCadMesh; out Seg: TCadRigSegment): Boolean;
var
  I, K: Integer;
  L, Pfx, FName: string;
begin
  Result := False;
  if Rig = nil then Exit;
  L := LowerCase(BodyName);
  for I := 0 to Rig.Count - 1 do
  begin
    Seg := Rig.Segments[I];
    if SameText(Seg.Name, BodyName) or SameText(Seg.ID, BodyName) then Exit(True);
    Pfx := LowerCase(Seg.FacePrefixes);
    if Pfx <> '' then
    begin
      if Pos(L, Pfx) > 0 then Exit(True);
      if M <> nil then
        for K := 0 to M.FaceCount - 1 do
        begin
          FName := LowerCase(M.Faces[K].Name);
          if (FName <> '') and (Pos(Copy(FName, 1, Pos('/', FName + '/') - 1), Pfx) > 0) then Exit(True);
        end;
    end;
  end;
end;

{ superficie do corpo, em metros; nil se nao for fechada }
function SolidFromCad(M: TCadMesh): TSolidShape;
var
  I: Integer;
  N: string;
  Map: array of Integer;
begin
  Result := TSolidShape.Create;
  SetLength(Result.Verts, M.VertCount);
  for I := 0 to M.VertCount - 1 do
    Result.Verts[I] := multiphysics_vector.V3(M.Verts[I].X * 0.001, M.Verts[I].Y * 0.001, M.Verts[I].Z * 0.001);
  SetLength(Map, M.FaceCount + 1);
  for I := 0 to High(Map) do Map[I] := -1;
  SetLength(Result.Tris, M.TriCount);
  for I := 0 to M.TriCount - 1 do
  begin
    Result.Tris[I].A := M.Tris[I].A; Result.Tris[I].B := M.Tris[I].B; Result.Tris[I].C := M.Tris[I].C;
    Result.Tris[I].Face := EnsureRange(M.Tris[I].Face, 0, High(Map));
    if Map[Result.Tris[I].Face] < 0 then
    begin
      { mesmo nome que a vista da peca importada mostra }
      N := '';
      if Result.Tris[I].Face < M.FaceCount then N := M.Faces[Result.Tris[I].Face].Name;
      if N = '' then N := 'face' + IntToStr(Max(0, M.Tris[I].Face));
      Map[Result.Tris[I].Face] := Result.FaceIndex('cad/' + N);
    end;
    Result.Tris[I].Face := Map[Result.Tris[I].Face];
  end;
  if not Result.IsClosed or (Result.Volume <= 0) then FreeAndNil(Result);
end;

{ uns 12 mil tetraedros no total, com dois algarismos }
function SuggestedMeshSize(Volume: Double): Double;
var
  D: Double;
begin
  Result := Power(6 * Volume / 12000, 1 / 3);
  D := Power(10, Floor(Log10(Result)) - 1);
  Result := Max(0.0001, Round(Result / D) * D);
end;

{ furos e cantos pedem elementos menores em volta: aumenta o tamanho ate o
  primeiro calculo caber em cerca de 16 mil elementos (segundos, nao minutos) }
function FittedMeshSize(P: TPhysicsProject; H: Double): Double;
var
  I, N: Integer;
  M: TFEMMesh;
  Info: TSolidMeshInfo;
  D: Double;
begin
  N := 0;
  for I := 0 to P.PartCount - 1 do if P.Part(I).Shape <> nil then Inc(N);
  Result := H;
  for I := 0 to P.PartCount - 1 do
  begin
    if P.Part(I).Shape = nil then Continue;
    M := TFEMMesh.Create;
    try
      M.AddPart(P.Part(I).ID);
      if MeshSolid(M, 0, P.Part(I).ID, P.Part(I).Shape, IdentityTransform, Result, Info, 0.02, Max(3000, 16000 div N)) then
        if Info.Coarsened then Result := Info.H;
    finally
      M.Free;
    end;
  end;
  if Result > H then
  begin
    D := Power(10, Floor(Log10(Result)) - 1);
    Result := Ceil(Result / D - 1e-9) * D;
  end;
end;

function ImportMCADFile(const FN: string; P: TPhysicsProject; AMesh: TFEMMesh;
  Log: TStrings; out Info: TMCADImportResult): Boolean;
var
  Doc: TCadDocument;
  RB: TCadRebuilder;
  Err, FaceName, PartID, DispName: string;
  I, K, PartIdx, ElemIdx, BaseNode: Integer;
  B: TCadBody;
  M: TCadMesh;
  T: TCadTri;
  Part: TPhysicsPart;
  Seg: TCadRigSegment;
  Ax: TCadVec3;
  Lo, Hi, P3: TVector3;
  VolSum: Double;
begin
  Result := False;
  Info.Ok := False;
  Info.Parts := nil;
  Doc := TCadDocument.Create;
  RB := TCadRebuilder.Create(Doc);
  try
    if not Doc.LoadFromFile(FN, Err) then
    begin
      if Log <> nil then Log.Add('Erro ao ler .mcad: ' + Err);
      Exit;
    end;
    RB.Rebuild;
    if RB.BodyCount = 0 then
    begin
      if Log <> nil then Log.Add('O arquivo .mcad não gerou nenhum corpo sólido.');
      Exit;
    end;
    P.Clear;
    if Doc.Name <> '' then P.Name := Doc.Name
    else P.Name := ChangeFileExt(ExtractFileName(FN), '');
    AMesh.Clear;
    VolSum := 0;
    SetLength(Info.Parts, RB.BodyCount);
    for I := 0 to RB.BodyCount - 1 do
    begin
      B := RB.Body(I);
      M := B.Mesh;
      DispName := BodyDisplayName(B, I);
      PartID := StringReplace(DispName, ' ', '_', [rfReplaceAll]);
      PartID := StringReplace(PartID, '/', '_', [rfReplaceAll]);
      if PartID = '' then PartID := 'Corpo' + IntToStr(I + 1);
      PartIdx := AMesh.AddPart(PartID);
      Part := TPhysicsPart.Create;
      Part.ID := PartID;
      Part.Name := DispName;
      Part.Kind := 'multicad';
      Part.GeometryFile := FN;
      Part.Material := GuessMaterial(DispName, Doc.Material);
      P.AddPart(Part);

      Info.Parts[I].Name := DispName;
      Info.Parts[I].Color := CadColorToLCL(B.Color);
      Info.Parts[I].Rotating := False;
      Info.Parts[I].Origin := multiphysics_vector.V3(0, 0, 0);
      Info.Parts[I].Axis := multiphysics_vector.V3(0, 0, 1);
      Info.Parts[I].SpeedFactor := 1.0;
      if FindRigSegmentForBody(Doc.Rig, DispName, M, Seg) then
      begin
        Info.Parts[I].Rotating := Seg.Kind = jkRotation;
        Info.Parts[I].Origin := multiphysics_vector.V3(Seg.Pivot.X * 0.001, Seg.Pivot.Y * 0.001, Seg.Pivot.Z * 0.001);
        Ax := CadAxisVector(Seg.Axis);
        Info.Parts[I].Axis := multiphysics_vector.V3(Ax.X, Ax.Y, Ax.Z);
      end
      else if IsRotatingName(DispName) then
      begin
        Info.Parts[I].Rotating := True;
        Info.Parts[I].Origin := multiphysics_vector.V3(0, 0, 0);
        Info.Parts[I].Axis := multiphysics_vector.V3(0, 0, 1);
      end;

      BaseNode := AMesh.NodeCount;
      Lo := multiphysics_vector.V3(1e30, 1e30, 1e30);
      Hi := multiphysics_vector.V3(-1e30, -1e30, -1e30);
      for K := 0 to M.VertCount - 1 do
      begin
        P3 := multiphysics_vector.V3(M.Verts[K].X * 0.001, M.Verts[K].Y * 0.001, M.Verts[K].Z * 0.001);
        AMesh.AddNode(P3);
        Lo := multiphysics_vector.V3(Min(Lo.X, P3.X), Min(Lo.Y, P3.Y), Min(Lo.Z, P3.Z));
        Hi := multiphysics_vector.V3(Max(Hi.X, P3.X), Max(Hi.Y, P3.Y), Max(Hi.Z, P3.Z));
      end;
      if (M.VertCount > 0) and (Hi.X > Lo.X + 1e-6) and (Hi.Y > Lo.Y + 1e-6) and (Hi.Z > Lo.Z + 1e-6) then
      begin
        Part.AddPrimitive(BoxPrim('p0', Lo, multiphysics_vector.VSub(Hi, Lo)));
        { o calculo usa a forma do desenho; se a superficie nao fecha, usa o bloco que envolve a peca e guarda quanto dele ela ocupa }
        Part.Shape := SolidFromCad(M);
        if Part.Shape <> nil then VolSum := VolSum + Part.Shape.Volume
        else
        Part.ShapeFill := EnsureRange(Abs(M.Volume) * 1e-9 / ((Hi.X - Lo.X) * (Hi.Y - Lo.Y) * (Hi.Z - Lo.Z)), 1e-6, 1);
        if (Part.Shape = nil) and (Part.ShapeFill < 0.99) and (Log <> nil) then
          Log.Add(Format('Aviso: a peça %s ocupa %.0f%% do bloco que a envolve. O cálculo usa o bloco maciço, sem furos nem recortes.',
            [PartID, Part.ShapeFill * 100]));
      end;
      ElemIdx := AMesh.AddPartElem(PartIdx);
      for K := 0 to M.TriCount - 1 do
      begin
        T := M.Tris[K];
        if (T.Face >= 0) and (T.Face < M.FaceCount) and (M.Faces[T.Face].Name <> '') then
          FaceName := PartID + '/cad/' + M.Faces[T.Face].Name
        else
          FaceName := PartID + '/cad/face' + IntToStr(Max(0, T.Face));
        AMesh.AddSurfaceTri(ElemIdx, BaseNode + T.A, BaseNode + T.B, BaseNode + T.C, FaceName);
      end;
    end;
    if VolSum > 0 then P.Settings.MeshSize := FittedMeshSize(P, SuggestedMeshSize(VolSum));
    if Log <> nil then
      Log.Add(Format('MultiCAD "%s": %d peças, %d triângulos.', [P.Name, RB.BodyCount, AMesh.FaceCount]));
    P.Modified := True;
    Info.Ok := AMesh.FaceCount > 0;
    Result := Info.Ok;
  finally
    RB.Free;
    Doc.Free;
  end;
end;

end.
