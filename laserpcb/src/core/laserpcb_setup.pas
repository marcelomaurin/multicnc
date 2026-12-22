unit laserpcb_setup;
{ Setup do LaserPCB: potencia (%), velocidade e passadas por tipo de camada.
  Indicar o tipo de uma camada (corte, trilha, texto, verso...) preenche a
  camada com estes valores. Fica no computador, nao no projeto: sao valores da
  maquina e do material do usuario. Zero = ainda nao definido. }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Math, fpjson, jsonparser, laserpcb_types, laserpcb_project,
  laserpcb_drill, laserpcb_roles, laserpcb_powerest;
type
  TLPLayerKind = (lkTrackTop, lkTrackBottom, lkTextTop, lkTextBottom, lkMask,
    lkHoleMark, lkHoleCut, lkBoardCut, lkVector);
  TLPKindSetup = record
    Percent, Feed: Double;
    Passes: Integer;         { na isolacao: repeticoes de cada anel }
    Process: TLaserProcess;  { trilhas: tirar a tinta ou o proprio cobre }
    Estimated: Boolean;      { veio da estimativa, ainda nao testado }
  end;
  TLPSetup = class
  public
    Items: array[TLPLayerKind] of TLPKindSetup;
    constructor Create;
    procedure Clear;
    procedure Assign(Source: TLPSetup);
    function Defined(K: TLPLayerKind): Boolean;
    procedure LoadFromFile(const FileName: string);
    procedure SaveToFile(const FileName: string);
    { preenche pela potencia do laser; devolve os tipos sem estimativa viavel }
    function Estimate(const Input: TLPEstimateInput): string;
  end;

{ arquivo padrao, na pasta de configuracao da suite }
function LPSetupFile: string;
function LayerKindName(K: TLPLayerKind): string;
{ tipo que corresponde aos parametros atuais da camada }
function LPKindOf(P: TLaserPCBProject; Op: TLPOperation): TLPLayerKind;
{ transforma a camada no tipo indicado; erro se a placa nao tem o necessario }
procedure LPSetKind(P: TLaserPCBProject; Op: TLPOperation; K: TLPLayerKind);
{ copia os valores do Setup para a camada; False se o tipo nao foi definido }
function LPApplySetup(P: TLaserPCBProject; Setup: TLPSetup; Op: TLPOperation): Boolean;
function LPEstimateKind(K: TLPLayerKind; Process: TLaserProcess): TLPEstimateKind;

implementation
uses multisuite_paths;

const
  KEYS: array[TLPLayerKind] of string = ('trilha_frente','trilha_verso','texto_frente',
    'texto_verso','mascara','marcar_furo','furo','corte','vetor');
  COLORS: array[TLPLayerKind] of Integer = (1, 2, 5, 8, 3, 6, 4, 0, 0);

function LPSetupFile: string;
begin
  Result := SuiteConfigDir + 'laserpcb_setup.json';
end;

function LayerKindName(K: TLPLayerKind): string;
begin
  case K of
    lkTrackTop: Result := 'Trilha (frente)';
    lkTrackBottom: Result := 'Trilha (verso)';
    lkTextTop: Result := 'Texto / serigrafia (frente)';
    lkTextBottom: Result := 'Texto / serigrafia (verso)';
    lkMask: Result := 'Máscara de solda';
    lkHoleMark: Result := 'Marcar centro dos furos';
    lkHoleCut: Result := 'Furo (cortar)';
    lkBoardCut: Result := 'Corte da placa';
  else
    Result := 'Vetores SVG';
  end;
end;

constructor TLPSetup.Create;
begin
  inherited Create;
  Clear;
end;

procedure TLPSetup.Clear;
var K: TLPLayerKind;
begin
  for K := Low(K) to High(K) do
  begin
    Items[K].Percent := 0; Items[K].Feed := 0; Items[K].Passes := 1; Items[K].Estimated := False;
    if K in [lkTrackTop, lkTrackBottom, lkMask] then Items[K].Process := lpMaskResist
    else Items[K].Process := lpMarking;
  end;
end;

procedure TLPSetup.Assign(Source: TLPSetup);
begin
  Items := Source.Items;
end;

function Valid(const S: TLPKindSetup): Boolean;
begin
  Result := (S.Percent >= 0) and (S.Percent <= 100) and (S.Feed >= 0) and (S.Feed <= 100000) and
    (S.Passes >= 1) and (S.Passes <= 1000);
end;

