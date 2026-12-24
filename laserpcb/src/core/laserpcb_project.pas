unit laserpcb_project;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, fpjson, laserpcb_types, laserpcb_job, laserpcb_layout,
  laserpcb_geom, laserpcb_gerber, laserpcb_excellon, laserpcb_raster, laserpcb_drill,
  laserpcb_roles;

const
  LASERPCB_FILE_VERSION = 1;
type
  { cmDrillMarks: marca a laser o lugar de cada furo (laserpcb_drill)
    cmOutline:    percorre o contorno da placa (linha, sem compensacao) }
  TLPCamMode = (cmVectors, cmIsolation, cmRemoveCopper, cmLayerHatch, cmDrillMarks, cmOutline);
  { funcao da camada: definida em laserpcb_roles (compartilhada com o RouterPCB) }
  TLPLayerRole = laserpcb_roles.TLPLayerRole;
  TLPSource = class
    FileName: string;
    Data: RawByteString; { conteudo importado, embutido no projeto salvo }
    Role: TLPLayerRole;
    CopperIndex: Integer; { 1-based board stack; 0 for other sources }
    ComponentGeometry: Boolean;
    Template: Boolean;
    Layer: TLPGerberLayer;
    constructor Create;
    destructor Destroy; override;
  end;
  { Camada de corte (estilo "Cuts / Layers" do LightBurn): um processo com
    seus parametros. O trabalho junta as camadas com Saida ligada, na ordem
    da lista. Feixe, S-max e resolucao sao da maquina (Profile do projeto). }
  TLPOperation = class
  public
    Name: string;
    ColorIndex: Integer;       { paleta 00..29 }
    Mode: TLPCamMode;
    Process: TLaserProcess;
    CopperLayer: Integer;      { 0 = face ativa; 1..N = camada fisica da placa }
    SourceLayer: Integer;      { cmLayerHatch: indice da camada importada }
    Power, Feed, Overlap: Double;
    Passes: Integer;
    { isolacao: Passes sao aneis; Repeats repete cada anel (cobre direto) }
    Repeats: Integer;
    { parametros vindos da estimativa pela potencia, ainda nao testados }
    Estimated: Boolean;
    MarkKind: TLPMarkKind;
    MarkDiameter: Double;
    { furos marcados junto com as trilhas: mesma potencia, velocidade e processo
      da isolacao, ate o usuario definir valores proprios }
    FollowTrack: Boolean;
    Output, Show: Boolean;
    ItemPaths: array of TLPPaths;   { trajetorias por copia (Generate) }
    constructor Create;
    function Caption: string;
    function Generated: Boolean;
    function PathsFor(Index: Integer): TLPPaths;
    function CutLength: Double;
  end;

  TLPShortIssue = record
    X, Y: Double;
    Clearance: Double;
    CopperIndex: Integer;
    LayerName: string;
  end;
  TLPShortIssues = array of TLPShortIssue;

  TLaserPCBProject = class
  private
    FOperations: TList;
    FSources: TList;
    FSVG: TLaserPCBJob;
    FBoard, FCopper, FArtwork: TLPMask;
    FPaths: TLPPaths;
    FItemPaths: array of TLPPaths;
    FShortIssues: TLPShortIssues;
    FBounds: TLPRect;
    FSVGFile: string;
    FSVGData: RawByteString;
    FDrillData: TStringList; { conteudo de cada DrillFiles }
    { cobre Top/Bottom, contornos Top/Bottom, mascara Top/Bottom. Novas entradas
      so no fim: o .lpcb guarda o indice das camadas }
    FComponentSources: array[0..5] of TLPSource;
    FImportedDrills, FComponentDrills: TLPDrillFile;
    function ComponentCopper: TLPGerberLayer;
    procedure RefreshDrills;
    function ProcessMasks(Copper, Board, Artwork: TLPMask): TLPPaths;
    function ScaledPaths(SX, SY: Double): TLPPaths;
    procedure UpdateBoard;
    procedure FreeMasks;
    function FindRole(Role: TLPLayerRole): TLPGerberLayer;
    function SVGPaths: TLPPaths;
    function DrillMarkPaths: TLPPaths;
  public
    ComponentSetJSON: string;
    procedure SetComponentGeometry(Top, Bottom, TopSilk, BottomSilk, TopMask, BottomMask: TLPGerberLayer;
      Holes: TLPDrillFile; const AssemblyJSON: string);
  public
    Layout: TLaserBedLayout;
    Drills: TLPDrillFile;
    DrillFiles, Warnings: TStringList;
    Profile: TLaserProfile;
    Side: TPCBLayerSide;
    ActiveCopperIndex: Integer;
    MirrorBottom: Boolean;
    { frente e verso no mesmo programa (laserpcb_twoface); largura 0 = so as placas }
    TwoFaces: Boolean;
    StockX, StockWidth: Double;
    Mode: TLPCamMode;
    Resolution, Overlap: Double;
    SelectedLayer: Integer;
    { furacao: filtro comum a marcacao e ao CNC Router }
    DrillFilter: TLPDrillFilter;
    MarkKind: TLPMarkKind;
    MarkDiameter: Double;
    Router: TLPRouterOptions;
    { pinos de registro para dupla face (somente no programa do Router) }
    RegistrationPins: Boolean;
    RegistrationOffset, RegistrationDiameter: Double;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure CreateBoard(AWidth, AHeight: Double; ALayers: Integer; SingleBottom: Boolean = False);
    function CopperLayerCount: Integer;
    function CopperSource(Index: Integer): TLPSource;
    function CopperLayerName(Index: Integer): string;
    procedure SelectCopperLayer(Index: Integer);
    function CurrentCopperLayer: TLPGerberLayer;
    procedure InvalidateCAM;
    procedure ImportFile(const FileName: string);
    { importa todos os Gerber/Excellon de uma pasta (ex.: exportacao do MakePCB);
      devolve quantos arquivos entraram }
    function ImportFolder(const Dir: string): Integer;
    function SourceCount: Integer;
    function Source(I: Integer): TLPSource;
    procedure SetLayerRole(I: Integer; Role: TLPLayerRole);
    function HasSVG: Boolean;
    function Width: Double;
    function Height: Double;
    function OriginX: Double;
    function OriginY: Double;
    function OutlinePaths: TLPPaths;
    function ReferencePaths: TLPPaths;
    procedure RebuildMasks(GridResolution: Double = 0);
    procedure Generate;
    function AddCopy: TLaserLayoutItem;
    function WorldPoint(Item: TLaserLayoutItem; const P: TLPPoint): TLPPoint;
    function Validate(Errors: TStrings; ForExport: Boolean): Boolean;
    function BuildJob: TLaserPCBJob;
    function PathsForItem(Item: TLaserLayoutItem): TLPPaths;
    { furos de todas as copias, ja na mesa (mm), filtrados e ordenados }
    procedure BuildDrillPlan(Plan: TLPDrillPlan);
    function ValidateDrilling(Errors: TStrings): Boolean;
    { programa de furacao para CNC Router; valida antes de gerar.
      GroupIndex -1 = todas as brocas; >= 0 = so a broca indicada do plano }
    function DrillProgram(const Title: string; GroupIndex: Integer = -1): TStringList;
    property BoardMask: TLPMask read FBoard;
    property CopperMask: TLPMask read FCopper;
    property ArtworkMask: TLPMask read FArtwork;
    property Paths: TLPPaths read FPaths;
    property SVGFile: string read FSVGFile;
  public
    { ---- camadas de corte ---- }
    function OperationCount: Integer;
    function Operation(I: Integer): TLPOperation;
    function AddOperation(AMode: TLPCamMode; const AName: string; AColor: Integer): TLPOperation;
    procedure DeleteOperation(I: Integer);
    procedure MoveOperation(I, Delta: Integer);
    procedure ClearOperations;
    { cria as camadas tipicas para o que foi importado (so se nao houver camadas) }
    procedure CreateDefaultOperations;
    { copia os valores da trilha para as camadas de furo que a acompanham }
    procedure FollowTrackValues;
    { a placa tem furos, mas nenhuma camada de furos com Saida ligada }
    function HolesLeftOut: Boolean;
    { liga a camada de furos, criando-a se for preciso }
    procedure IncludeHoles;
    { copia os parametros da camada para os campos do processo unico }
    procedure ApplyOperation(Op: TLPOperation);
    { gera as camadas com Saida ou Mostrar ligado; erro cita a camada }
    function OperationOnActiveCopper(Op: TLPOperation): Boolean;
    procedure GenerateOperations;
    procedure InvalidateOperations;
    function ValidateOperations(Errors: TStrings; ForExport: Boolean): Boolean;
    procedure ClassifyWarnings(Blocking, NonBlocking: TStrings);
    function CheckSpotClearance(out MinClearance: Double): TLPShortIssues;
    property ShortIssues: TLPShortIssues read FShortIssues;
    { trabalho unico com potencia/velocidade por camada; passadas expandidas }
    function BuildOperationsJob: TLaserPCBJob;
    { comprimento de corte e tempo estimado das camadas com Saida }
    function AnyGenerated: Boolean;
    procedure EstimateOperations(RapidFeed: Double; out CutMM, TravelMM, Seconds: Double);
  public
    { ---- arquivo de projeto (laserpcb_projectfile) ---- }
    function StateToJSON: TJSONObject;
    procedure LoadStateGeometry(O: TJSONObject);
    procedure LoadStateSettings(O: TJSONObject);
  end;
function CamModeName(Mode: TLPCamMode): string;
implementation
uses jsonparser, base64, laserpcb_svg, laserpcb_profile, laserpcb_cam, laserpcb_gcode;

{$I laserpcb_projectstate.inc}

function CamModeName(Mode: TLPCamMode): string;
begin
  case Mode of
    cmVectors: Result := 'Vetores';
    cmIsolation: Result := 'Isolacao';
    cmRemoveCopper: Result := 'Remocao';
    cmLayerHatch: Result := 'Preencher';
    cmDrillMarks: Result := 'Furos';
    cmOutline: Result := 'Contorno';
  else Result := '?'; end;
