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
  multiphysics_types, multiphysics_vector, multiphysics_geometry, multiphysics_mesh,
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
      if Log <> nil then Log.Add('O arquivo .mcad nao gerou nenhum corpo solido.');
      Exit;
    end;
    P.Clear;
    if Doc.Name <> '' then P.Name := Doc.Name
    else P.Name := ChangeFileExt(ExtractFileName(FN), '');
    AMesh.Clear;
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
        { o calculo usa o bloco que envolve a peca: guarda quanto dele ela ocupa }
        Part.ShapeFill := EnsureRange(Abs(M.Volume) * 1e-9 / ((Hi.X - Lo.X) * (Hi.Y - Lo.Y) * (Hi.Z - Lo.Z)), 1e-6, 1);
        if (Part.ShapeFill < 0.99) and (Log <> nil) then
          Log.Add(Format('Aviso: a peca %s ocupa %.0f%% do bloco que a envolve. O calculo usa o bloco macico, sem furos nem recortes.',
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
    if Log <> nil then
      Log.Add(Format('MultiCAD "%s": %d pecas, %d triangulos.', [P.Name, RB.BodyCount, AMesh.FaceCount]));
    P.Modified := True;
    Info.Ok := AMesh.FaceCount > 0;
    Result := Info.Ok;
  finally
    RB.Free;
    Doc.Free;
  end;
end;

end.