function TLPSetup.Defined(K: TLPLayerKind): Boolean;
begin
  Result := (Items[K].Percent > 0) and (Items[K].Feed > 0);
end;

procedure TLPSetup.LoadFromFile(const FileName: string);
var L: TStringList; D: TJSONData; O, V: TJSONObject; K: TLPLayerKind; S: TLPKindSetup;
begin
  if not FileExists(FileName) then Exit;
  D := nil;
  L := TStringList.Create;
  try
    L.LoadFromFile(FileName);
    D := GetJSON(L.Text);
    if not (D is TJSONObject) or (TJSONObject(D).Get('format', '') <> 'laserpcb-setup') then
      raise Exception.Create('Arquivo de Setup inválido: ' + FileName);
    O := TJSONObject(D);
    for K := Low(K) to High(K) do
    begin
      V := O.Get(KEYS[K], TJSONObject(nil));
      if V = nil then Continue;
      S := Items[K];
      S.Percent := V.Get('percent', 0.0);
      S.Feed := V.Get('feed', 0.0);
      S.Passes := V.Get('passes', 1);
      S.Process := TLaserProcess(EnsureRange(V.Get('process', Ord(S.Process)), 0, Ord(High(TLaserProcess))));
      S.Estimated := V.Get('estimated', False);
      if not Valid(S) then raise Exception.Create('Setup: valores inválidos em ' + LayerKindName(K));
      Items[K] := S;
    end;
  finally
    D.Free;
    L.Free;
  end;
end;

procedure TLPSetup.SaveToFile(const FileName: string);
var L: TStringList; O: TJSONObject; K: TLPLayerKind;
begin
  for K := Low(K) to High(K) do
    if not Valid(Items[K]) then raise Exception.Create('Setup: valores inválidos em ' + LayerKindName(K));
  if not ForceDirectories(ExtractFileDir(ExpandFileName(FileName))) then
    raise Exception.Create('Não foi possível criar a pasta do Setup');
  O := TJSONObject.Create;
  L := TStringList.Create;
  try
    O.Add('format', 'laserpcb-setup');
    O.Add('version', 1);
    for K := Low(K) to High(K) do
      O.Add(KEYS[K], TJSONObject.Create(['percent', Items[K].Percent, 'feed', Items[K].Feed,
        'passes', Items[K].Passes, 'process', Ord(Items[K].Process), 'estimated', Items[K].Estimated]));
    L.Text := O.FormatJSON;
    L.SaveToFile(FileName);
  finally
    L.Free;
    O.Free;
  end;
end;

function LPEstimateKind(K: TLPLayerKind; Process: TLaserProcess): TLPEstimateKind;
begin
  case K of
    lkHoleCut, lkBoardCut: Result := ekCutBoard;
    lkTrackTop, lkTrackBottom, lkMask:
      if Process = lpDirectAblation then Result := ekCopper else Result := ekPaint;
  else
    Result := ekMarking;
  end;
end;

function TLPSetup.Estimate(const Input: TLPEstimateInput): string;
var K: TLPLayerKind; E: TLPEstimate;
begin
  Result := '';
  for K := Low(K) to High(K) do
  begin
    E := LPEstimate(Input, LPEstimateKind(K, Items[K].Process));
    if E.Feasible and (E.Feed > 0) then
    begin
      Items[K].Percent := Max(1, Round(E.Percent));
      Items[K].Feed := Round(E.Feed);
      Items[K].Passes := E.Passes;
      Items[K].Estimated := True;
    end
    else Result := Result + LineEnding + LayerKindName(K) + ': ' + E.Note;
  end;
end;

{ a camada pertence ao verso? }
function IsBottom(P: TLaserPCBProject; Op: TLPOperation): Boolean;
var S: TLPSource;
begin
  if Op.CopperLayer > 0 then
  begin
    S := P.CopperSource(Op.CopperLayer);
    if (S <> nil) and (S.Role = lrBottomCopper) then Exit(True);
    if (S <> nil) and (S.Role = lrTopCopper) then Exit(False);
  end;
  Result := P.Side = lsBottom;
end;

function LPKindOf(P: TLaserPCBProject; Op: TLPOperation): TLPLayerKind;
begin
  case Op.Mode of
    cmVectors: Exit(lkVector);
    cmOutline: Exit(lkBoardCut);
    cmDrillMarks: if Op.MarkKind = mkCutHole then Exit(lkHoleCut) else Exit(lkHoleMark);
    cmLayerHatch:
      if (Op.SourceLayer >= 0) and (Op.SourceLayer < P.SourceCount) then
        case P.Source(Op.SourceLayer).Role of
          lrTopMask, lrBottomMask: Exit(lkMask);
          lrTopSilk: Exit(lkTextTop);
          lrBottomSilk: Exit(lkTextBottom);
        end;
  end;
  if IsBottom(P, Op) then Result := lkTrackBottom else Result := lkTrackTop;