end;

{ ---------------- TLPOperation ---------------- }

constructor TLPOperation.Create;
begin
  inherited Create;
  SourceLayer := -1; Overlap := 0.2; Passes := 1; Repeats := 1;
  MarkKind := mkCenter; MarkDiameter := 0.4;
  Output := True; Show := True;
  { Potencia e velocidade comecam zeradas: dependem de calibracao. }
end;
function TLPOperation.Caption: string;
begin Result := 'C' + Format('%.2d', [ColorIndex]); end;
function TLPOperation.Generated: Boolean;
begin Result := Length(ItemPaths) > 0; end;
function TLPOperation.PathsFor(Index: Integer): TLPPaths;
begin
  if (Index >= 0) and (Index < Length(ItemPaths)) then Result := ItemPaths[Index] else Result := nil;
end;
function TLPOperation.CutLength: Double;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(ItemPaths) do Result := Result + LPPathsLength(ItemPaths[I]);
end;

constructor TLPSource.Create;
begin inherited Create; Layer := TLPGerberLayer.Create; end;
destructor TLPSource.Destroy;
begin Layer.Free; inherited Destroy; end;
constructor TLaserPCBProject.Create;
begin
  inherited Create;
  FSources := TList.Create; FSVG := TLaserPCBJob.Create; FOperations := TList.Create;
  Layout := TLaserBedLayout.Create; Drills := TLPDrillFile.Create;
  FImportedDrills:=TLPDrillFile.Create; FComponentDrills:=TLPDrillFile.Create;
  DrillFiles := TStringList.Create; FDrillData := TStringList.Create; Warnings := TStringList.Create;
  Profile := DefaultLaserProfile;
  Side := lsTop; MirrorBottom := True; Mode := cmIsolation;
  Resolution := 0.05; Overlap := 0.2; SelectedLayer := -1;
  FBounds := LPEmptyRect;
  DrillFilter := LPDefaultDrillFilter; MarkKind := mkCenter; MarkDiameter := 0.4;
  Router := LPDefaultRouterOptions;
  RegistrationPins := False; RegistrationOffset := 5; RegistrationDiameter := 3;
end;
destructor TLaserPCBProject.Destroy;
begin
  Clear; FOperations.Free; FSources.Free; FSVG.Free; Layout.Free; Drills.Free;
  DrillFiles.Free; FDrillData.Free; Warnings.Free; FImportedDrills.Free; FComponentDrills.Free; inherited Destroy;
end;
procedure TLaserPCBProject.FreeMasks;
begin FreeAndNil(FBoard); FreeAndNil(FCopper); FreeAndNil(FArtwork); end;
procedure TLaserPCBProject.InvalidateCAM;
begin FPaths := nil; FItemPaths := nil; FShortIssues := nil; FreeMasks; InvalidateOperations; end;
procedure TLaserPCBProject.Clear;
var I: Integer;
begin
  InvalidateCAM; ClearOperations;
  TwoFaces := False; StockX := 0; StockWidth := 0;
  for I := 0 to FSources.Count - 1 do TObject(FSources[I]).Free;
  FSources.Clear; FSVG.Clear; FSVGFile := ''; FSVGData := ''; FBounds := LPEmptyRect; Mode := cmIsolation;
  Layout.Clear; Drills.Clear; DrillFiles.Clear; FDrillData.Clear; Warnings.Clear; SelectedLayer := -1;
  ActiveCopperIndex := 0; ComponentSetJSON:='';
  for I:=0 to High(FComponentSources) do FComponentSources[I]:=nil;
  FImportedDrills.Clear; FComponentDrills.Clear;
end;
procedure TLaserPCBProject.CreateBoard(AWidth, AHeight: Double; ALayers: Integer; SingleBottom: Boolean);
var S: TLPSource; Outline: TLPPath; I: Integer;
begin
  if not FiniteNumber(AWidth) or not FiniteNumber(AHeight) or
    (AWidth <= 0) or (AHeight <= 0) or
    (AWidth > Layout.BedWidth-2*Layout.Margin) or
    (AHeight > Layout.BedHeight-2*Layout.Margin) then
    raise Exception.Create('Dimensoes da placa invalidas ou maiores que a area util da mesa.');
  if (ALayers < 1) or (ALayers > 64) then
    raise Exception.Create('Use de 1 a 64 camadas de cobre.');
  Clear;
  S := TLPSource.Create; S.Role := lrOutline; S.Template := True;
  S.FileName := 'Contorno da placa';
  Outline := nil;
  LPAddPoint(Outline,0,0); LPAddPoint(Outline,AWidth,0);
  LPAddPoint(Outline,AWidth,AHeight); LPAddPoint(Outline,0,AHeight);
  LPAddPoint(Outline,0,0);
  S.Layer.AddTrace(Outline,0.01); FSources.Add(S);
  for I := 1 to ALayers do
  begin
    S := TLPSource.Create; S.Template := True; S.CopperIndex := I;
    if (I=ALayers) and ((ALayers>1) or SingleBottom) then
    begin S.Role := lrBottomCopper; S.FileName := 'Bottom'; end
    else if I=1 then
    begin S.Role := lrTopCopper; S.FileName := 'Top'; end
    else begin S.Role := lrUnknown; S.FileName := 'Inner '+IntToStr(I-1); end;
    FSources.Add(S);
  end;
  MirrorBottom := True;
  UpdateBoard;
  SelectCopperLayer(1);
end;
function TLaserPCBProject.CopperLayerCount: Integer;
var I: Integer;
begin
  Result := 0;
  for I := 0 to SourceCount-1 do
    if (Source(I).CopperIndex>0) or
      (Source(I).Role in [lrTopCopper,lrBottomCopper]) then Inc(Result);
end;
function TLaserPCBProject.CopperSource(Index: Integer): TLPSource;
var I, N: Integer;
begin
  Result := nil;
  if Index<1 then Exit;
  for I := 0 to SourceCount-1 do
    if Source(I).CopperIndex=Index then Exit(Source(I));
  N := 0;
  for I := 0 to SourceCount-1 do
    if Source(I).Role in [lrTopCopper,lrBottomCopper] then
    begin Inc(N); if N=Index then Exit(Source(I)); end;
end;
function TLaserPCBProject.CopperLayerName(Index: Integer): string;
var S: TLPSource;
begin
  S := CopperSource(Index);
  if S=nil then Exit('');
  case S.Role of
    lrTopCopper: Result := 'Top';
    lrBottomCopper: Result := 'Bottom (espelhada)';
  else Result := 'Inner '+IntToStr(Index-1);
  end;
end;
procedure TLaserPCBProject.SelectCopperLayer(Index: Integer);
var S: TLPSource; NewSide: TPCBLayerSide;
begin
  S := CopperSource(Index);
  if S=nil then raise Exception.Create('Camada de cobre inexistente.');
  if S.Role=lrBottomCopper then NewSide:=lsBottom else NewSide:=lsTop;
  if (ActiveCopperIndex=Index) and (Side=NewSide) then Exit;
  ActiveCopperIndex := Index; Side := NewSide;
  InvalidateCAM;
end;
function TLaserPCBProject.CurrentCopperLayer: TLPGerberLayer;
var S: TLPSource;
begin
  if ActiveCopperIndex>0 then
  begin
    S := CopperSource(ActiveCopperIndex);
    if S<>nil then Exit(S.Layer);
  end;
  if Side=lsTop then Result := FindRole(lrTopCopper)
  else Result := FindRole(lrBottomCopper);
end;
function TLaserPCBProject.SourceCount: Integer;
begin Result := FSources.Count; end;
function TLaserPCBProject.Source(I: Integer): TLPSource;
begin Result := TLPSource(FSources[I]); end;
function TLaserPCBProject.HasSVG: Boolean;
begin Result := FSVG.Count > 0; end;
function TLaserPCBProject.Width: Double;
begin Result := LPRectWidth(FBounds); end;
function TLaserPCBProject.Height: Double;
begin Result := LPRectHeight(FBounds); end;
function TLaserPCBProject.OriginX: Double;
begin Result := FBounds.MinX; end;
function TLaserPCBProject.OriginY: Double;
begin Result := FBounds.MinY; end;
function TLaserPCBProject.FindRole(Role: TLPLayerRole): TLPGerberLayer;
var I: Integer;
begin
  Result := nil;
  for I := 0 to SourceCount - 1 do
    if (Source(I).Role = Role) and not Source(I).ComponentGeometry then
    begin
      if Result <> nil then raise Exception.Create('Mais de uma camada: ' + LayerRoleName(Role));
      Result := Source(I).Layer;
    end;
end;

function TLaserPCBProject.ComponentCopper: TLPGerberLayer;
var S:TLPSource; N:Integer;
begin
  Result:=nil;
  if ActiveCopperIndex>0 then begin S:=CopperSource(ActiveCopperIndex);
    if (S<>nil) and not (S.Role in [lrTopCopper,lrBottomCopper]) then Exit; end;
  N:=Ord(Side); if FComponentSources[N]<>nil then Result:=FComponentSources[N].Layer;
end;
procedure TLaserPCBProject.RefreshDrills;
begin
  Drills.Clear; Drills.Merge(FImportedDrills); Drills.Merge(FComponentDrills);
  Drills.Warnings.Assign(FImportedDrills.Warnings);
end;
procedure TLaserPCBProject.SetComponentGeometry(Top, Bottom, TopSilk, BottomSilk, TopMask, BottomMask: TLPGerberLayer;
  Holes:TLPDrillFile; const AssemblyJSON:string);
const Names:array[0..5]of string=('Componentes - cobre Top','Componentes - cobre Bottom',
  'Componentes - contornos Top','Componentes - contornos Bottom',
  'Componentes - mascara Top','Componentes - mascara Bottom');
