unit routeart_project;

{ Projeto do RouterArt (.rart): une o desenho do LaserArt (TLADocument) ao
  motor CAM do MakeRouter (TMRProject), ligando camadas (0..29) a percursos.

  - Formato .rart: JSON versionado ("format": "routerart", "version": 1) com
    "drawing", "cam" (sem formas duplicadas) e "ops".
  - Abrir .lart cria um projeto com o desenho e sem operacoes.
  - SyncShapes converte ShapeWorldPaths de cada vetor em TMRShape (skPolyline)
    antes de calcular os percursos. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  laserart_model, laserart_geom, laserart_stroke,
  laserpcb_geom, makerouter_types, makerouter_project, makerouter_gcode,
  routeart_relief;

const
  RA_FILE_EXT = '.rart';

type
  TRAOperation = record
    Layer: Integer;
    ToolpathId: Integer;
  end;

  TRAProject = class
  private
    procedure ClearCamShapes;
    procedure AssignFrom(Src: TRAProject);
  public
    Name: string;
    FileName: string;
    Drawing: TLADocument;
    Cam: TMRProject;
    Ops: array of TRAOperation;
    ReliefComps: TRAReliefComponents;
    Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function OpCount: Integer;
    function AddOp(ALayer, AToolpathId: Integer): Integer;
    function FindOpByToolpath(AToolpathId: Integer): Integer;
    procedure RemoveOp(Index: Integer);
    procedure SyncShapes;
    procedure SortToolpathsForOutput;
    function BuildPrograms(SingleFile: Boolean): TMRPrograms;
    { AMaxBytes = 0: limite do MultiCNC. Acima dele nenhum arquivo e gravado }
    function SavePrograms(Progs: TMRPrograms; const Folder, Base: string;
      AMaxBytes: Int64 = 0): TStringList;
    function ToJSON: string;
    procedure FromJSON(const S: string);
    procedure SaveToFile(const FN: string);
    procedure LoadFromFile(const FN: string);
  end;

implementation

uses
  {$IFDEF WINDOWS} Windows, {$ENDIF}
  multisuite_limits;

function ReadTextFileUTF8(const FN: string): string;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(FN);
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

function ReplaceWith(const NewFN, FN: string): Boolean;
begin
  {$IFDEF WINDOWS}
  Result := MoveFileExW(PWideChar(UTF8Decode(NewFN)), PWideChar(UTF8Decode(FN)),
    MOVEFILE_REPLACE_EXISTING or 8 { MOVEFILE_WRITE_THROUGH });
  {$ELSE}
  Result := RenameFile(NewFN, FN);
  {$ENDIF}
end;

procedure WriteTextFileAtomic(const FN, Content: string);
var
  TmpFN: string;
  FS: TFileStream;
  Bytes: RawByteString;
begin
  TmpFN := FN + '.tmp';
  Bytes := UTF8Encode(Content);
  FS := TFileStream.Create(TmpFN, fmCreate);
  try
    if Length(Bytes) > 0 then
      FS.WriteBuffer(Bytes[1], Length(Bytes));
  finally
    FS.Free;
  end;
  { troca de uma vez: se falhar, o arquivo anterior continua inteiro }
  if not ReplaceWith(TmpFN, FN) then
  begin
    SysUtils.DeleteFile(TmpFN);
    raise Exception.Create('Nao foi possivel gravar o arquivo: ' + FN);
  end;
end;

{ TRAProject }

constructor TRAProject.Create;
begin
  inherited Create;
  Drawing := TLADocument.Create;
  Cam := TMRProject.Create;
  Clear;
end;

destructor TRAProject.Destroy;
begin
  Drawing.Free;
  Cam.Free;
  inherited Destroy;
end;

procedure TRAProject.Clear;
begin
  Name := 'Projeto RouterArt';
  FileName := '';
  Drawing.Clear;
  Cam.Clear;
  Drawing.BedW := Cam.Material.Width;
  Drawing.BedH := Cam.Material.Height;
  SetLength(Ops, 0);
  SetLength(ReliefComps, 0);
  Modified := False;
end;

procedure TRAProject.ClearCamShapes;
var
  I: Integer;
begin
  for I := Cam.ShapeCount - 1 downto 0 do
    Cam.DeleteShape(Cam.Shapes[I].Id);
end;

procedure TRAProject.AssignFrom(Src: TRAProject);
var
  I: Integer;
begin
  Name := Src.Name;
  FileName := Src.FileName;
  Drawing.FromJSON(Src.Drawing.ToJSON);
  Cam.FromJSON(Src.Cam.ToJSON);
  SetLength(Ops, Length(Src.Ops));
  for I := 0 to High(Src.Ops) do
    Ops[I] := Src.Ops[I];
  SetLength(ReliefComps, Length(Src.ReliefComps));
  for I := 0 to High(Src.ReliefComps) do
  begin
    ReliefComps[I] := Src.ReliefComps[I];
    ReliefComps[I].Paths := Copy(Src.ReliefComps[I].Paths);
  end;
  Modified := Src.Modified;
end;

function TRAProject.OpCount: Integer;
begin
  Result := Length(Ops);
end;

function TRAProject.AddOp(ALayer, AToolpathId: Integer): Integer;
begin
  Result := Length(Ops);
  SetLength(Ops, Result + 1);
  Ops[Result].Layer := EnsureRange(ALayer, 0, LA_LAYER_COUNT - 1);
  Ops[Result].ToolpathId := AToolpathId;
  Modified := True;
end;

function TRAProject.FindOpByToolpath(AToolpathId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Ops) do
    if Ops[I].ToolpathId = AToolpathId then Exit(I);
  Result := -1;
end;

procedure TRAProject.RemoveOp(Index: Integer);
var
  I: Integer;
begin
  if (Index < 0) or (Index >= Length(Ops)) then Exit;
  for I := Index to High(Ops) - 1 do
    Ops[I] := Ops[I + 1];
  SetLength(Ops, Length(Ops) - 1);
  Modified := True;
end;

procedure TRAProject.SyncShapes;
type
  TIntArr = array of Integer;
var
  CenterIds, RegionIds: array[0..LA_LAYER_COUNT - 1] of TIntArr;
  I, J, K, L, N: Integer;
  Sh: TLAShape;
  WPaths, RPaths: TLAPaths;
  MRSh: TMRShape;
  T: TMRToolpath;
  UseRegion: Boolean;
  Added: TIntArr;

  function AppendMRPaths(const Paths: TLAPaths; const ShName: string): TIntArr;
  var
    PIdx, PtIdx, M: Integer;
  begin
    SetLength(Result, 0);
    for PIdx := 0 to High(Paths) do
    begin
      if Length(Paths[PIdx].Pts) < 2 then Continue;
      MRSh := TMRShape.Create(makerouter_project.skPolyline);
      MRSh.Name := ShName;
      MRSh.Closed := Paths[PIdx].Closed;
      SetLength(MRSh.Points, Length(Paths[PIdx].Pts));
      for PtIdx := 0 to High(Paths[PIdx].Pts) do
      begin
        MRSh.Points[PtIdx].X := Paths[PIdx].Pts[PtIdx].X;
        MRSh.Points[PtIdx].Y := Paths[PIdx].Pts[PtIdx].Y;
      end;
      Cam.AddShape(MRSh);
      M := Length(Result);
      SetLength(Result, M + 1);
      Result[M] := MRSh.Id;
    end;
  end;

begin
  Drawing.BedW := Cam.Material.Width;
  Drawing.BedH := Cam.Material.Height;

  for L := 0 to LA_LAYER_COUNT - 1 do
  begin
    SetLength(CenterIds[L], 0);
    SetLength(RegionIds[L], 0);
  end;

  ClearCamShapes;

  for I := 0 to Drawing.Count - 1 do
  begin
    Sh := Drawing.Shape(I);
    if Sh.Kind = laserart_model.skImage then Continue;
    L := EnsureRange(Sh.Layer, 0, LA_LAYER_COUNT - 1);
    WPaths := ShapeWorldPaths(Sh);
    Added := AppendMRPaths(WPaths, Sh.Name);
    for K := 0 to High(Added) do
    begin
      N := Length(CenterIds[L]);
      SetLength(CenterIds[L], N + 1);
      CenterIds[L][N] := Added[K];
    end;
    if HasStroke(Sh) then
    begin
      RPaths := StrokeRegion(Sh);
      Added := AppendMRPaths(RPaths, Sh.Name);
    end;
    for K := 0 to High(Added) do
    begin
      N := Length(RegionIds[L]);
      SetLength(RegionIds[L], N + 1);
      RegionIds[L][N] := Added[K];
    end;
  end;

  for I := 0 to High(Ops) do
  begin
    T := Cam.ToolpathById(Ops[I].ToolpathId);
    if T = nil then Continue;
    if T.Kind = tpRelief then Continue;
    L := EnsureRange(Ops[I].Layer, 0, LA_LAYER_COUNT - 1);
    UseRegion := (T.Kind in [tpPocket, tpVCarve]) or ((T.Kind = tpProfile) and (T.Side <> psOn));
    if UseRegion then
    begin
      SetLength(T.ShapeIds, Length(RegionIds[L]));
      for J := 0 to High(RegionIds[L]) do
        T.ShapeIds[J] := RegionIds[L][J];
    end
    else
    begin
      SetLength(T.ShapeIds, Length(CenterIds[L]));
      for J := 0 to High(CenterIds[L]) do
        T.ShapeIds[J] := CenterIds[L][J];
    end;
    T.Dirty := True;
  end;
end;

procedure TRAProject.SortToolpathsForOutput;
  function KindOrder(K: TMRToolpathKind): Integer;
  begin
    case K of
      tpRelief:  Result := 0;
      tpPocket:  Result := 1;
      tpVCarve:  Result := 2;
      tpEngrave: Result := 3;
      tpDrill:   Result := 4;
      tpProfile: Result := 5;
    else
      Result := 6;
    end;
  end;
var
  I, J: Integer;
begin
  for I := 1 to Cam.ToolpathCount - 1 do
  begin
    J := I;
    while (J > 0) and (KindOrder(Cam.Toolpaths[J].Kind) < KindOrder(Cam.Toolpaths[J - 1].Kind)) do
    begin
      Cam.MoveToolpath(J, -1);
      Dec(J);
    end;
  end;
end;

function TRAProject.BuildPrograms(SingleFile: Boolean): TMRPrograms;
begin
  SyncShapes;
  SortToolpathsForOutput;
  Result := MRBuildPrograms(Cam, SingleFile, 'RouterArt');
end;

function TRAProject.SavePrograms(Progs: TMRPrograms; const Folder, Base: string;
  AMaxBytes: Int64): TStringList;
var
  I: Integer;
  FN: string;
begin
  if AMaxBytes <= 0 then AMaxBytes := MULTICNC_MAX_PROGRAM_BYTES;
  Result := TStringList.Create;
  try
    if not DirectoryExists(Folder) and not ForceDirectories(Folder) then
      raise Exception.Create('Nao foi possivel criar a pasta ' + Folder);
    { confere todos antes de gravar o primeiro }
    for I := 0 to Progs.Count - 1 do
      if Length(Progs.Item(I).Lines.Text) > AMaxBytes then
        raise Exception.CreateFmt('%s: programa com %.1f MB; o MultiCNC abre ate %.1f MB',
          [Progs.Item(I).Title, Length(Progs.Item(I).Lines.Text) / 1048576, AMaxBytes / 1048576]);
    for I := 0 to Progs.Count - 1 do
    begin
      FN := IncludeTrailingPathDelimiter(Folder) + MRSafeFileName(Base) + '_' +
        Progs.Item(I).Suffix + '.nc';
      WriteTextFileAtomic(FN, Progs.Item(I).Lines.Text);
      Result.Add(FN);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function CompPathsToJSON(const P: TLAPaths): TJSONArray;
var
  I, J: Integer;
  O: TJSONObject;
  Pts: TJSONArray;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(P) do
  begin
    O := TJSONObject.Create;
    O.Add('closed', P[I].Closed);
    Pts := TJSONArray.Create;
    for J := 0 to High(P[I].Pts) do
    begin
      Pts.Add(P[I].Pts[J].X);
      Pts.Add(P[I].Pts[J].Y);
    end;
    O.Add('pts', Pts);
    Result.Add(O);
  end;
end;

function CompPathsFromJSON(A: TJSONArray): TLAPaths;
var
  I, J: Integer;
  O: TJSONObject;
  Pts: TJSONArray;
begin
  SetLength(Result, 0);
  if A = nil then Exit;
  SetLength(Result, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    O := A.Objects[I];
    Result[I].Closed := O.Get('closed', False);
    Pts := O.Get('pts', TJSONArray(nil));
    if Pts = nil then Continue;
    SetLength(Result[I].Pts, Pts.Count div 2);
    for J := 0 to Pts.Count div 2 - 1 do
    begin
      Result[I].Pts[J].X := Pts.Floats[J * 2];
      Result[I].Pts[J].Y := Pts.Floats[J * 2 + 1];
    end;
  end;
end;

function TRAProject.ToJSON: string;
var
  Root, DrawObj, CamObj, OpObj: TJSONObject;
  OpsArr, EmptyShapes: TJSONArray;
  Data: TJSONData;
  I: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('format', 'routerart');
    Root.Add('version', 1);
    Root.Add('name', Name);

    Data := GetJSON(Drawing.ToJSON);
    if Data is TJSONObject then DrawObj := TJSONObject(Data)
    else begin Data.Free; DrawObj := TJSONObject.Create; end;
    Root.Add('drawing', DrawObj);

    Data := GetJSON(Cam.ToJSON);
    if Data is TJSONObject then CamObj := TJSONObject(Data)
    else begin Data.Free; CamObj := TJSONObject.Create; end;
    { as formas do motor CAM sao refeitas por SyncShapes; nao vao para o arquivo }
    if CamObj.IndexOfName('shapes') >= 0 then
      CamObj.Delete('shapes');
    EmptyShapes := TJSONArray.Create;
    CamObj.Add('shapes', EmptyShapes);
    Root.Add('cam', CamObj);

    OpsArr := TJSONArray.Create;
    for I := 0 to High(Ops) do
    begin
      OpObj := TJSONObject.Create;
      OpObj.Add('layer', Ops[I].Layer);
      OpObj.Add('toolpathId', Ops[I].ToolpathId);
      OpsArr.Add(OpObj);
    end;
    Root.Add('ops', OpsArr);

    if Length(ReliefComps) > 0 then
    begin
      OpsArr := TJSONArray.Create;
      for I := 0 to High(ReliefComps) do
      begin
        OpObj := TJSONObject.Create;
        OpObj.Add('name', ReliefComps[I].Name);
        OpObj.Add('profile', Ord(ReliefComps[I].Profile));
        OpObj.Add('combine', Ord(ReliefComps[I].Combine));
        OpObj.Add('height', ReliefComps[I].HeightMm);
        OpObj.Add('base', ReliefComps[I].BaseMm);
        OpObj.Add('angle', ReliefComps[I].AngleDeg);
        OpObj.Add('paths', CompPathsToJSON(ReliefComps[I].Paths));
        OpsArr.Add(OpObj);
      end;
      Root.Add('relief_components', OpsArr);
    end;

    Result := Root.FormatJSON;
  finally
    Root.Free;
  end;
end;

procedure TRAProject.FromJSON(const S: string);
var
  Data, D: TJSONData;
  Root, DrawObj, CamObj, OpObj: TJSONObject;
  OpsArr: TJSONArray;
  Temp: TRAProject;
  I: Integer;
begin
  Data := GetJSON(S);
  Temp := TRAProject.Create;
  try
    if not (Data is TJSONObject) then
      raise Exception.Create('Arquivo .rart invalido');
    Root := TJSONObject(Data);

    D := Root.Find('format');
    if (D = nil) or (D.JSONType <> jtString) or (D.AsString <> 'routerart') then
      raise Exception.Create('Nao e um projeto do RouterArt');

    D := Root.Find('version');
    if (D = nil) or (D.JSONType <> jtNumber) or (D.AsInteger > 1) or (D.AsInteger < 1) then
      raise Exception.Create('Versao do arquivo .rart nao suportada');

    D := Root.Find('name');
    if (D <> nil) and (D.JSONType = jtString) then Temp.Name := D.AsString
    else Temp.Name := 'Projeto RouterArt';

    DrawObj := Root.Find('drawing') as TJSONObject;
    CamObj := Root.Find('cam') as TJSONObject;
    if (DrawObj = nil) or (CamObj = nil) then
      raise Exception.Create('Arquivo .rart incompleto (drawing/cam ausentes)');

    Temp.Drawing.FromJSON(DrawObj.AsJSON);
    Temp.Cam.FromJSON(CamObj.AsJSON);

    OpsArr := Root.Find('ops') as TJSONArray;
    if OpsArr <> nil then
    begin
      for I := 0 to OpsArr.Count - 1 do
      begin
        if not (OpsArr.Items[I] is TJSONObject) then Continue;
        OpObj := OpsArr.Objects[I];
        Temp.AddOp(
          OpObj.Get('layer', 0),
          OpObj.Get('toolpathId', 0));
      end;
    end;

    OpsArr := Root.Get('relief_components', TJSONArray(nil));
    if OpsArr <> nil then
    begin
      SetLength(Temp.ReliefComps, OpsArr.Count);
      for I := 0 to OpsArr.Count - 1 do
      begin
        if not (OpsArr.Items[I] is TJSONObject) then Continue;
        OpObj := OpsArr.Objects[I];
        Temp.ReliefComps[I].Name := OpObj.Get('name', '');
        Temp.ReliefComps[I].Profile := TRAReliefProfile(EnsureRange(OpObj.Get('profile', 0), 0, Ord(High(TRAReliefProfile))));
        Temp.ReliefComps[I].Combine := TRAReliefCombine(EnsureRange(OpObj.Get('combine', 0), 0, Ord(High(TRAReliefCombine))));
        Temp.ReliefComps[I].HeightMm := OpObj.Get('height', 2.0);
        Temp.ReliefComps[I].BaseMm := OpObj.Get('base', 0.0);
        Temp.ReliefComps[I].AngleDeg := OpObj.Get('angle', 45.0);
        Temp.ReliefComps[I].Paths := CompPathsFromJSON(OpObj.Get('paths', TJSONArray(nil)));
      end;
    end;

    Temp.FileName := FileName;
    Temp.Modified := False;
    Temp.SyncShapes;
    AssignFrom(Temp);
    SyncShapes;
  finally
    Temp.Free;
    Data.Free;
  end;
end;

procedure TRAProject.SaveToFile(const FN: string);
begin
  WriteTextFileAtomic(FN, ToJSON);
  FileName := FN;
  Modified := False;
end;

procedure TRAProject.LoadFromFile(const FN: string);
var
  Ext, Content: string;
  Temp: TRAProject;
begin
  if not FileExists(FN) then
    raise Exception.Create('Arquivo nao encontrado: ' + FN);
  Content := ReadTextFileUTF8(FN);
  Ext := LowerCase(ExtractFileExt(FN));
  if Ext = LA_FILE_EXT then
  begin
    Temp := TRAProject.Create;
    try
      Temp.Drawing.FromJSON(Content);
      if (Temp.Drawing.BedW > 0) and (Temp.Drawing.BedH > 0) then
      begin
        Temp.Cam.Material.Width := Temp.Drawing.BedW;
        Temp.Cam.Material.Height := Temp.Drawing.BedH;
      end;
      Temp.Name := ChangeFileExt(ExtractFileName(FN), '');
      Temp.FileName := '';
      Temp.Modified := True;
      Temp.SyncShapes;
      AssignFrom(Temp);
      SyncShapes;
    finally
      Temp.Free;
    end;
  end
  else
  begin
    FromJSON(Content);
    FileName := FN;
    Modified := False;
  end;
end;

end.