end;

function FindSource(P: TLaserPCBProject; Role: TLPLayerRole): Integer;
begin
  for Result := 0 to P.SourceCount - 1 do
    if (P.Source(Result).Role = Role) and (P.Source(Result).Layer.ShapeCount > 0) then Exit;
  Result := -1;
end;

function CopperOf(P: TLaserPCBProject; Role: TLPLayerRole): Integer;
begin
  for Result := 1 to P.CopperLayerCount do
    if P.CopperSource(Result).Role = Role then Exit;
  Result := 0;
end;

procedure LPSetKind(P: TLaserPCBProject; Op: TLPOperation; K: TLPLayerKind);
var I, C: Integer;

  procedure Hatch(Role, CopperRole: TLPLayerRole);
  begin
    I := Op.SourceLayer;
    if (Op.Mode <> cmLayerHatch) or (I < 0) or (I >= P.SourceCount) or (P.Source(I).Role <> Role) then
      I := FindSource(P, Role);
    if I < 0 then raise Exception.Create('A placa não tem "' + LayerRoleName(Role) + '". Importe a camada ou coloque componentes.');
    Op.Mode := cmLayerHatch;
    Op.SourceLayer := I;
    Op.CopperLayer := CopperOf(P, CopperRole);
  end;

begin
  if P.HasSVG <> (K = lkVector) then
    if P.HasSVG then raise Exception.Create('SVG usa só o tipo Vetores.')
    else raise Exception.Create('O tipo Vetores é só para arquivos SVG.');
  case K of
    lkVector: Op.Mode := cmVectors;
    lkTrackTop, lkTrackBottom:
    begin
      if K = lkTrackTop then C := CopperOf(P, lrTopCopper) else C := CopperOf(P, lrBottomCopper);
      if C = 0 then raise Exception.Create('Esta placa não tem cobre nessa face.');
      if not (Op.Mode in [cmIsolation, cmRemoveCopper]) then Op.Mode := cmIsolation;
      Op.CopperLayer := C;
    end;
    lkTextTop: Hatch(lrTopSilk, lrTopCopper);
    lkTextBottom: Hatch(lrBottomSilk, lrBottomCopper);
    lkMask:
      if FindSource(P, lrTopMask) >= 0 then
      begin
        if (Op.Mode = cmLayerHatch) and (LPKindOf(P, Op) = lkMask) then Exit;
        Hatch(lrTopMask, lrTopCopper);
      end
      else Hatch(lrBottomMask, lrBottomCopper);
    lkHoleMark, lkHoleCut:
    begin
      if P.Drills.HoleCount = 0 then raise Exception.Create('A placa não tem furos. Coloque componentes ou importe o Excellon.');
      Op.Mode := cmDrillMarks;
      if K = lkHoleCut then Op.MarkKind := mkCutHole
      else if Op.MarkKind = mkCutHole then Op.MarkKind := mkCenter;
      Op.CopperLayer := 0;
    end;
    lkBoardCut:
    begin
      if P.Width <= 0 then raise Exception.Create('Crie uma placa ou importe o contorno antes de cortar.');
      Op.Mode := cmOutline;
      Op.CopperLayer := 0;
    end;
  end;
  Op.Name := LayerKindName(K);
  Op.ColorIndex := COLORS[K];
  Op.ItemPaths := nil;
end;

function LPApplySetup(P: TLaserPCBProject; Setup: TLPSetup; Op: TLPOperation): Boolean;
var S: TLPKindSetup; K: TLPLayerKind;
begin
  K := LPKindOf(P, Op);
  Result := Setup.Defined(K);
  if not Result then Exit;
  S := Setup.Items[K];
  Op.Power := Max(1, Round(S.Percent * P.Profile.SMax / 100));
  Op.Feed := S.Feed;
  Op.Process := S.Process;
  { na isolacao Passes sao os aneis (largura isolada): repete cada anel }
  if Op.Mode = cmIsolation then Op.Repeats := S.Passes else Op.Passes := S.Passes;
  Op.Estimated := S.Estimated;
  Op.FollowTrack := False;
end;

end.