var L:array[0..5]of TLPGerberLayer; I,J:Integer; S:TLPSource;
begin
  if HasSVG then raise Exception.Create('Use uma placa em mm para montar componentes.');
  L[0]:=Top;L[1]:=Bottom;L[2]:=TopSilk;L[3]:=BottomSilk;L[4]:=TopMask;L[5]:=BottomMask;
  for I:=0 to 5 do
  begin
    S:=FComponentSources[I];
    if S=nil then begin S:=TLPSource.Create;S.ComponentGeometry:=True;
      FSources.Add(S);FComponentSources[I]:=S;end;
    { tambem nas que vieram do .lpcb, que guarda so a posicao na lista }
    S.FileName:=Names[I]; S.Role:=lrUnknown;
    case I of 2:S.Role:=lrTopSilk;3:S.Role:=lrBottomSilk;4:S.Role:=lrTopMask;5:S.Role:=lrBottomMask;end;
    S.Layer.Clear;
    for J:=0 to L[I].ShapeCount-1 do S.Layer.AddShape(L[I].Shape(J));
    for J:=0 to L[I].TraceCount-1 do S.Layer.AddTrace(L[I].Trace(J).Path,L[I].Trace(J).Width);
  end;
  FComponentDrills.Clear;FComponentDrills.Merge(Holes);RefreshDrills;
  ComponentSetJSON:=AssemblyJSON; InvalidateCAM; UpdateBoard; CreateDefaultOperations;
end;

procedure TLaserPCBProject.SetLayerRole(I: Integer; Role: TLPLayerRole);
begin Source(I).Role := Role; InvalidateCAM; UpdateBoard; end;
function TLaserPCBProject.SVGPaths: TLPPaths;
var I: Integer; P: TPathPoint; Q: TLPPath;
begin
  Result := nil; Q := nil;
  for I := 0 to FSVG.Count - 1 do
  begin
    P := FSVG.RawPoint(I);
    if not P.LaserOn then
    begin if Length(Q) > 1 then LPAddPath(Result, Q); Q := nil; end;
    LPAddPoint(Q, P.X, P.Y);
  end;
  if Length(Q) > 1 then LPAddPath(Result, Q);
end;
function TLaserPCBProject.OutlinePaths: TLPPaths;
var L: TLPGerberLayer;
begin
  Result := nil;
  L := FindRole(lrOutline);
  if L <> nil then Result := L.TracePaths;
end;
procedure TLaserPCBProject.UpdateBoard;
var I: Integer; P: TLPPaths; L: TLPGerberLayer;
begin
  FBounds := LPEmptyRect;
  Warnings.Clear;
  if HasSVG then
  begin
    LPRectInclude(FBounds, 0, 0); LPRectInclude(FBounds, FSVG.Width, FSVG.Height);
    Warnings.AddStrings(FSVG.Warnings);
  end
  else
  begin
    L := FindRole(lrOutline);
    if L <> nil then
    begin
      P := L.TracePaths;
      FBounds := LPPathsBounds(P);
      for I := 0 to High(P) do
        if not LPIsClosed(P[I], 0.01) then Warnings.Add('Contorno da placa esta aberto');
      if Length(P) = 0 then Warnings.Add('Contorno sem linhas de centro reconhecidas');
    end;
    if not FBounds.Valid then
    begin
      for I := 0 to SourceCount - 1 do LPRectIncludeRect(FBounds, Source(I).Layer.Bounds);
      if SourceCount > 0 then Warnings.Add('Importe um contorno Gerber fechado para gerar CAM');
    end;
    for I := 0 to SourceCount - 1 do
    begin
      Warnings.AddStrings(Source(I).Layer.Warnings);
      if Source(I).Layer.Negative then Warnings.Add('Gerber negativo precisa de conversao para positivo');
    end;
    Warnings.AddStrings(Drills.Warnings);
  end;
  for I := 0 to Layout.Count - 1 do
  begin Layout.Item(I).Width := Width; Layout.Item(I).Height := Height; end;
  if (Layout.Count = 0) and (Width > 0) and (Height > 0) then AddCopy;
end;
procedure TLaserPCBProject.ImportFile(const FileName: string);
var E: string; Data: RawByteString; S: TLPSource; D: TLPDrillFile; J: TLaserPCBJob; I,K,StackIndex,ReplaceIndex: Integer;
  Parts: TStringList;
begin
  if not FileExists(FileName) then raise Exception.Create('Arquivo nao encontrado: ' + FileName);
  E := LowerCase(ExtractFileExt(FileName)); Data := LPReadBytes(FileName);
  if E = '.svg' then
  begin
    J := TLaserPCBJob.Create;
    try
      if not TSVGImporter.ImportFile(FileName, J) then raise Exception.Create('SVG sem vetores reconhecidos');
      Clear; FSVG.Free; FSVG := J; J := nil; FSVGFile := ExpandFileName(FileName); FSVGData := Data; Mode := cmVectors;
    finally J.Free; end;
  end
  else if (E = '.drl') or (E = '.xln') or (E = '.exc') then
  begin
    if HasSVG then raise Exception.Create('Inicie um projeto Gerber antes de adicionar Excellon');
    if DrillFiles.IndexOf(ExpandFileName(FileName)) >= 0 then Exit;
    D := TLPDrillFile.Create;
    try
      if not TLPExcellonReader.LoadFromFile(FileName, D) then raise Exception.Create('Excellon sem furos reconhecidos');
      FImportedDrills.Merge(D); FImportedDrills.Warnings.AddStrings(D.Warnings); RefreshDrills;
      DrillFiles.Add(ExpandFileName(FileName)); FDrillData.Add(Data);
    finally D.Free; end;
  end
  else
  begin
    S := TLPSource.Create;
    try
      if not TLPGerberReader.LoadFromFile(FileName, S.Layer) then raise Exception.Create('Gerber sem geometria reconhecida');
      if HasSVG then begin Clear; Mode := cmIsolation; end;
      S.FileName := ExpandFileName(FileName); S.Data := Data;
      S.Role := DetectLayerRole(FileName, S.Layer.FileFunction);
      StackIndex := 0;
      Parts := TStringList.Create;
      try
        Parts.Delimiter := ','; Parts.StrictDelimiter := True;
        Parts.DelimitedText := S.Layer.FileFunction;
        if (Parts.Count>1) and SameText(Parts[0],'Copper') then
          for K:=1 to Parts.Count-1 do
            if (Length(Parts[K])>1) and (UpCase(Parts[K][1])='L') then
              TryStrToInt(Copy(Parts[K],2,MaxInt),StackIndex);
      finally Parts.Free; end;
      ReplaceIndex := -1;
      for I:=0 to SourceCount-1 do
        if SameFileName(Source(I).FileName,S.FileName) or
          (Source(I).Template and
            (((StackIndex=0) and (Source(I).Role=S.Role) and
              (S.Role in [lrTopCopper,lrBottomCopper,lrOutline])) or
             ((StackIndex>0) and (Source(I).CopperIndex=StackIndex)))) then
        begin ReplaceIndex:=I; Break; end;
      if ReplaceIndex>=0 then
      begin
        S.CopperIndex:=Source(ReplaceIndex).CopperIndex;
        if S.CopperIndex>0 then S.Role:=Source(ReplaceIndex).Role;
        Source(ReplaceIndex).Free; FSources[ReplaceIndex]:=S;
        SelectedLayer:=ReplaceIndex; S:=nil;
      end
      else
      begin FSources.Add(S); SelectedLayer:=FSources.Count-1; S:=nil; end;
    finally S.Free; end;
  end;
  InvalidateCAM; UpdateBoard;
end;
function TLaserPCBProject.ImportFolder(const Dir: string): Integer;
const
  GERBER_EXT: array[0..12] of string = ('.gbr', '.ger', '.gtl', '.gbl', '.gts', '.gbs', '.gto', '.gbo',
    '.gm1', '.gko', '.gml', '.gtp', '.gbp');
  DRILL_EXT: array[0..2] of string = ('.drl', '.xln', '.exc');
var
  SR: TSearchRec;
  Gerbers, Drills_: TStringList;
  E, Base: string;
  I: Integer;
  function InList(const X: string; const L: array of string): Boolean;
  var K: Integer;
  begin
    Result := False;
    for K := 0 to High(L) do if X = L[K] then Exit(True);
  end;
