unit laserart_model;

{ Modelo do LaserArt: camadas (cortes), objetos graficos e documento.

  Coordenadas em milimetros, sistema da maquina: origem no canto inferior
  esquerdo da mesa, X para a direita e Y para cima.

  Cada objeto pertence a uma camada (0..29). A camada define COMO o laser
  processa o objeto (linha, preenchimento ou imagem) e com quais parametros.
  Seguranca: camadas novas comecam com velocidade e potencia zeradas; o
  G-code so e gerado depois que o usuario informa valores calibrados. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics, fpjson, jsonparser, multisuite_numfmt;

const
  LA_LAYER_COUNT = 30;
  LA_FILE_EXT = '.lart';

type
  TLAPoint = record
    X, Y: Double;
  end;

  TLAPath = record
    Pts: array of TLAPoint;
    Closed: Boolean;
  end;

  TLAPaths = array of TLAPath;
  TLAPathWidths = array of Double;
  TLAWidths = array of TLAPathWidths;

  TLALayerMode = (lmLine, lmFill, lmImage);
  { novos no fim: os ordinais sao gravados no .lart }
  TLADither = (ldThreshold, ldFloyd, ldJarvis, ldGrayscale,
    ldHalftone,   { retícula de jornal: bolinhas numa grade inclinada }
    ldLines,      { gravura riscada: linhas com largura pelo tom }
    ldSketch,     { esboco: so as bordas da foto }
    ldStucki, ldAtkinson,
    ldSketchHatch); { esboco: bordas + hachuras nas sombras }
  TLAShapeKind = (skRect, skEllipse, skPolygon, skPath, skText, skImage,
    skGear, skStar, skPen);
  TLAStartFrom = (sfAbsolute, sfUserOrigin, sfWorkZero);

  TLALayer = class
  public
    Index: Integer;
    Mode: TLALayerMode;
    Speed: Double;       { mm/min }
    PowerMax: Double;    { % }
    PowerMin: Double;    { % (cinza em imagens; M4 dinamico) }
    Passes: Integer;
    Interval: Double;    { mm entre linhas (preenchimento / imagem) }
    AirAssist: Boolean;
    { pontes no corte (Linha): trechos sem laser que seguram a peca }
    TabWidth: Double;    { mm; 0 = sem pontes }
    TabSpacing: Double;  { mm de contorno entre pontes }
    Output: Boolean;
    Show: Boolean;
    { criada pelo usuario (Nova camada / paleta): fica na lista mesmo vazia }
    Defined: Boolean;
    constructor Create(AIndex: Integer);
    procedure Assign(Src: TLALayer);
    function Calibrated: Boolean;
    function Caption: string;   { "C02" }
  end;

  TLAShape = class
  public
    Kind: TLAShapeKind;
    Layer: Integer;
    Uid: Integer;                { marca fixa dada pelo RouterArt; 0 = sem marca }
    Name: string;
    X, Y, W, H: Double;          { caixa (antes da rotacao), canto inferior esquerdo }
    Angle: Double;               { graus, anti-horario, em torno do centro }
    MirrorX, MirrorY: Boolean;
    Locked: Boolean;
    Sides: Integer;              { poligono; pontas da estrela }
    CornerRadius: Double;        { retangulo }
    StarInner: Double;           { estrela: raio interno / externo }
    GearModule: Double;          { engrenagem: modulo (tamanho do dente), mm }
    GearBore: Double;            { engrenagem: furo central, mm (0 = sem) }
    TextSlant: Double;           { texto: inclinacao em graus (+ = para a direita) }
    TextArc: Double;             { texto: curvatura em graus de arco (+ = arco para cima) }
    EffectSize: Double;          { imagem: celula da reticula / passo das linhas, mm }
    EffectAngle: Double;         { imagem: angulo da reticula / linhas, graus }
    Local: TLAPaths;             { caminho/texto: geometria propria }
    LocalWidths: TLAWidths;      { caneta: espessura em mm por ponto de Local }
    LocalW, LocalH: Double;      { tamanho da geometria propria }
    StrokeWidth: Double;         { espessura do contorno em mm (0 = linha simples) }
    Text, FontName: string;
    Bold, Italic: Boolean;
    ImageFile: string;
    Dither: TLADither;
    Brightness, Contrast: Integer; { -100..100 }
    Invert: Boolean;
    { dados de execucao (nao salvos) }
    Preview: TObject;            { cache de bitmap do editor }
    PreviewKey: string;
    constructor Create(AKind: TLAShapeKind);
    destructor Destroy; override;
    procedure Assign(Src: TLAShape);
    function Clone: TLAShape;
    procedure InvalidatePreview;
    function KindName: string;
  end;

  TLADocument = class
  private
    FShapes: TList;
    function GetLayer(I: Integer): TLALayer;
  public
    Name, FileName: string;
    BedW, BedH: Double;
    Layers: array[0..LA_LAYER_COUNT - 1] of TLALayer;
    LayerOrder: array of Integer;   { ordem de execucao das camadas em uso }
    StartFrom: TLAStartFrom;
    JobOrigin: Integer;             { 0..8: linha a linha a partir do canto superior esquerdo }
    UserOriginX, UserOriginY: Double;
    SMax: Double;                   { $30 do GRBL }
    UseM3: Boolean;                 { False = M4 (potencia dinamica) }
    RapidSpeed: Double;             { estimativa de tempo }
    Optimize: Boolean;
    { laser e material para a estimativa de potencia (laserart_powerest) }
    LaserW, LaserSpot, LaserMaxFeed, MaterialThickness: Double;
    LaserSource, MaterialIndex: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function Count: Integer;
    function Shape(I: Integer): TLAShape;
    function Add(S: TLAShape): TLAShape;
    procedure Insert(Index: Integer; S: TLAShape);
    procedure Remove(S: TLAShape);
    function IndexOf(S: TLAShape): Integer;
    procedure MoveShape(S: TLAShape; NewIndex: Integer);
    { camadas }
    procedure EnsureLayerInOrder(L: Integer);
    procedure SyncLayerOrder;
    function LayerUsed(L: Integer): Boolean;
    procedure MoveLayer(L, Delta: Integer);
    property Layer[I: Integer]: TLALayer read GetLayer;
    { persistencia }
    function ToJSON: string;
    procedure FromJSON(const S: string);
    procedure SaveToFile(const FN: string);
    procedure LoadFromFile(const FN: string);
  end;

function LAPoint(X, Y: Double): TLAPoint; inline;
function LayerColor(I: Integer): TColor;
function LayerModeName(M: TLALayerMode): string;
const
  { filtros que usam o tamanho da celula e o angulo }
  LA_CELL_DITHERS = [ldHalftone, ldLines, ldSketchHatch];
  { ordem na tela; os ordinais ficam como estao por causa do .lart }
  LA_DITHER_ORDER: array[0..Ord(High(TLADither))] of TLADither = (ldJarvis, ldStucki,
    ldAtkinson, ldFloyd, ldHalftone, ldGrayscale, ldThreshold, ldSketch, ldSketchHatch, ldLines);

function DitherName(D: TLADither): string;
function DitherHint(D: TLADither): string;
function DitherOrderIndex(D: TLADither): Integer;

implementation

const
  { Paleta de camadas (estilo LightBurn 00..29) }
  PALETTE: array[0..LA_LAYER_COUNT - 1] of array[0..2] of Byte = (
    (0, 0, 0), (0, 0, 255), (255, 0, 0), (0, 200, 0), (208, 208, 0),
    (255, 128, 0), (0, 200, 200), (255, 0, 255), (160, 160, 160), (0, 0, 160),
    (160, 0, 0), (0, 128, 0), (128, 128, 0), (192, 96, 0), (0, 128, 255),
    (160, 0, 160), (96, 96, 96), (125, 135, 185), (187, 119, 132), (142, 6, 59),
    (211, 63, 106), (110, 200, 120), (240, 170, 140), (230, 120, 170), (120, 60, 160),
    (180, 100, 40), (0, 96, 96), (16, 72, 88), (200, 160, 40), (90, 160, 210));

function LAPoint(X, Y: Double): TLAPoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

function LayerColor(I: Integer): TColor;
begin
  I := EnsureRange(I, 0, LA_LAYER_COUNT - 1);
  Result := RGBToColor(PALETTE[I][0], PALETTE[I][1], PALETTE[I][2]);
end;

function LayerModeName(M: TLALayerMode): string;
begin
  case M of
    lmLine:  Result := 'Linha';
    lmFill:  Result := 'Preencher';
  else
    Result := 'Imagem';
  end;
end;

function DitherName(D: TLADither): string;
begin
  case D of
    ldThreshold:   Result := 'Limiar (preto e branco)';
    ldFloyd:       Result := 'Pontilhado Floyd-Steinberg';
    ldJarvis:      Result := 'Pontilhado Jarvis';
    ldStucki:      Result := 'Pontilhado Stucki';
    ldAtkinson:    Result := 'Pontilhado Atkinson';
    ldGrayscale:   Result := 'Tons de cinza (potencia variavel)';
    ldHalftone:    Result := 'Meio-tom / reticula (bolinhas)';
    ldLines:       Result := 'Gravura riscada (linhas)';
    ldSketch:      Result := 'Esboco (so contornos)';
    ldSketchHatch: Result := 'Esboco com hachuras';
  end;
end;

function DitherHint(D: TLADither): string;
begin
  case D of
    ldThreshold:   Result := 'Logotipos, silhuetas, assinaturas e tracos. Nao use em fotos.';
    ldFloyd:       Result := 'Uso geral, pontos bem finos.';
    ldJarvis:      Result := 'Retratos: transicoes suaves em madeira, MDF e couro.';
    ldStucki:      Result := 'Retratos: parecido com o Jarvis, um pouco mais nitido.';
    ldAtkinson:    Result := 'Mais contraste: clareia as luzes e fecha as sombras.';
    ldGrayscale:   Result := 'Varia a potencia. Exige material homogeneo e calibracao.';
    ldHalftone:    Result := 'Visual de jornal. Melhor em gravacoes grandes.';
    ldLines:       Result := 'Linhas mais grossas nas areas escuras.';
    ldSketch:      Result := 'So os contornos da foto. Grava rapido.';
    ldSketchHatch: Result := 'Contornos e riscos nas sombras, como desenho a caneta.';
  end;
end;

function DitherOrderIndex(D: TLADither): Integer;
begin
  Result := High(LA_DITHER_ORDER);
  while (Result > 0) and (LA_DITHER_ORDER[Result] <> D) do Dec(Result);
end;

{ ---------------------------------------------------------------------------- }

constructor TLALayer.Create(AIndex: Integer);
begin
  inherited Create;
  Index := AIndex;
  Mode := lmLine;
  Speed := 0;
  PowerMax := 0;
  PowerMin := 0;
  Passes := 1;
  Interval := 0.1;
  AirAssist := False;
  TabWidth := 0;
  TabSpacing := 40;
  Output := True;
  Show := True;
  Defined := False;
end;

procedure TLALayer.Assign(Src: TLALayer);
begin
  Mode := Src.Mode;
  Speed := Src.Speed;
  PowerMax := Src.PowerMax;
  PowerMin := Src.PowerMin;
  Passes := Src.Passes;
  Interval := Src.Interval;
  AirAssist := Src.AirAssist;
  TabWidth := Src.TabWidth;
  TabSpacing := Src.TabSpacing;
  Output := Src.Output;
  Show := Src.Show;
  Defined := Src.Defined;
end;

function TLALayer.Calibrated: Boolean;
begin
  Result := (Speed > 0) and (PowerMax > 0) and (Passes >= 1) and
    ((Mode = lmLine) or (Interval > 0));
end;

function TLALayer.Caption: string;
begin
  Result := Format('C%.2d', [Index]);
end;

{ ---------------------------------------------------------------------------- }

constructor TLAShape.Create(AKind: TLAShapeKind);
begin
  inherited Create;
  Kind := AKind;
  Sides := 6;
  FontName := 'Arial';
  Dither := ldFloyd;
  W := 20;
  H := 20;
  StarInner := 0.5;
  GearModule := 2;
  GearBore := 5;
  EffectSize := 0.8;
  EffectAngle := 45;
  if AKind = skStar then Sides := 5;
  if AKind = skGear then begin W := 40; H := 40; end;
  if AKind = skPen then StrokeWidth := 2.0;
end;

destructor TLAShape.Destroy;
begin
  InvalidatePreview;
  inherited Destroy;
end;

procedure TLAShape.InvalidatePreview;
begin
  FreeAndNil(Preview);
  PreviewKey := '';
end;

procedure TLAShape.Assign(Src: TLAShape);
var
  I: Integer;
begin
  Kind := Src.Kind;
  Layer := Src.Layer;
  Uid := Src.Uid;
  Name := Src.Name;
  X := Src.X; Y := Src.Y; W := Src.W; H := Src.H;
  Angle := Src.Angle;
  MirrorX := Src.MirrorX; MirrorY := Src.MirrorY;
  Locked := Src.Locked;
  Sides := Src.Sides;
  CornerRadius := Src.CornerRadius;
  StarInner := Src.StarInner;
  GearModule := Src.GearModule; GearBore := Src.GearBore;
  TextSlant := Src.TextSlant; TextArc := Src.TextArc;
  EffectSize := Src.EffectSize; EffectAngle := Src.EffectAngle;
  SetLength(Local, Length(Src.Local));
  for I := 0 to High(Src.Local) do
  begin
    Local[I].Closed := Src.Local[I].Closed;
    Local[I].Pts := Copy(Src.Local[I].Pts);
  end;
  SetLength(LocalWidths, Length(Src.LocalWidths));
  for I := 0 to High(Src.LocalWidths) do
    LocalWidths[I] := Copy(Src.LocalWidths[I]);
  LocalW := Src.LocalW; LocalH := Src.LocalH;
  StrokeWidth := Src.StrokeWidth;
  Text := Src.Text; FontName := Src.FontName;
  Bold := Src.Bold; Italic := Src.Italic;
  ImageFile := Src.ImageFile;
  Dither := Src.Dither;
  Brightness := Src.Brightness; Contrast := Src.Contrast;
  Invert := Src.Invert;
  InvalidatePreview;
end;

function TLAShape.Clone: TLAShape;
begin
  Result := TLAShape.Create(Kind);
  Result.Assign(Self);
end;

function TLAShape.KindName: string;
begin
  case Kind of
    skRect:    Result := 'Retangulo';
    skEllipse: Result := 'Elipse';
    skPolygon: Result := 'Poligono';
    skPath:    Result := 'Vetor';
    skText:    Result := 'Texto';
    skGear:    Result := 'Engrenagem';
    skStar:    Result := 'Estrela';
    skPen:     Result := 'Caneta';
  else
    Result := 'Imagem';
  end;
end;

{ ---------------------------------------------------------------------------- }

constructor TLADocument.Create;
var
  I: Integer;
begin
  inherited Create;
  FShapes := TList.Create;
  for I := 0 to LA_LAYER_COUNT - 1 do
    Layers[I] := TLALayer.Create(I);
  Clear;
end;

destructor TLADocument.Destroy;
var
  I: Integer;
begin
  Clear;
  FShapes.Free;
  for I := 0 to LA_LAYER_COUNT - 1 do
    Layers[I].Free;
  inherited Destroy;
end;

procedure TLADocument.Clear;
var
  I: Integer;
  Fresh: TLALayer;
begin
  for I := FShapes.Count - 1 downto 0 do
    TObject(FShapes[I]).Free;
  FShapes.Clear;
  for I := 0 to LA_LAYER_COUNT - 1 do
  begin
    Fresh := TLALayer.Create(I);
    Layers[I].Assign(Fresh);
    Fresh.Free;
  end;
  SetLength(LayerOrder, 0);
  Name := 'Nova arte';
  FileName := '';
  BedW := 400;
  BedH := 400;
  StartFrom := sfAbsolute;
  JobOrigin := 6;
  UserOriginX := 0;
  UserOriginY := 0;
  SMax := 1000;
  UseM3 := False;
  RapidSpeed := 6000;
  Optimize := True;
  LaserW := 0; LaserSpot := 0.1; LaserMaxFeed := 6000; MaterialThickness := 3;
  LaserSource := 0; MaterialIndex := 0;
end;

function TLADocument.GetLayer(I: Integer): TLALayer;
begin
  Result := Layers[EnsureRange(I, 0, LA_LAYER_COUNT - 1)];
end;

function TLADocument.Count: Integer;
begin
  Result := FShapes.Count;
end;

function TLADocument.Shape(I: Integer): TLAShape;
begin
  Result := TLAShape(FShapes[I]);
end;

function TLADocument.Add(S: TLAShape): TLAShape;
begin
  FShapes.Add(S);
  EnsureLayerInOrder(S.Layer);
  Result := S;
end;

procedure TLADocument.Insert(Index: Integer; S: TLAShape);
begin
  FShapes.Insert(EnsureRange(Index, 0, FShapes.Count), S);
  EnsureLayerInOrder(S.Layer);
end;

procedure TLADocument.Remove(S: TLAShape);
begin
  FShapes.Remove(S);
  S.Free;
end;

function TLADocument.IndexOf(S: TLAShape): Integer;
begin
  Result := FShapes.IndexOf(S);
end;

procedure TLADocument.MoveShape(S: TLAShape; NewIndex: Integer);
var
  I: Integer;
begin
  I := FShapes.IndexOf(S);
  if I < 0 then Exit;
  FShapes.Move(I, EnsureRange(NewIndex, 0, FShapes.Count - 1));
end;

function TLADocument.LayerUsed(L: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to FShapes.Count - 1 do
    if TLAShape(FShapes[I]).Layer = L then
      Exit(True);
  Result := False;
end;

procedure TLADocument.EnsureLayerInOrder(L: Integer);
var
  I: Integer;
begin
  for I := 0 to High(LayerOrder) do
    if LayerOrder[I] = L then
      Exit;
  SetLength(LayerOrder, Length(LayerOrder) + 1);
  LayerOrder[High(LayerOrder)] := L;
end;

{ Remove da ordem as camadas sem objetos (exceto as criadas pelo usuario)
  e acrescenta as que faltam }
procedure TLADocument.SyncLayerOrder;
var
  I, N: Integer;
  Keep: array of Integer;
begin
  SetLength(Keep, 0);
  for I := 0 to High(LayerOrder) do
    if LayerUsed(LayerOrder[I]) or Layers[LayerOrder[I]].Defined then
    begin
      N := Length(Keep);
      SetLength(Keep, N + 1);
      Keep[N] := LayerOrder[I];
    end;
  LayerOrder := Keep;
  for I := 0 to FShapes.Count - 1 do
    EnsureLayerInOrder(TLAShape(FShapes[I]).Layer);
  for I := 0 to LA_LAYER_COUNT - 1 do
    if Layers[I].Defined then EnsureLayerInOrder(I);
end;

procedure TLADocument.MoveLayer(L, Delta: Integer);
var
  I, J, T: Integer;
begin
  for I := 0 to High(LayerOrder) do
    if LayerOrder[I] = L then
    begin
      J := I + Delta;
      if (J < 0) or (J > High(LayerOrder)) then Exit;
      T := LayerOrder[I];
      LayerOrder[I] := LayerOrder[J];
      LayerOrder[J] := T;
      Exit;
    end;
end;

{ ---------------------------------------------------------------------------- }
{ JSON                                                                         }

function PathsToJSON(const P: TLAPaths): TJSONArray;
var
  I, J: Integer;
  O: TJSONObject;
  A: TJSONArray;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(P) do
  begin
    O := TJSONObject.Create;
    O.Add('closed', P[I].Closed);
    A := TJSONArray.Create;
    for J := 0 to High(P[I].Pts) do
    begin
      A.Add(RoundTo(P[I].Pts[J].X, -4));
      A.Add(RoundTo(P[I].Pts[J].Y, -4));
    end;
    O.Add('pts', A);
    Result.Add(O);
  end;
end;

function PathsFromJSON(A: TJSONArray): TLAPaths;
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

function WidthsToJSON(const W: TLAWidths): TJSONArray;
var
  I, J: Integer;
  Row: TJSONArray;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(W) do
  begin
    Row := TJSONArray.Create;
    for J := 0 to High(W[I]) do
      Row.Add(W[I][J]);
    Result.Add(Row);
  end;
end;

function WidthsFromJSON(A: TJSONArray): TLAWidths;
var
  I, J: Integer;
  Row: TJSONArray;
begin
  SetLength(Result, 0);
  if A = nil then Exit;
  SetLength(Result, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if not (A.Items[I] is TJSONArray) then Continue;
    Row := A.Arrays[I];
    SetLength(Result[I], Row.Count);
    for J := 0 to Row.Count - 1 do
      Result[I][J] := Max(0.0, Row.Floats[J]);
  end;
end;

function TLADocument.ToJSON: string;
var
  Root, O: TJSONObject;
  A: TJSONArray;
  I: Integer;
  S: TLAShape;
  L: TLALayer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('format', 'laserart');
    Root.Add('version', 1);
    Root.Add('name', Name);
    Root.Add('bed_w', BedW);
    Root.Add('bed_h', BedH);
    Root.Add('start_from', Ord(StartFrom));
    Root.Add('job_origin', JobOrigin);
    Root.Add('user_origin_x', UserOriginX);
    Root.Add('user_origin_y', UserOriginY);
    Root.Add('s_max', SMax);
    Root.Add('use_m3', UseM3);
    Root.Add('rapid_speed', RapidSpeed);
    Root.Add('optimize', Optimize);
    Root.Add('laser_w', LaserW);
    Root.Add('laser_spot', LaserSpot);
    Root.Add('laser_max_feed', LaserMaxFeed);
    Root.Add('laser_source', LaserSource);
    Root.Add('material', MaterialIndex);
    Root.Add('material_thickness', MaterialThickness);

    A := TJSONArray.Create;
    for I := 0 to High(LayerOrder) do
      A.Add(LayerOrder[I]);
    Root.Add('layer_order', A);

    A := TJSONArray.Create;
    for I := 0 to LA_LAYER_COUNT - 1 do
    begin
      L := Layers[I];
      O := TJSONObject.Create;
      O.Add('index', I);
      O.Add('mode', Ord(L.Mode));
      O.Add('speed', L.Speed);
      O.Add('power_max', L.PowerMax);
      O.Add('power_min', L.PowerMin);
      O.Add('passes', L.Passes);
      O.Add('interval', L.Interval);
      O.Add('air', L.AirAssist);
      O.Add('tab_width', L.TabWidth);
      O.Add('tab_spacing', L.TabSpacing);
      O.Add('output', L.Output);
      O.Add('show', L.Show);
      if L.Defined then O.Add('defined', True);
      A.Add(O);
    end;
    Root.Add('layers', A);

    A := TJSONArray.Create;
    for I := 0 to Count - 1 do
    begin
      S := Shape(I);
      O := TJSONObject.Create;
      O.Add('kind', Ord(S.Kind));
      O.Add('layer', S.Layer);
      O.Add('name', S.Name);
      O.Add('x', S.X); O.Add('y', S.Y); O.Add('w', S.W); O.Add('h', S.H);
      O.Add('angle', S.Angle);
      O.Add('mirror_x', S.MirrorX); O.Add('mirror_y', S.MirrorY);
      O.Add('locked', S.Locked);
      O.Add('sides', S.Sides);
      O.Add('corner', S.CornerRadius);
      if S.StrokeWidth > 0 then O.Add('stroke_width', S.StrokeWidth);
      if S.Uid > 0 then O.Add('uid', S.Uid);
      if S.Kind = skStar then O.Add('star_inner', S.StarInner);
      if S.Kind = skGear then
      begin
        O.Add('gear_module', S.GearModule); O.Add('gear_bore', S.GearBore);
      end;
      if Length(S.Local) > 0 then
      begin
        O.Add('local', PathsToJSON(S.Local));
        O.Add('local_w', S.LocalW);
        O.Add('local_h', S.LocalH);
      end;
      if Length(S.LocalWidths) > 0 then
        O.Add('local_widths', WidthsToJSON(S.LocalWidths));
      if S.Kind = skText then
      begin
        O.Add('text', S.Text); O.Add('font', S.FontName);
        O.Add('bold', S.Bold); O.Add('italic', S.Italic);
        O.Add('slant', S.TextSlant); O.Add('arc', S.TextArc);
      end;
      if S.Kind = skImage then
      begin
        O.Add('image', S.ImageFile);
        O.Add('dither', Ord(S.Dither));
        O.Add('brightness', S.Brightness);
        O.Add('contrast', S.Contrast);
        O.Add('invert', S.Invert);
        O.Add('effect_size', S.EffectSize); O.Add('effect_angle', S.EffectAngle);
      end;
      A.Add(O);
    end;
    Root.Add('shapes', A);
    Result := Root.FormatJSON;
  finally
    Root.Free;
  end;
end;

procedure TLADocument.FromJSON(const S: string);
var
  D: TJSONData;
  Root, O: TJSONObject;
  A: TJSONArray;
  I, Idx: Integer;
  Sh: TLAShape;
  L: TLALayer;
begin
  D := GetJSON(S);
  try
    if not (D is TJSONObject) then
      raise Exception.Create('Arquivo LaserArt invalido');
    Root := TJSONObject(D);
    if Root.Get('format', '') <> 'laserart' then
      raise Exception.Create('Arquivo nao e um documento LaserArt');
    Clear;
    Name := Root.Get('name', 'Nova arte');
    BedW := Root.Get('bed_w', 400.0);
    BedH := Root.Get('bed_h', 400.0);
    StartFrom := TLAStartFrom(EnsureRange(Root.Get('start_from', 0), 0, Ord(High(TLAStartFrom))));
    JobOrigin := EnsureRange(Root.Get('job_origin', 6), 0, 8);
    UserOriginX := Root.Get('user_origin_x', 0.0);
    UserOriginY := Root.Get('user_origin_y', 0.0);
    SMax := Root.Get('s_max', 1000.0);
    UseM3 := Root.Get('use_m3', False);
    RapidSpeed := Root.Get('rapid_speed', 6000.0);
    Optimize := Root.Get('optimize', True);
    LaserW := Max(0, Root.Get('laser_w', 0.0));
    LaserSpot := Root.Get('laser_spot', 0.1); if not (LaserSpot > 0) then LaserSpot := 0.1;
    LaserMaxFeed := Root.Get('laser_max_feed', 6000.0); if not (LaserMaxFeed >= 60) then LaserMaxFeed := 6000;
    LaserSource := EnsureRange(Root.Get('laser_source', 0), 0, 2);
    MaterialIndex := Max(0, Root.Get('material', 0));
    MaterialThickness := Root.Get('material_thickness', 3.0); if not (MaterialThickness > 0) then MaterialThickness := 3;

    A := Root.Get('layers', TJSONArray(nil));
    if A <> nil then
      for I := 0 to A.Count - 1 do
      begin
        O := A.Objects[I];
        Idx := O.Get('index', -1);
        if (Idx < 0) or (Idx >= LA_LAYER_COUNT) then Continue;
        L := Layers[Idx];
        L.Mode := TLALayerMode(EnsureRange(O.Get('mode', 0), 0, Ord(High(TLALayerMode))));
        L.Speed := O.Get('speed', 0.0);
        L.PowerMax := O.Get('power_max', 0.0);
        L.PowerMin := O.Get('power_min', 0.0);
        L.Passes := Max(1, O.Get('passes', 1));
        L.Interval := O.Get('interval', 0.1);
        L.AirAssist := O.Get('air', False);
        L.TabWidth := Max(0, O.Get('tab_width', 0.0));
        L.TabSpacing := O.Get('tab_spacing', 40.0);
        if not (L.TabSpacing > 0) then L.TabSpacing := 40;
        L.Output := O.Get('output', True);
        L.Show := O.Get('show', True);
        L.Defined := O.Get('defined', False);
      end;

    A := Root.Get('shapes', TJSONArray(nil));
    if A <> nil then
      for I := 0 to A.Count - 1 do
      begin
        O := A.Objects[I];
        Sh := TLAShape.Create(TLAShapeKind(EnsureRange(O.Get('kind', 0), 0, Ord(High(TLAShapeKind)))));
        Sh.Layer := EnsureRange(O.Get('layer', 0), 0, LA_LAYER_COUNT - 1);
        Sh.Name := O.Get('name', '');
        Sh.X := O.Get('x', 0.0); Sh.Y := O.Get('y', 0.0);
        Sh.W := O.Get('w', 10.0); Sh.H := O.Get('h', 10.0);
        Sh.Angle := O.Get('angle', 0.0);
        Sh.MirrorX := O.Get('mirror_x', False); Sh.MirrorY := O.Get('mirror_y', False);
        Sh.Locked := O.Get('locked', False);
        Sh.Sides := O.Get('sides', 6);
        Sh.CornerRadius := O.Get('corner', 0.0);
        Sh.StrokeWidth := Max(0.0, O.Get('stroke_width', 0.0));
        Sh.Uid := Max(0, O.Get('uid', 0));
        Sh.StarInner := EnsureRange(O.Get('star_inner', 0.5), 0.05, 0.95);
        Sh.GearModule := O.Get('gear_module', 2.0);
        if not (Sh.GearModule > 0) then Sh.GearModule := 2;
        Sh.GearBore := Max(0, O.Get('gear_bore', 0.0));
        Sh.Local := PathsFromJSON(O.Get('local', TJSONArray(nil)));
        Sh.LocalWidths := WidthsFromJSON(O.Get('local_widths', TJSONArray(nil)));
        Sh.LocalW := O.Get('local_w', 0.0);
        Sh.LocalH := O.Get('local_h', 0.0);
        Sh.Text := O.Get('text', '');
        Sh.FontName := O.Get('font', 'Arial');
        Sh.Bold := O.Get('bold', False);
        Sh.Italic := O.Get('italic', False);
        Sh.TextSlant := EnsureRange(O.Get('slant', 0.0), -60, 60);
        Sh.TextArc := EnsureRange(O.Get('arc', 0.0), -340, 340);
        Sh.ImageFile := O.Get('image', '');
        Sh.Dither := TLADither(EnsureRange(O.Get('dither', 1), 0, Ord(High(TLADither))));
        Sh.Brightness := O.Get('brightness', 0);
        Sh.Contrast := O.Get('contrast', 0);
        Sh.Invert := O.Get('invert', False);
        Sh.EffectSize := O.Get('effect_size', 0.8);
        if not (Sh.EffectSize > 0) then Sh.EffectSize := 0.8;
        Sh.EffectAngle := O.Get('effect_angle', 45.0);
        FShapes.Add(Sh);
      end;

    SetLength(LayerOrder, 0);
    A := Root.Get('layer_order', TJSONArray(nil));
    if A <> nil then
      for I := 0 to A.Count - 1 do
        EnsureLayerInOrder(EnsureRange(A.Integers[I], 0, LA_LAYER_COUNT - 1));
    SyncLayerOrder;
  finally
    D.Free;
  end;
end;

procedure TLADocument.SaveToFile(const FN: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Text := ToJSON;
    SL.SaveToFile(FN);
    FileName := FN;
  finally
    SL.Free;
  end;
end;

procedure TLADocument.LoadFromFile(const FN: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(FN);
    FromJSON(SL.Text);
    FileName := FN;
  finally
    SL.Free;
  end;
end;

end.