begin
  Result := 0;
  if not DirectoryExists(Dir) then raise Exception.Create('Pasta nao encontrada: ' + Dir);
  Base := IncludeTrailingPathDelimiter(Dir);
  Gerbers := TStringList.Create; Drills_ := TStringList.Create;
  try
    Gerbers.Sorted := True; Drills_.Sorted := True;
    if FindFirst(Base + '*', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) <> 0 then Continue;
        E := LowerCase(ExtractFileExt(SR.Name));
        if InList(E, GERBER_EXT) then Gerbers.Add(Base + SR.Name)
        else if InList(E, DRILL_EXT) then Drills_.Add(Base + SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    if Gerbers.Count = 0 then raise Exception.Create('Nenhum Gerber na pasta: ' + Dir);
    { Gerber antes do Excellon (o furo precisa da placa) }
    for I := 0 to Gerbers.Count - 1 do begin ImportFile(Gerbers[I]); Inc(Result); end;
    for I := 0 to Drills_.Count - 1 do begin ImportFile(Drills_[I]); Inc(Result); end;
    { placa de face simples (cobre so embaixo): ja abre pelo lado Bottom }
    if (FindRole(lrTopCopper) = nil) and (FindRole(lrBottomCopper) <> nil) then Side := lsBottom;
  finally
    Gerbers.Free; Drills_.Free;
  end;
end;
function TLaserPCBProject.AddCopy: TLaserLayoutItem;
begin
  if (Width <= 0) or (Height <= 0) then raise Exception.Create('Importe uma placa primeiro');
  Result := Layout.AddItem('Placa ' + IntToStr(Layout.Count + 1), Width, Height);
  Result.X := Layout.Margin; Result.Y := Layout.Margin;
  if Layout.Count > 1 then
    Result.X := Layout.Item(Layout.Count-2).X + Layout.Item(Layout.Count-2).PlacedWidth + Layout.Spacing;
end;
function TLaserPCBProject.ReferencePaths: TLPPaths;
var L: TLPGerberLayer; I, J: Integer; S: TLPGShape;
begin
  if HasSVG then Exit(SVGPaths);
  Result := nil;
  L := CurrentCopperLayer;
  if L <> nil then
  for I := 0 to L.ShapeCount - 1 do
  begin
    S := L.Shape(I);
    for J := 0 to High(S.Items) do LPAddPaths(Result, S.Items[J].Paths);
  end;
  L:=ComponentCopper;
  if L<>nil then for I:=0 to L.ShapeCount-1 do
  begin S:=L.Shape(I); for J:=0 to High(S.Items) do LPAddPaths(Result,S.Items[J].Paths); end;
end;
procedure TLaserPCBProject.RebuildMasks(GridResolution: Double);
var Area: TLPRect; P: TLPPaths; L: TLPGerberLayer; I: Integer;
begin
  FreeMasks;
  if HasSVG then Exit;
  if GridResolution = 0 then GridResolution := Resolution;
  if not FiniteNumber(Resolution) or (Resolution < 0.001) then
    raise Exception.Create('Resolucao deve ser pelo menos 0,001 mm');
  L := FindRole(lrOutline);
  if L = nil then raise Exception.Create('Importe um contorno Gerber fechado');
  P := L.TracePaths;
  if Length(P) = 0 then raise Exception.Create('Contorno sem trajetorias');
  for I := 0 to High(P) do
    if not LPIsClosed(P[I], 0.01) then raise Exception.Create('Contorno da placa aberto');
  Area := FBounds;
  LPRectInflate(Area, Max(Profile.SpotMM * (Profile.Passes+1), Resolution*4));
  try
    FBoard := TLPMask.Create(Area, GridResolution); FBoard.FillPathsEvenOdd(P);
    FBoard.DrawHoles(Drills, 0);
    FCopper := TLPMask.CreateLike(FBoard);
    L := CurrentCopperLayer;
    if L <> nil then FCopper.DrawGerber(L);
    L:=ComponentCopper; if L<>nil then FCopper.DrawGerber(L);
    FCopper.AndMask(FBoard);
    FArtwork := TLPMask.CreateLike(FBoard);
    if (SelectedLayer >= 0) and (SelectedLayer < SourceCount) then
    begin FArtwork.DrawGerber(Source(SelectedLayer).Layer); FArtwork.AndMask(FBoard); end;
  except FreeMasks; raise; end;
end;
function TLaserPCBProject.ProcessMasks(Copper, Board, Artwork: TLPMask): TLPPaths;
var M, SafeBoard: TLPMask; Generated: TLPPaths; L: TLPGerberLayer;
begin
  SafeBoard := LPOffsetMask(Board, Profile.SpotMM/2);
  try
    case Mode of
      cmIsolation, cmRemoveCopper:
      begin
        L := CurrentCopperLayer;
        if L = nil then raise Exception.Create('Camada de cobre do lado selecionado ausente');
        if Mode = cmIsolation then
          Generated := LPIsolation(Copper, SafeBoard, Profile.SpotMM, Profile.Passes, Overlap, Board.Res/4)
        else
        begin
          M := LPRemoveCopperMask(Copper, Board, Profile.SpotMM/2);
          try Generated := LPHatch(M, Profile.SpotMM*(1-Overlap), Profile.SpotMM/2, hdHorizontal, True);
          finally M.Free; end;
          Generated := LPClipPathsToMask(Generated, SafeBoard);
        end;
      end;
      cmLayerHatch:
      begin
        if (SelectedLayer < 0) or (SelectedLayer >= SourceCount) then raise Exception.Create('Selecione uma camada para preencher');
        if Source(SelectedLayer).Role in [lrUnknown,lrOutline] then raise Exception.Create('Defina a funcao da camada a preencher');
        Generated := LPHatch(Artwork, Profile.SpotMM*(1-Overlap), Profile.SpotMM/2, hdHorizontal, True);
        Generated := LPClipPathsToMask(Generated, SafeBoard);
      end;
    else raise Exception.Create('Selecione um processo CAM para o Gerber');
    end;
    Result := Generated;
    if Length(Result) = 0 then
    begin
      if (Mode in [cmIsolation, cmRemoveCopper]) and (Copper.CountSet = 0) then
      begin
        if Side = lsTop then
          raise Exception.Create('CAM vazio: nao ha cobre na face de cima (Top). Troque a face para Bottom, ' +
            'confira a funcao das camadas importadas ou coloque componentes/trilhas nesta face');
        raise Exception.Create('CAM vazio: nao ha cobre na face de baixo (Bottom). Troque a face para Top, ' +
          'confira a funcao das camadas importadas ou coloque componentes/trilhas nesta face');
      end;
      if SafeBoard.CountSet = 0 then
        raise Exception.Create(Format('CAM vazio: o feixe (%.3f mm) e grande demais para a placa', [Profile.SpotMM]));
      raise Exception.Create(Format('CAM vazio: feixe %.3f mm ou resolucao %.3f mm nao cabem no desenho; ' +
        'diminua o feixe ou a resolucao', [Profile.SpotMM, Board.Res]));
    end;
  finally SafeBoard.Free; end;
end;

function TLaserPCBProject.ScaledPaths(SX, SY: Double): TLPPaths;
var Area: TLPRect; B,C,A: TLPMask; X,Y,I,J,IX,IY: Integer; RX,RY: Double;
begin
  SX := Abs(SX); SY := Abs(SY);
  Area := FBoard.Area;
  Area.MinX := (Area.MinX-OriginX)*SX; Area.MaxX := (Area.MaxX-OriginX)*SX;
  Area.MinY := (Area.MinY-OriginY)*SY; Area.MaxY := (Area.MaxY-OriginY)*SY;
  B := nil; C := nil; A := nil;
  try
    B := TLPMask.Create(Area,Resolution); C := TLPMask.CreateLike(B); A := TLPMask.CreateLike(B);
    for Y := 0 to B.Height-1 do
    begin
      RY := B.PixelY(Y)/SY+OriginY; IY := FBoard.RowOf(RY);
      for X := 0 to B.Width-1 do
      begin
        RX := B.PixelX(X)/SX+OriginX; IX := FBoard.ColOf(RX);
        B.SetPx(X,Y,FBoard.Get(IX,IY)); C.SetPx(X,Y,FCopper.Get(IX,IY)); A.SetPx(X,Y,FArtwork.Get(IX,IY));
      end;
    end;
    { Os offsets usam a geometria escalada e o diametro fisico do laser. }
    Result := ProcessMasks(C,B,A);
    for I := 0 to High(Result) do for J := 0 to High(Result[I]) do
    begin Result[I][J].X := Result[I][J].X/SX+OriginX; Result[I][J].Y := Result[I][J].Y/SY+OriginY; end;
    Result := LPOrderPaths(Result,OriginX,OriginY);
  finally A.Free; C.Free; B.Free; end;
end;

procedure TLaserPCBProject.Generate;
var I: Integer; MaxScale, SX, SY: Double;
begin
  FPaths := nil; FItemPaths := nil;
  if not FiniteNumber(Profile.SpotMM) or (Profile.SpotMM <= 0) or
    (Profile.Passes < 1) or (Profile.Passes > 1000) or not FiniteNumber(Overlap) or
    (Overlap < 0) or (Overlap > 0.9) then raise Exception.Create('Feixe, passadas ou sobreposicao invalidos');
  if HasSVG then
  begin
    if Mode <> cmVectors then raise Exception.Create('SVG usa modo Vetores; areas de cobre requerem Gerber');
    FPaths := SVGPaths; Exit;
  end;
  if Mode = cmVectors then raise Exception.Create('Selecione um processo CAM para o Gerber');
  if Mode = cmOutline then
  begin
    RebuildMasks(Resolution);
    FPaths := LPOrderPaths(OutlinePaths,OriginX,OriginY);
    SetLength(FItemPaths,Layout.Count);
    for I := 0 to Layout.Count-1 do FItemPaths[I] := FPaths;
    Exit;
  end;
  if Mode = cmDrillMarks then
  begin
    { A mascara so serve para a previa; marcas nao dependem do contorno. }
    if FindRole(lrOutline) <> nil then RebuildMasks(Resolution);
    FPaths := LPOrderPaths(DrillMarkPaths,OriginX,OriginY);
    if Length(FPaths) = 0 then raise Exception.Create('Nenhum furo selecionado para marcar');
    SetLength(FItemPaths,Layout.Count);
    for I := 0 to Layout.Count-1 do FItemPaths[I] := FPaths;
    Exit;
  end;
  MaxScale := 1;
  for I := 0 to Layout.Count-1 do
  begin
    SX := Abs(Layout.Item(I).ScaleX); SY := Abs(Layout.Item(I).ScaleY);
    if not FiniteNumber(SX) or not FiniteNumber(SY) or (SX < 1e-9) or (SY < 1e-9) then
      raise Exception.Create('Escala da placa invalida');
    MaxScale := Max(MaxScale,Max(SX,SY));
  end;
  RebuildMasks(Resolution/MaxScale);
  try
    FPaths := LPOrderPaths(ProcessMasks(FCopper,FBoard,FArtwork),OriginX,OriginY);
    SetLength(FItemPaths,Layout.Count);
    for I := 0 to Layout.Count-1 do
    begin
      SX := Layout.Item(I).ScaleX; SY := Layout.Item(I).ScaleY;
      if (Abs(Abs(SX)-1) < 1e-9) and (Abs(Abs(SY)-1) < 1e-9) then FItemPaths[I] := FPaths
      else FItemPaths[I] := ScaledPaths(SX,SY);
    end;
  except FPaths := nil; FItemPaths := nil; raise; end;
end;

function TLaserPCBProject.DrillMarkPaths: TLPPaths;
var Plan: TLPDrillPlan;
begin
  if Drills.HoleCount = 0 then raise Exception.Create('Importe um Excellon para marcar os furos');
  Plan := TLPDrillPlan.Create;
  try
    Plan.AddFile(Drills,LPIdentity,DrillFilter);
    Result := Plan.LaserMarks(MarkKind,MarkDiameter,Profile.SpotMM,Max(0.002,Resolution/4));
  finally Plan.Free; end;
end;

procedure TLaserPCBProject.BuildDrillPlan(Plan: TLPDrillPlan);
var I, J: Integer; H: TLPHole; T: TLPDrillTool; A, B, P1, P2: TLPPoint;
  Item: TLaserLayoutItem; Box: TLPRect;
begin
  Plan.Clear;
  for I := 0 to Layout.Count-1 do
  begin
    Item := Layout.Item(I);
    for J := 0 to Drills.HoleCount-1 do
    begin
      H := Drills.Holes[J];
      if (H.Tool < 0) or (H.Tool > High(Drills.Tools)) then Continue;
      T := Drills.Tools[H.Tool];
      if not LPDrillFilterAccepts(DrillFilter,T.Diameter,T.Plated) then Continue;
      { mesmo mapeamento das trajetorias do laser: copia, rotacao, escala e espelho Bottom }
      A := WorldPoint(Item,LPPoint(H.X,H.Y));
      if H.Slot then
      begin
        B := WorldPoint(Item,LPPoint(H.X2,H.Y2));
        Plan.AddSlot(A.X,A.Y,B.X,B.Y,T.Diameter,T.Plated);
      end
      else Plan.AddHole(A.X,A.Y,T.Diameter,T.Plated);
    end;
    if RegistrationPins then
    begin
      Box := LPEmptyRect;
      LPRectInclude(Box,Item.X,Item.Y);
      LPRectInclude(Box,Item.X+Item.PlacedWidth,Item.Y+Item.PlacedHeight);
      { eixo vertical no centro da placa: virar a placa nesse eixo mantem os pinos }
      LPRegistrationHoles(Box,Item.X+Item.PlacedWidth/2,RegistrationOffset,P1,P2);
      Plan.AddHole(P1.X,P1.Y,RegistrationDiameter,False);
      Plan.AddHole(P2.X,P2.Y,RegistrationDiameter,False);
    end;
  end;
  Plan.Optimize(0,0);
end;

function TLaserPCBProject.ValidateDrilling(Errors: TStrings): Boolean;
var N, I: Integer; Plan: TLPDrillPlan; B: TLPRect;
begin
  N := Errors.Count;
  if HasSVG then Errors.Add('Furacao requer um projeto Gerber + Excellon');
  if Drills.HoleCount = 0 then Errors.Add('Importe um arquivo Excellon');
  Layout.Validate(Errors);
  if Layout.Count = 0 then Errors.Add('Importe uma placa');
  LPValidateRouterOptions(Router,Errors);
  if RegistrationPins then
  begin
    if not (FiniteNumber(RegistrationOffset) and FiniteNumber(RegistrationDiameter)) or
      (RegistrationDiameter <= 0) or (RegistrationOffset < RegistrationDiameter/2) then
      Errors.Add('Pinos de registro: afastamento deve ser maior que o raio do pino');
    for I := 0 to Layout.Count-1 do
      if Abs(Frac(Layout.Item(I).Rotation/180)) > 1e-6 then
        Errors.Add(Layout.Item(I).Name+': pinos de registro exigem rotacao 0 ou 180 graus');
  end;
  if Errors.Count = N then
  begin
    Plan := TLPDrillPlan.Create;
    try
      BuildDrillPlan(Plan);
      if Plan.HoleCount = 0 then Errors.Add('Nenhum furo passa pelo filtro de diametro/tipo')
      else
      begin
        B := Plan.Bounds;
        if (B.MinX < -1e-6) or (B.MinY < -1e-6) or (B.MaxX > Layout.BedWidth+1e-6) or
          (B.MaxY > Layout.BedHeight+1e-6) then
          Errors.Add('Furos ou pinos de registro fora da mesa');
      end;
    finally Plan.Free; end;
  end;
  Result := Errors.Count = N;
end;

function TLaserPCBProject.DrillProgram(const Title: string; GroupIndex: Integer): TStringList;
var Errors: TStringList; Plan: TLPDrillPlan;
begin
  Errors := TStringList.Create;
  try
    if not ValidateDrilling(Errors) then raise Exception.Create(Trim(Errors.Text));
  finally Errors.Free; end;
  Plan := TLPDrillPlan.Create;
  try
    BuildDrillPlan(Plan);
    Result := Plan.RouterGCode(Router,Title,GroupIndex);
  finally Plan.Free; end;
end;

function TLaserPCBProject.PathsForItem(Item: TLaserLayoutItem): TLPPaths;
var I: Integer;
begin
  for I := 0 to Min(Layout.Count,Length(FItemPaths))-1 do
    if Layout.Item(I) = Item then Exit(FItemPaths[I]);
  Result := FPaths;
end;
function TLaserPCBProject.WorldPoint(Item: TLaserLayoutItem; const P: TLPPoint): TLPPoint;
var X, Y: Double;
begin
  X := P.X - OriginX; Y := P.Y - OriginY;
  if (Side = lsBottom) and MirrorBottom then X := Width - X;
  Item.LocalToWorld(X, Y, Result.X, Result.Y);
end;
function TLaserPCBProject.Validate(Errors: TStrings; ForExport: Boolean): Boolean;
var I, J, K: Integer; Q: TLPPoint; B: TLPRect; Job: TLaserPCBJob; ItemPaths: TLPPaths;
begin
  Layout.Validate(Errors);
  if Layout.Count = 0 then Errors.Add('Importe uma placa');
  ClassifyWarnings(Errors, nil);
  if Length(FPaths) = 0 then Errors.Add('Atualize as trajetorias CAM');
  for I := 0 to Layout.Count - 1 do
  begin
    B := LPEmptyRect; ItemPaths := PathsForItem(Layout.Item(I));
    for J := 0 to High(ItemPaths) do
      for K := 0 to High(ItemPaths[J]) do
      begin Q := WorldPoint(Layout.Item(I), ItemPaths[J][K]); LPRectInclude(B, Q.X, Q.Y); end;
    if B.Valid and ((B.MinX < Layout.Item(I).X-1e-6) or
      (B.MinY < Layout.Item(I).Y-1e-6) or
      (B.MaxX > Layout.Item(I).X+Layout.Item(I).PlacedWidth+1e-6) or
      (B.MaxY > Layout.Item(I).Y+Layout.Item(I).PlacedHeight+1e-6)) then
      Errors.Add(Layout.Item(I).Name + ': trajetorias fora da placa');
  end;
  if ForExport and (Errors.Count = 0) then
  begin
    Job := BuildJob;
    try
      try TLaserGCodeExporter.ValidateJob(Job);
      except on E: Exception do Errors.Add(E.Message); end;
    finally Job.Free; end;
  end;
  Result := Errors.Count = 0;
end;
function TLaserPCBProject.BuildJob: TLaserPCBJob;
var I, J, K: Integer; Q: TLPPoint; ItemPaths: TLPPaths;
begin
  Result := TLaserPCBJob.Create;
  try
    Result.Profile := Profile;
    { Passes na isolacao sao aneis de offset; nao repetir todos os aneis N vezes. }
    if Mode = cmIsolation then Result.Profile.Passes := 1;
    Result.Width := Layout.BedWidth; Result.Height := Layout.BedHeight; Result.Side := Side;
    for I := 0 to Layout.Count - 1 do
    begin
      ItemPaths := PathsForItem(Layout.Item(I));
      for J := 0 to High(ItemPaths) do
        for K := 0 to High(ItemPaths[J]) do
        begin
          Q := WorldPoint(Layout.Item(I), ItemPaths[J][K]);
          Result.AddPoint(Q.X, Q.Y, K > 0);
        end;
    end;
  except Result.Free; raise; end;
end;

{ ---------------- camadas de corte ---------------- }

function TLaserPCBProject.OperationCount: Integer;
begin Result := FOperations.Count; end;
function TLaserPCBProject.Operation(I: Integer): TLPOperation;
begin Result := TLPOperation(FOperations[I]); end;
function TLaserPCBProject.AddOperation(AMode: TLPCamMode; const AName: string; AColor: Integer): TLPOperation;
begin
  Result := TLPOperation.Create;
  Result.Mode := AMode; Result.Process := Profile.Process; Result.Name := AName; Result.ColorIndex := EnsureRange(AColor,0,29);
  if AMode = cmLayerHatch then Result.SourceLayer := SelectedLayer;
  FOperations.Add(Result);
end;
procedure TLaserPCBProject.DeleteOperation(I: Integer);
begin Operation(I).Free; FOperations.Delete(I); end;
procedure TLaserPCBProject.MoveOperation(I, Delta: Integer);
var J: Integer;
begin
  J := I + Delta;
  if (I < 0) or (I >= OperationCount) or (J < 0) or (J >= OperationCount) then Exit;
  FOperations.Exchange(I,J);
end;
procedure TLaserPCBProject.ClearOperations;
var I: Integer;
begin
  for I := 0 to FOperations.Count-1 do TObject(FOperations[I]).Free;
  FOperations.Clear;
end;
procedure TLaserPCBProject.InvalidateOperations;
var I: Integer;
begin
  if FOperations = nil then Exit;
  for I := 0 to OperationCount-1 do Operation(I).ItemPaths := nil;
end;

procedure TLaserPCBProject.FollowTrackValues;
var I: Integer; Track: TLPOperation;
begin
  Track := nil;
  for I := 0 to OperationCount-1 do
    if (Operation(I).Mode = cmIsolation) and (Operation(I).Power > 0) and (Operation(I).Feed > 0) then
    begin Track := Operation(I); Break; end;
  if Track = nil then Exit;
  for I := 0 to OperationCount-1 do
    with Operation(I) do
      { cortar o furo pede outra potencia: nunca copia da trilha }
      if FollowTrack and (Mode = cmDrillMarks) and (MarkKind <> mkCutHole) then
      begin
        Power := Track.Power; Feed := Track.Feed; Process := Track.Process;
        Passes := Max(1,Track.Repeats); Estimated := Track.Estimated;
      end;
end;

function TLaserPCBProject.HolesLeftOut: Boolean;
var I: Integer;
begin
  Result := not HasSVG and (Drills.HoleCount > 0);
  for I := 0 to OperationCount-1 do
    if (Operation(I).Mode = cmDrillMarks) and Operation(I).Output then Result := False;
end;

procedure TLaserPCBProject.IncludeHoles;
var I: Integer;
begin
  if not HolesLeftOut then Exit;
  for I := 0 to OperationCount-1 do
    with Operation(I) do
      if Mode = cmDrillMarks then
      begin
        Output := True; Show := True;
        if (Power <= 0) and (Feed <= 0) and (MarkKind <> mkCutHole) then
        begin MarkKind := mkOutline; FollowTrack := True; end;
        Exit;
      end;
  CreateDefaultOperations;
end;

procedure TLaserPCBProject.CreateDefaultOperations;
var I,K: Integer; Op: TLPOperation;CopperRole:TLPLayerRole;

  function HasMode(M: TLPCamMode): Boolean;
  var K: Integer;
  begin
    Result := False;
    for K := 0 to OperationCount-1 do if Operation(K).Mode = M then Exit(True);
  end;

  function HasSource(Index: Integer): Boolean;
  var K: Integer;
  begin
    Result := False;
    for K := 0 to OperationCount-1 do
      if (Operation(K).Mode = cmLayerHatch) and (Operation(K).SourceLayer = Index) then Exit(True);
  end;

begin
  { Acrescenta as camadas tipicas do que ja foi importado e ainda nao tem
    camada. Ordem de trabalho: isolar o cobre, marcar furos, mascara,
    serigrafia e por ultimo o contorno. Camadas extras comecam sem Saida. }
  if HasSVG then
  begin
    if not HasMode(cmVectors) then AddOperation(cmVectors,'Vetores',0);
    Exit;
  end;
  if ((FindRole(lrTopCopper) <> nil) or (FindRole(lrBottomCopper) <> nil)) and
    not HasMode(cmIsolation) then AddOperation(cmIsolation,'Isolacao do cobre',1);
  if (Drills.HoleCount > 0) and not HasMode(cmDrillMarks) then
  begin
    { os furos fazem parte do componente: saem com as trilhas, no diametro real }
    Op := AddOperation(cmDrillMarks,'Furos',6);
    Op.MarkKind := mkOutline; Op.FollowTrack := True;
  end;
  for I := 0 to SourceCount-1 do
    if (Source(I).Role in [lrTopMask,lrBottomMask,lrTopSilk,lrBottomSilk]) and
      (Source(I).Layer.ShapeCount>0) and not HasSource(I) then
    begin
      if Source(I).Role in [lrTopMask,lrBottomMask] then
        Op := AddOperation(cmLayerHatch,LayerRoleName(Source(I).Role),3)
      else Op := AddOperation(cmLayerHatch,LayerRoleName(Source(I).Role),5);
      Op.SourceLayer := I; Op.Output := False;
      if Source(I).ComponentGeometry then Op.Show:=False;
      if Source(I).Role in [lrTopMask,lrTopSilk] then CopperRole:=lrTopCopper else CopperRole:=lrBottomCopper;
      for K:=1 to CopperLayerCount do if CopperSource(K).Role=CopperRole then begin Op.CopperLayer:=K;Break;end;
    end;
  if (FindRole(lrOutline) <> nil) and not HasMode(cmOutline) then
  begin Op := AddOperation(cmOutline,'Contorno da placa',0); Op.Output := False; end;
  { o contorno solta a placa: deve ser a ultima camada a cortar }
  for I := OperationCount-2 downto 0 do
    if (Operation(I).Mode = cmOutline) and (Operation(I+1).Mode <> cmOutline) then
      FOperations.Move(I,OperationCount-1);
end;

procedure TLaserPCBProject.ApplyOperation(Op: TLPOperation);
begin
  Mode := Op.Mode; Profile.Process := Op.Process;
  Profile.Power := Op.Power; Profile.Feed := Op.Feed; Profile.Passes := Op.Passes;
  Overlap := Op.Overlap; MarkKind := Op.MarkKind; MarkDiameter := Op.MarkDiameter;
  if Op.Mode = cmLayerHatch then SelectedLayer := Op.SourceLayer;
end;

function TLaserPCBProject.OperationOnActiveCopper(Op: TLPOperation): Boolean;
var S:TLPSource;
begin
  if Op.CopperLayer=0 then Exit(True);
  S:=CopperSource(Op.CopperLayer);
  if S=nil then Exit(False);
  if ActiveCopperIndex>0 then Exit(Op.CopperLayer=ActiveCopperIndex);
  Result:=((Side=lsTop) and (S.Role=lrTopCopper)) or
    ((Side=lsBottom) and (S.Role=lrBottomCopper));
end;
procedure TLaserPCBProject.GenerateOperations;
var I, J, Count: Integer; Op: TLPOperation; SavedMode: TLPCamMode; SavedProfile: TLaserProfile;
  SavedOverlap, SavedMarkDia: Double; SavedSelected: Integer; SavedMark: TLPMarkKind;
begin
  SavedMode := Mode; SavedProfile := Profile; SavedOverlap := Overlap;
  SavedSelected := SelectedLayer; SavedMark := MarkKind; SavedMarkDia := MarkDiameter;
  InvalidateOperations; Count := 0; FollowTrackValues;
  try
    for I := 0 to OperationCount-1 do
    begin
      Op := Operation(I);
      if not (Op.Output or Op.Show) or not OperationOnActiveCopper(Op) then Continue;
      if (Op.Mode = cmLayerHatch) and ((Op.SourceLayer < 0) or (Op.SourceLayer >= SourceCount)) then
        raise Exception.Create(Op.Caption+' '+Op.Name+': escolha a camada a preencher');
      ApplyOperation(Op);
      { Potencia/velocidade nao alteram a geometria; passadas = aneis na isolacao. }
      if Op.Passes < 1 then Profile.Passes := 1;
      try Generate;
      except on E: Exception do raise Exception.Create(Op.Caption+' '+Op.Name+': '+E.Message); end;
      SetLength(Op.ItemPaths,Layout.Count);
      for J := 0 to Layout.Count-1 do Op.ItemPaths[J] := PathsForItem(Layout.Item(J));
      Inc(Count);
    end;
    if Count = 0 then raise Exception.Create('Ligue a Saida ou Mostrar de pelo menos uma camada');
  finally
    { o processo unico volta ao estado anterior; a previa usa as camadas }
    Mode := SavedMode; Profile := SavedProfile; Overlap := SavedOverlap;
    SelectedLayer := SavedSelected; MarkKind := SavedMark; MarkDiameter := SavedMarkDia;
  end;
end;

function TLaserPCBProject.CheckSpotClearance(out MinClearance: Double): TLPShortIssues;
type
  TPairRec = record
    CA, CB: Integer;
    Dist: Double;
    Mid: TLPPoint;
  end;
  TShortPoly = record
    Path: TLPPath;
    Box: TLPRect;
    Src: Integer;      { 0 = arquivo, 1 = componentes }
    Clear: Boolean;    { recorte (LPC): apaga o cobre desenhado antes dele }
  end;
var
  Spot, OX, OY: Double;
  Polys: array of TShortPoly;
  Parent: array of Integer;
  Pairs: array of TPairRec;
  I, J, K, CI, LayerIdx, NumLayers, NPolys, CA, CB, PairIdx: Integer;
  Found: Boolean;
  LName: string;
  L1, L2: TLPGerberLayer;
  Mid: TLPPoint;
  D: Double;

  function PointInPoly(const Pt: TLPPoint; const Poly: TLPPath): Boolean;
  var Idx, Prev: Integer; XInt: Double;
  begin
    Result := False;
    if Length(Poly) < 3 then Exit;
    Prev := High(Poly);
    for Idx := 0 to High(Poly) do
    begin
      if ((Poly[Idx].Y > Pt.Y) <> (Poly[Prev].Y > Pt.Y)) then
      begin
        XInt := Poly[Idx].X + (Pt.Y - Poly[Idx].Y) * (Poly[Prev].X - Poly[Idx].X) / (Poly[Prev].Y - Poly[Idx].Y);
        if Pt.X < XInt then Result := not Result;
      end;
      Prev := Idx;
    end;
  end;

  function PointSegClosest(const P, A, B: TLPPoint; out Q: TLPPoint): Double;
  var DX, DY, L2, T: Double;
  begin
    DX := B.X - A.X; DY := B.Y - A.Y;
    L2 := DX * DX + DY * DY;
    if L2 <= 1e-18 then
    begin
      Q := A;
      Exit(Hypot(P.X - A.X, P.Y - A.Y));
    end;
    T := EnsureRange(((P.X - A.X) * DX + (P.Y - A.Y) * DY) / L2, 0.0, 1.0);
    Q.X := A.X + T * DX; Q.Y := A.Y + T * DY;
    Result := Hypot(P.X - Q.X, P.Y - Q.Y);
  end;

  function SegsIntersect(const A1, A2, B1, B2: TLPPoint; out Hit: TLPPoint): Boolean;
  var D1, D2, D3, D4, Den, U: Double;
    function Cross(const O, P, Q: TLPPoint): Double;
    begin Result := (P.X - O.X) * (Q.Y - O.Y) - (P.Y - O.Y) * (Q.X - O.X); end;
  begin
    Result := False;
    if (Max(A1.X, A2.X) < Min(B1.X, B2.X) - 1e-9) or (Max(B1.X, B2.X) < Min(A1.X, A2.X) - 1e-9) or
       (Max(A1.Y, A2.Y) < Min(B1.Y, B2.Y) - 1e-9) or (Max(B1.Y, B2.Y) < Min(A1.Y, A2.Y) - 1e-9) then Exit;
    D1 := Cross(B1, B2, A1); D2 := Cross(B1, B2, A2);
    D3 := Cross(A1, A2, B1); D4 := Cross(A1, A2, B2);
    if ((D1 > 1e-9) and (D2 < -1e-9) or (D1 < -1e-9) and (D2 > 1e-9)) and
       ((D3 > 1e-9) and (D4 < -1e-9) or (D3 < -1e-9) and (D4 > 1e-9)) then
    begin
      Den := (A2.X - A1.X) * (B2.Y - B1.Y) - (A2.Y - A1.Y) * (B2.X - B1.X);
      if Abs(Den) > 1e-12 then
      begin
        U := ((B1.X - A1.X) * (B2.Y - B1.Y) - (B1.Y - A1.Y) * (B2.X - B1.X)) / Den;
        Hit.X := A1.X + U * (A2.X - A1.X); Hit.Y := A1.Y + U * (A2.Y - A1.Y);
      end else Hit := A1;
      Exit(True);
    end;
    Result := False;
  end;

  function SegSegClosest(const A1, A2, B1, B2: TLPPoint; out C1, C2: TLPPoint): Double;
  var D0: Double; Q: TLPPoint;
  begin
    if SegsIntersect(A1, A2, B1, B2, Q) then begin C1 := Q; C2 := Q; Exit(0); end;
    Result := PointSegClosest(A1, B1, B2, Q); C1 := A1; C2 := Q;
    D0 := PointSegClosest(A2, B1, B2, Q); if D0 < Result then begin Result := D0; C1 := A2; C2 := Q; end;
    D0 := PointSegClosest(B1, A1, A2, Q); if D0 < Result then begin Result := D0; C1 := Q; C2 := B1; end;
    D0 := PointSegClosest(B2, A1, A2, Q); if D0 < Result then begin Result := D0; C1 := Q; C2 := B2; end;
  end;

  function BoxGap(const R1, R2: TLPRect): Double;
  var DX, DY: Double;
  begin
    DX := Max(0.0, Max(R1.MinX - R2.MaxX, R2.MinX - R1.MaxX));
    DY := Max(0.0, Max(R1.MinY - R2.MaxY, R2.MinY - R1.MaxY));
    Result := Hypot(DX, DY);
  end;

  function SegBox(const A, B: TLPPoint): TLPRect;
  begin
    Result := LPEmptyRect;
    LPRectInclude(Result, A.X, A.Y); LPRectInclude(Result, B.X, B.Y);
  end;

  { menor distancia entre as bordas; Limit quando nao ha nada mais perto que isso }
  function EdgeDist(const P1, P2: TLPPath; const Box2: TLPRect; Limit: Double;
    out MidPt: TLPPoint; out On2: TLPPoint): Double;
  var A, B, NA, NB: Integer; C1, C2, A1, A2: TLPPoint; D0: Double; R: TLPRect;
  begin
    NA := Length(P1); NB := Length(P2); Result := Limit;
    MidPt := P1[0]; On2 := P2[0];
    for A := 0 to NA - 1 do
    begin
      A1 := P1[A]; A2 := P1[(A + 1) mod NA];
      R := SegBox(A1, A2);
      if BoxGap(R, Box2) >= Result then Continue;
      for B := 0 to NB - 1 do
      begin
        if BoxGap(R, SegBox(P2[B], P2[(B + 1) mod NB])) >= Result then Continue;
        D0 := SegSegClosest(A1, A2, P2[B], P2[(B + 1) mod NB], C1, C2);
        if D0 < Result then
        begin
          Result := D0; On2 := C2;
          MidPt := LPPoint((C1.X + C2.X) * 0.5, (C1.Y + C2.Y) * 0.5);
          if Result <= 1e-6 then Exit;
        end;
      end;
    end;
  end;

  { distancia de J ate o cobre I. Se J esta dentro de um recorte feito em I,
    vale a distancia ate a borda do recorte }
  function CopperDist(I0, J0: Integer; Limit: Double; out MidPt: TLPPoint): Double;
  var C: Integer; D0, Best: Double; M, Q: TLPPoint; Inside: Boolean;
  begin
    if (Length(Polys[I0].Path) < 3) or (Length(Polys[J0].Path) < 3) then
    begin MidPt := LPPoint(0, 0); Exit(MaxDouble); end;
    Inside := False; Best := 0;
    for C := I0 + 1 to J0 - 1 do
    begin
      if not Polys[C].Clear or (Polys[C].Src <> Polys[I0].Src) then Continue;
      if BoxGap(Polys[C].Box, Polys[J0].Box) > 0 then Continue;
      if not PointInPoly(Polys[J0].Path[0], Polys[C].Path) then Continue;
      D0 := EdgeDist(Polys[J0].Path, Polys[C].Path, Polys[C].Box, Limit, M, Q);
      if D0 <= 1e-6 then Continue;  { J atravessa a borda do recorte }
      { a borda do recorte so conta onde ha cobre de I do outro lado }
      if (D0 < Limit) and not PointInPoly(Q, Polys[I0].Path) then D0 := Limit;
      if not Inside or (D0 > Best) then begin Best := D0; MidPt := M; end;
      Inside := True;
    end;
    if Inside then Exit(Best);
    MidPt := Polys[J0].Path[0];
    if PointInPoly(MidPt, Polys[I0].Path) then Exit(0);
    MidPt := Polys[I0].Path[0];
    if PointInPoly(MidPt, Polys[J0].Path) then Exit(0);
    Result := EdgeDist(Polys[I0].Path, Polys[J0].Path, Polys[J0].Box, Limit, MidPt, Q);
  end;

  procedure AddLayerPolys(L: TLPGerberLayer; ASrc: Integer);
  var SIdx, IIdx, PIdx, PtIdx, N: Integer; Sh: TLPGShape; Pt: TLPPath; B: TLPRect;
  begin
    if L = nil then Exit;
    for SIdx := 0 to L.ShapeCount - 1 do
    begin
      Sh := L.Shape(SIdx);
      for IIdx := 0 to High(Sh.Items) do
      begin
        if not Sh.Items[IIdx].Dark then Continue;
        for PIdx := 0 to High(Sh.Items[IIdx].Paths) do
        begin
          Pt := Sh.Items[IIdx].Paths[PIdx];
          if Length(Pt) < 3 then Continue;
          B := LPEmptyRect;
          for PtIdx := 0 to High(Pt) do LPRectInclude(B, Pt[PtIdx].X, Pt[PtIdx].Y);
          if not B.Valid then Continue;
          N := Length(Polys);
          SetLength(Polys, N + 1);
          Polys[N].Path := Pt;
          Polys[N].Box := B;
          Polys[N].Src := ASrc;
          Polys[N].Clear := not Sh.Dark;
        end;
      end;
    end;
  end;

  function UF(X: Integer): Integer;
  begin
    while Parent[X] <> X do
    begin
      Parent[X] := Parent[Parent[X]];
      X := Parent[X];
    end;
    Result := X;
  end;

begin
  Result := nil;
  FShortIssues := nil;
  MinClearance := 0;
  Spot := Profile.SpotMM;
  if HasSVG or not FiniteNumber(Spot) or (Spot <= 1e-6) then Exit;
  OX := OriginX; OY := OriginY;
  if CopperLayerCount > 0 then NumLayers := CopperLayerCount else NumLayers := 2;
  for LayerIdx := 1 to NumLayers do
  begin
    Polys := nil;
    if CopperLayerCount > 0 then
    begin
      CI := LayerIdx;
      LName := CopperLayerName(LayerIdx);
      L1 := CopperSource(LayerIdx).Layer;
      if (CopperSource(LayerIdx).Role = lrTopCopper) and (FComponentSources[0] <> nil) then L2 := FComponentSources[0].Layer
      else if (CopperSource(LayerIdx).Role = lrBottomCopper) and (FComponentSources[1] <> nil) then L2 := FComponentSources[1].Layer
      else L2 := nil;
      if L1 = L2 then L2 := nil;
    end
    else
    begin
      CI := 0;
      if LayerIdx = 1 then
      begin
        LName := 'Top'; L1 := FindRole(lrTopCopper);
        if FComponentSources[0] <> nil then L2 := FComponentSources[0].Layer else L2 := nil;
      end
      else
      begin
        LName := 'Bottom'; L1 := FindRole(lrBottomCopper);
        if FComponentSources[1] <> nil then L2 := FComponentSources[1].Layer else L2 := nil;
      end;
      if L1 = L2 then L2 := nil;
    end;
    AddLayerPolys(L1, 0);
    AddLayerPolys(L2, 1);
    NPolys := Length(Polys);
    if NPolys < 2 then Continue;
    SetLength(Parent, NPolys);
    for I := 0 to NPolys - 1 do Parent[I] := I;
    for I := 0 to NPolys - 1 do
      for J := I + 1 to NPolys - 1 do
      begin
        if Polys[I].Clear or Polys[J].Clear then Continue;
        if UF(I) = UF(J) then Continue;
        if BoxGap(Polys[I].Box, Polys[J].Box) > 1e-6 then Continue;
        if CopperDist(I, J, 1e-5, Mid) <= 1e-6 then
          Parent[UF(I)] := UF(J);
      end;
    Pairs := nil;
    for I := 0 to NPolys - 1 do
      for J := I + 1 to NPolys - 1 do
      begin
        if Polys[I].Clear or Polys[J].Clear then Continue;
        CA := UF(I); CB := UF(J);
        if CA = CB then Continue;
        if BoxGap(Polys[I].Box, Polys[J].Box) >= Spot - 1e-6 then Continue;
        D := CopperDist(I, J, Spot, Mid);
        if (D > 1e-6) and (D < Spot - 1e-6) then
        begin
          if CA > CB then begin K := CA; CA := CB; CB := K; end;
          Found := False;
          for PairIdx := 0 to High(Pairs) do
            if (Pairs[PairIdx].CA = CA) and (Pairs[PairIdx].CB = CB) then
            begin
              Found := True;
              if D < Pairs[PairIdx].Dist then
              begin
                Pairs[PairIdx].Dist := D;
                Pairs[PairIdx].Mid := Mid;
              end;
              Break;
            end;
          if not Found then
          begin
            PairIdx := Length(Pairs);
            SetLength(Pairs, PairIdx + 1);
            Pairs[PairIdx].CA := CA;
            Pairs[PairIdx].CB := CB;
            Pairs[PairIdx].Dist := D;
            Pairs[PairIdx].Mid := Mid;
          end;
        end;
      end;
    for PairIdx := 0 to High(Pairs) do
    begin
      K := Length(Result);
      SetLength(Result, K + 1);
      Result[K].X := Pairs[PairIdx].Mid.X - OX;
      Result[K].Y := Pairs[PairIdx].Mid.Y - OY;
      Result[K].Clearance := Pairs[PairIdx].Dist;
      Result[K].CopperIndex := CI;
      Result[K].LayerName := LName;
      if (MinClearance = 0) or (Pairs[PairIdx].Dist < MinClearance) then
        MinClearance := Pairs[PairIdx].Dist;
    end;
  end;
  FShortIssues := Copy(Result);
end;

procedure TLaserPCBProject.ClassifyWarnings(Blocking, NonBlocking: TStrings);
var I, J: Integer; P: TLPPaths; L: TLPGerberLayer; S: TLPSource; IsCopper: Boolean; W: string;
  procedure AddBlk(const Msg: string); begin if Blocking <> nil then Blocking.Add(Msg); end;
  procedure AddWarn(const Msg: string); begin if NonBlocking <> nil then NonBlocking.Add(Msg); end;
begin
  if HasSVG then
  begin
    for I := 0 to FSVG.Warnings.Count - 1 do
    begin
      W := FSVG.Warnings[I];
      if (Pos('viewBox', W) > 0) or (Pos('recorte ou mascara', W) > 0) then AddBlk(W)
      else AddWarn(W);
    end;
    Exit;
  end;
  L := FindRole(lrOutline);
  if L <> nil then
  begin
    P := L.TracePaths;
    for I := 0 to High(P) do
      if not LPIsClosed(P[I], 0.01) then AddBlk('Contorno da placa esta aberto');
    if Length(P) = 0 then AddBlk('Contorno sem linhas de centro reconhecidas');
  end;
  if not FBounds.Valid and (SourceCount > 0) then
    AddBlk('Importe um contorno Gerber fechado para gerar CAM');
  for I := 0 to SourceCount - 1 do
  begin
    S := Source(I);
    IsCopper := (S.Role in [lrTopCopper, lrBottomCopper]) or (S.CopperIndex > 0);
    for J := 0 to S.Layer.Warnings.Count - 1 do
      if IsCopper then AddBlk(S.Layer.Warnings[J])
      else AddWarn(S.Layer.Warnings[J]);
    if S.Layer.Negative then AddBlk('Gerber negativo precisa de conversao para positivo');
  end;
  for I := 0 to Drills.Warnings.Count - 1 do
    AddWarn(Drills.Warnings[I]);
end;

function TLaserPCBProject.ValidateOperations(Errors: TStrings; ForExport: Boolean): Boolean;
var I, J, K, L, N, Outputs: Integer; Op: TLPOperation; B: TLPRect; Q: TLPPoint;
  Item: TLaserLayoutItem; P: TLPPaths; Job: TLaserPCBJob; Name: string;
begin
  N := Errors.Count; FollowTrackValues;
  Layout.Validate(Errors);
  if Layout.Count = 0 then Errors.Add('Importe uma placa');
  ClassifyWarnings(Errors, nil);
  if not FiniteNumber(Profile.SMax) or (Profile.SMax < 1) then Errors.Add('S-max da maquina invalido');
  Outputs := 0;
  for I := 0 to OperationCount-1 do
  begin
    Op := Operation(I);
    if (Op.CopperLayer<0) or (Op.CopperLayer>CopperLayerCount) then
      begin Errors.Add(Op.Name+': camada de cobre invalida');Continue;end;
    if not Op.Output or not OperationOnActiveCopper(Op) then Continue;
    Inc(Outputs); Name := Op.Caption+' '+Op.Name+': ';
    if not FiniteNumber(Op.Power) or (Op.Power <= 0) then Errors.Add(Name+'potencia nao calibrada')
    else if Op.Power > Profile.SMax then Errors.Add(Name+'potencia maior que o S-max')
    else if Round(Op.Power) < 1 then Errors.Add(Name+'potencia seria arredondada para S0');
    if not FiniteNumber(Op.Feed) or (Op.Feed < 0.001) then Errors.Add(Name+'velocidade nao calibrada');
    if (Op.Passes < 1) or (Op.Passes > 1000) then Errors.Add(Name+'use 1 a 1000 passadas');
    if (Op.Repeats < 1) or (Op.Repeats > 1000) then Errors.Add(Name+'use 1 a 1000 repeticoes');
    if not Op.Generated then begin Errors.Add(Name+'atualize as trajetorias'); Continue; end;
    for J := 0 to Min(Layout.Count,Length(Op.ItemPaths))-1 do
    begin
      Item := Layout.Item(J); P := Op.ItemPaths[J]; B := LPEmptyRect;
      for K := 0 to High(P) do
        for L := 0 to High(P[K]) do
        begin Q := WorldPoint(Item,P[K][L]); LPRectInclude(B,Q.X,Q.Y); end;
      if B.Valid and ((B.MinX < Item.X-1e-6) or (B.MinY < Item.Y-1e-6) or
        (B.MaxX > Item.X+Item.PlacedWidth+1e-6) or (B.MaxY > Item.Y+Item.PlacedHeight+1e-6)) then
        Errors.Add(Name+Item.Name+': trajetorias fora da placa');
    end;
  end;
  if Outputs = 0 then Errors.Add('Nenhuma camada com Saida ligada');
  if ForExport and (Errors.Count = N) then
  begin
    Job := BuildOperationsJob;
    try
      try TLaserGCodeExporter.ValidateJob(Job);
      except on E: Exception do Errors.Add(E.Message); end;
    finally Job.Free; end;
  end;
  Result := Errors.Count = N;
end;

function TLaserPCBProject.BuildOperationsJob: TLaserPCBJob;
var I, J, K, L, R, Repeats: Integer; Op: TLPOperation; Q: TLPPoint; P: TLPPaths;
begin
  Result := TLaserPCBJob.Create;
  try
    Result.Profile := Profile; Result.Profile.Passes := 1; Result.Profile.Power := 0; Result.Profile.Feed := 0;
    Result.Width := Layout.BedWidth; Result.Height := Layout.BedHeight; Result.Side := Side;
    for I := 0 to OperationCount-1 do
    begin
      Op := Operation(I);
      if not (Op.Output and Op.Generated) or not OperationOnActiveCopper(Op) then Continue;
      { Na isolacao as passadas ja sao aneis de offset; Repeats repete os aneis. }
      if Op.Mode = cmIsolation then Repeats := Max(1,Op.Repeats) else Repeats := Max(1,Op.Passes);
      for R := 1 to Repeats do
        for J := 0 to Min(Layout.Count,Length(Op.ItemPaths))-1 do
        begin
          P := Op.ItemPaths[J];
          for K := 0 to High(P) do
            for L := 0 to High(P[K]) do
            begin
              Q := WorldPoint(Layout.Item(J),P[K][L]);
              Result.AddPointWithParams(Q.X,Q.Y,L > 0,Op.Power,Op.Feed);
            end;
        end;
    end;
  except Result.Free; raise; end;
end;

function TLaserPCBProject.AnyGenerated: Boolean;
var I: Integer;
begin
  for I := 0 to OperationCount-1 do
    if Operation(I).Generated then Exit(True);
  Result := False;
end;
procedure TLaserPCBProject.EstimateOperations(RapidFeed: Double; out CutMM, TravelMM, Seconds: Double);
var I, J, K, R, Repeats: Integer; Op: TLPOperation; P: TLPPaths; Last, A: TLPPoint; Len: Double;
begin
  CutMM := 0; TravelMM := 0; Seconds := 0; Last := LPPoint(0,0);
  if RapidFeed <= 0 then RapidFeed := 3000;
  for I := 0 to OperationCount-1 do
  begin
    Op := Operation(I);
    if not (Op.Output and Op.Generated) or not OperationOnActiveCopper(Op) then Continue;
    if Op.Mode = cmIsolation then Repeats := Max(1,Op.Repeats) else Repeats := Max(1,Op.Passes);
    for R := 1 to Repeats do
      for J := 0 to Min(Layout.Count,Length(Op.ItemPaths))-1 do
      begin
        P := Op.ItemPaths[J];
        for K := 0 to High(P) do
        begin
          if Length(P[K]) = 0 then Continue;
          A := WorldPoint(Layout.Item(J),P[K][0]);
          TravelMM := TravelMM + LPDist(Last,A);
          Len := LPPathLength(P[K]);
          CutMM := CutMM + Len;
          if Op.Feed > 0 then Seconds := Seconds + Len/Op.Feed*60;
          Last := WorldPoint(Layout.Item(J),P[K][High(P[K])]);
        end;
      end;
  end;
  Seconds := Seconds + TravelMM/RapidFeed*60;
end;
end.
