unit multicad_sketchtools;

{ MultiCAD - ferramentas do modo esboco (ARCHITECTURE 3A / TAREFA fase 3C).
  Sem LCL: recebe pontos ja no referencial do esboco (mm) e cria entidades,
  relacoes automaticas e cotas, como no SolidWorks:

  - Linha: clique-clique em cadeia (o fim vira o inicio da proxima);
    Esc/duplo clique encerra. Perto de horizontal/vertical (3 graus) a linha
    trava e ganha a relacao Horizontal/Vertical.
  - Retangulo de canto, circulo pelo centro, arco por 3 pontos
    (inicio, fim, ponto no arco), linha de centro, ponto.
  - Captura (snap) de pontos existentes e da origem dentro de PickTol, e de
    pontos sobre linhas/curvas; vira relacao Coincidente.
  - Cota inteligente: linha = comprimento; circulo = diametro; arco = raio;
    duas linhas = angulo (ou distancia se paralelas); ponto+ponto ou
    ponto+linha = distancia.
  - Relacoes pela selecao (AddRelation) e apagar selecao. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, multicad_types, multicad_sketch, multicad_solver,
  multicad_document, multicad_sketchpattern, multicad_sketchtrim, multicad_sketchpen;

type
  TCadSketchToolKind = (tkSelect, tkLine, tkRectangle, tkCircle, tkArc3P,
    tkCenterline, tkPoint, tkDimension, tkArcCenter, tkArcTangent, tkTrim,
    tkChamfer, tkFillet, tkPolygon, tkSlot, tkExtend, tkEllipse, tkSpline, tkPen);

  { Ponto capturado: Ent > 0 e Pt > 0 = ponto de entidade; Ent = origem;
    Ent > 0 e Pt = 0 = sobre a curva/linha; Ent > 0 e Pt = -1 = ponto medio
    da linha; Ent = 0 = livre. GuideX/GuideY: alinhado (linha de inferencia)
    com o ponto GX/GY na vertical/horizontal. OnGrid: preso na grade. }
  TCadSnap = record
    P: TCadVec2;
    Ent, Pt: Integer;
    GuideX, GuideY, OnGrid: Boolean;
    GX, GY: TCadVec2;
  end;

  TCadDimGeomKind = (dgLinear, dgRadius, dgDiameter, dgAngle);

  { Desenho de uma cota no esboco (mm): linhas de chamada A->DA e B->DB,
    linha de cota DA-DB com setas, texto em T. Angular: arco de centro C,
    raio R, de Ang0 a Ang1 (rad, anti-horario). Radial/diametral: linha
    DA-DB passando pelo centro C. }
  TCadDimGeom = record
    Kind: TCadDimGeomKind;
    A, B, DA, DB, T, C, Base: TCadVec2;
    R, Ang0, Ang1: Double;
    Text: string;
  end;

  TCadReferencePoint = record
    Ref: string;
    P: TCadVec2;
  end;
  TCadReferencePoints = array of TCadReferencePoint;

  TCadPickItem = record
    Ent, Pt: Integer;   { Pt = 0: a entidade inteira }
  end;

  TCadAskValueEvent = function(Sender: TObject; const ACaption: string;
    var AText: string): Boolean of object;
  { Valor da cota recem-colocada. RefOnly = so marcar a medida (cota de
    referencia, nao muda o desenho). }
  TCadAskDimEvent = function(Sender: TObject; const ACaption: string;
    var AText: string; var RefOnly: Boolean): Boolean of object;

  TCadSketchSession = class
  private
    FDoc: TCadDocument;
    FSketch: TCadSketch;
    FTool: TCadSketchToolKind;
    FClicks: array of TCadSnap;
    FChainEnt: Integer;      { linha anterior da cadeia }
    FDimFirst: TCadPickItem;
    FHasDimFirst: Boolean;
    FOnAskValue: TCadAskValueEvent;
    FOnAskDim: TCadAskDimEvent;
    FPlaceId: Integer;        { cota sendo colocada (segue o mouse) }
    FPairDone: Boolean;
    FReferences: TCadReferencePoints;
    function LocalDimensionItem(const Item: TCadPickItem): TCadPickItem;
    procedure UpdateDimensionDirection(const P: TCadVec2);
    procedure FinishDimension(const P: TCadVec2);
    procedure MarkNewConstruction(AFrom: Integer);
    procedure SetTool(AValue: TCadSketchToolKind);
    procedure Bind(AEnt, APt: Integer; const S: TCadSnap);
    function CreateLine(const A, B: TCadSnap; AConstr, ACenter: Boolean): Integer;
    function Infer(const A: TCadSnap; var B: TCadSnap): TConstraintKind;
    function MakeDimension(const A: TCadPickItem; const B: TCadPickItem; HasB: Boolean): Integer;
    function FindCorner(const P: TCadVec2; out L1, P1, L2, P2: Integer): Boolean;
    function StartTangent(const S: TCadSnap; out T: TCadVec2): Boolean;
    procedure AddLinkedDim(AKind: TConstraintKind; AEnt, APt, BEnt, BPt: Integer;
      AValue: Double; const AText: string);
  public
    PickTol: Double;           { mm (o editor converte de pixels) }
    ConstructionMode: Boolean; { desenhar linhas de apoio (construcao, tracejadas) }
    GridStep: Double;          { passo da grade em mm (0 = sem grade) }
    GridSnap: Boolean;         { capturar na grade }
    FilletRadius: Double;      { ultimo raio de filete (mm) }
    ChamferD1, ChamferD2: Double; { ultimas distancias de chanfro (mm) }
    PolygonSides: Integer;     { lados do ultimo poligono }
    OffsetDistance: Double;    { ultima distancia de "Deslocar entidades" (mm) }
    Cursor: TCadSnap;
    CursorInfer: Integer;      { 0 nada, 1 horizontal, 2 vertical }
    Selection: array of TCadPickItem;
    LastSolve: TSketchSolveResult;
    LastMessage: string;
    constructor Create(ADoc: TCadDocument; ASketch: TCadSketch);
    property Sketch: TCadSketch read FSketch;
    procedure SetReferencePoints(const Points: TCadReferencePoints);
    property Tool: TCadSketchToolKind read FTool write SetTool;
    property OnAskValue: TCadAskValueEvent read FOnAskValue write FOnAskValue;
    property OnAskDim: TCadAskDimEvent read FOnAskDim write FOnAskDim;
    { Cota em colocacao (Id da restricao; 0 = nenhuma). }
    property PlacingDim: Integer read FPlaceId;
    { Linha normal / linha de apoio nas entidades selecionadas. }
    function SetSelectionConstruction(AValue: Boolean): Boolean;
    { Estado de construcao da selecao: 0 nenhuma entidade, 1 normal, 2 apoio, 3 misto. }
    function SelectionConstructionState: Integer;
    { Descricao da selecao ("Linha: 80 mm, 0°"). }
    function SelectionText: string;
    { Pontos ja clicados da ferramenta atual (para o elastico). }
    function ClickCount: Integer;
    function ClickAt(I: Integer): TCadSnap;
    function Snap(const P: TCadVec2; AllowCurve: Boolean = True): TCadSnap;
    { Entidade (ou ponto) mais proxima dentro de PickTol. }
    function Hit(const P: TCadVec2; out Item: TCadPickItem): Boolean;
    function DistToEntity(const E: TSketchEntity; const P: TCadVec2): Double;
    procedure MouseMove(const P: TCadVec2);
    { Clique da ferramenta. Ctrl soma a selecao (ferramenta Selecionar).
      Devolve True se o esboco mudou. }
    function Click(const P: TCadVec2; AAdd: Boolean = False): Boolean;
    { Esc / duplo clique: encerra a cadeia ou volta para Selecionar. }
    procedure Cancel;
    procedure ClearSelection;
    function IsSelected(AEnt, APt: Integer): Boolean;
    { Relacao com a selecao atual. Devolve False e LastMessage se nao cabe. }
    function AddRelation(K: TConstraintKind): Boolean;
    { Apaga as entidades selecionadas. }
    function DeleteSelection: Boolean;
    function ApplyPattern(const Settings: TCadSketchPatternSettings): Boolean;
    { Cria a cota entre itens (usado pela ferramenta e pelos testes). }
    function AddSmartDimension(const A: TCadPickItem; const B: TCadPickItem;
      HasB: Boolean; const AValueText: string): Integer;
    procedure Solve;
    { Posicao (no esboco) onde mostrar o texto da cota de indice I. }
    function DimAnchor(AIndex: Integer; out P: TCadVec2): Boolean;
    { Linhas, setas e texto ("80 mm", "Ø8 mm", "R5 mm", "45°") da cota I. }
    function DimGeometry(AIndex: Integer; out G: TCadDimGeom): Boolean;
    { Arrastar o texto da cota para P (posicao gravada no esboco). }
    procedure MoveDimText(AIndex: Integer; const P: TCadVec2);
    { Digitar a medida durante o desenho (linha: comprimento [< angulo];
      retangulo: largura x altura; circulo: diametro). }
    function CanType: Boolean;
    function TypeHint: string;
    function ApplyTyped(const AText: string): Boolean;
    { Liga/desliga "construcao" nas entidades selecionadas. }
    function ToggleConstruction: Boolean;
    { Previa e corte do trecho de reta sob o cursor, entre intersecoes. }
    function TrimPreview(const P: TCadVec2; out Segment: TSketchEntity): Boolean;
    function TrimAt(const P: TCadVec2): Boolean;
    { Filete / chanfro no canto entre duas linhas perto de P. }
    function FilletCorner(const P: TCadVec2; R: Double): Boolean;
    { Canto da selecao (duas linhas que se encontram, ou o ponto do canto). }
    function CornerFromSelection(out P: TCadVec2): Boolean;
    { Previa do filete no canto perto de P (nao muda o esboco). }
    function FilletPreview(const P: TCadVec2; R: Double; out Arc: TSketchEntity): Boolean;
    function ChamferCorner(const P: TCadVec2; D1, D2: Double): Boolean;
    { Arco tangente: de S (fim de linha/arco) ate E. }
    function TangentArc(const S: TCadSnap; const E: TCadVec2; out Arc: TSketchEntity): Boolean;
    { Poligono regular: centro C, vertice V, N lados (circulo de construcao). }
    function PolygonAt(const C, V: TCadSnap; N: Integer): Integer;
    { Rasgo reto: centros A-B, largura pela distancia de W ao eixo. }
    function SlotAt(const A, B: TCadSnap; const W: TCadVec2): Integer;
    { Elipse: centro C, fim do eixo maior M, ponto W define o semieixo menor.
      Gravada como contorno fechado de CAD_ELLIPSE_SEGMENTS retas. }
    function EllipseAt(const C, M: TCadSnap; const W: TCadVec2): Integer;
    { Spline pelos pontos (Catmull-Rom centripeta), gravada como cadeia de
      retas; fechada quando o ultimo ponto cai no primeiro. }
    function SplineThrough(const Pts: array of TCadSnap): Integer;
    { Caneta: um traco a mao livre vira linhas, arcos ou circulo, ligados entre
      si e as pontas que ja existem. Devolve quantas figuras fez. }
    function PenStroke(const APoints: array of TCadVec2): Integer;
    { Estender: prolonga a ponta da reta perto de P ate a proxima entidade. }
    function ExtendAt(const P: TCadVec2): Boolean;
    function ExtendPreview(const P: TCadVec2; out Line: TSketchEntity): Boolean;
    { Deslocar entidades: copia a selecao a D mm (positivo = esquerda das
      retas / fora dos circulos), unindo cantos de retas encadeadas. }
    function OffsetSelection(D: Double): Boolean;
    { Espelhar entidades: espelha a selecao na linha de centro (ou na ultima
      reta) selecionada, com relacoes de simetria. }
    function MirrorSelection: Boolean;
    { Converter entidades: copia para este esboco as entidades selecionadas
      de outro esboco do mesmo plano (todas, se nada estiver selecionado). }
    function ConvertFrom(ASource: TCadSketch; AOnlyIds: array of Integer): Integer;
  end;

function CadDimText(const C: TSketchConstraint): string;

const
  CAD_TOOL_NAMES: array[TCadSketchToolKind] of string = ('Selecionar', 'Linha',
    'Retângulo de canto', 'Círculo', 'Arco de 3 pontos', 'Linha de centro',
    'Ponto', 'Cota inteligente', 'Arco pelo centro', 'Arco tangente',
    'Aparar (Trim)', 'Chanfro de esboço', 'Filete de esboço', 'Polígono',
    'Rasgo', 'Estender', 'Elipse', 'Spline', 'Caneta');

  { segmentos de reta usados para a elipse (inteira) e por trecho da spline }
  CAD_ELLIPSE_SEGMENTS = 64;
  CAD_SPLINE_SUBDIV = 12;

function PickItem(AEnt, APt: Integer): TCadPickItem;

implementation

const
  INFER_TOL = 3.0;  { graus }

function PickItem(AEnt, APt: Integer): TCadPickItem;
begin
  Result.Ent := AEnt;
  Result.Pt := APt;
end;

function TCadSketchSession.ApplyPattern(const Settings: TCadSketchPatternSettings): Boolean;
var Seeds: TCadIdArray; I: Integer;
begin
  SetLength(Seeds,Length(Selection));
  for I:=0 to High(Selection) do Seeds[I]:=Selection[I].Ent;
  Result:=CadSketchPattern(FSketch,Seeds,Settings,LastMessage)>0;
  if Result then begin Tool:=tkSelect;ClearSelection;Solve;end;
end;

procedure TCadSketchSession.SetReferencePoints(const Points: TCadReferencePoints);
begin FReferences:=Copy(Points);end;

function TCadSketchSession.LocalDimensionItem(const Item: TCadPickItem): TCadPickItem;
var I:Integer;
begin
  Result:=Item;
  if Item.Ent>=CAD_SKETCH_ORIGIN then Exit;
  I:=-Item.Ent-2;
  if (I<0) or (I>=Length(FReferences)) then begin Result:=PickItem(0,0);Exit;end;
  Result:=PickItem(FSketch.AddReferencePoint(FReferences[I].Ref,FReferences[I].P),1);
end;

function Dist2(const A, B: TCadVec2): Double;
begin
  Result := Sqrt(Sqr(A.X - B.X) + Sqr(A.Y - B.Y));
end;

function SegDist(const P, A, B: TCadVec2; out Q: TCadVec2): Double;
var
  DX, DY, L2, T: Double;
begin
  DX := B.X - A.X;
  DY := B.Y - A.Y;
  L2 := DX * DX + DY * DY;
  if L2 < 1E-18 then
    T := 0
  else
    T := EnsureRange(((P.X - A.X) * DX + (P.Y - A.Y) * DY) / L2, 0, 1);
  Q := V2(A.X + DX * T, A.Y + DY * T);
  Result := Dist2(P, Q);
end;

function AngleIn(A0, A1, A: Double): Boolean;
var
  S, T: Double;
begin
  S := A1 - A0;
  while S <= 0 do
    S := S + 2 * Pi;
  T := A - A0;
  while T < 0 do
    T := T + 2 * Pi;
  while T >= 2 * Pi do
    T := T - 2 * Pi;
  Result := T <= S + 1E-9;
end;

{ ---------- sessao ---------- }

constructor TCadSketchSession.Create(ADoc: TCadDocument; ASketch: TCadSketch);
begin
  PolygonSides := 6;
  OffsetDistance := 2;
  inherited Create;
  FDoc := ADoc;
  FSketch := ASketch;
  PickTol := 1;
  FTool := tkSelect;
  FilletRadius := 5;
  ChamferD1 := 2;
  ChamferD2 := 2;
  Solve;
end;

procedure TCadSketchSession.SetTool(AValue: TCadSketchToolKind);
begin
  if (FTool = tkSpline) and (Length(FClicks) >= 2) then
    SplineThrough(FClicks);
  Cancel;
  FTool := AValue;
  if AValue <> tkSelect then
    ClearSelection;
end;

function TCadSketchSession.ClickCount: Integer;
begin
  Result := Length(FClicks);
end;

function TCadSketchSession.ClickAt(I: Integer): TCadSnap;
begin
  Result := FClicks[I];
end;

procedure TCadSketchSession.Solve;
begin
  LastSolve := FDoc.SolveSketch(FSketch);
end;

function TCadSketchSession.DistToEntity(const E: TSketchEntity; const P: TCadVec2): Double;
var
  Q: TCadVec2;
  D, A: Double;
begin
  case E.Kind of
    seLine:
      Result := SegDist(P, E.P1, E.P2, Q);
    sePoint:
      Result := Dist2(P, E.P1);
    seCircle:
      Result := Abs(Dist2(P, E.P1) - E.Radius);
    seArc:
      begin
        D := Dist2(P, E.P1);
        A := ArcTan2(P.Y - E.P1.Y, P.X - E.P1.X);
        if AngleIn(ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X),
          ArcTan2(E.P3.Y - E.P1.Y, E.P3.X - E.P1.X), A) then
          Result := Abs(D - E.Radius)
        else
          Result := Min(Dist2(P, E.P2), Dist2(P, E.P3));
      end;
  else
    Result := 1E300;
  end;
end;

function TCadSketchSession.Snap(const P: TCadVec2; AllowCurve: Boolean): TCadSnap;
var
  I, K, NP: Integer;
  E: TSketchEntity;
  Best, D, BX, BY: Double;
  Q, BestQ: TCadVec2;
  BestEnt: Integer;
  Pts: array of TCadVec2;
  Drawing: Boolean;

  procedure AddPt(const APt: TCadVec2);
  begin
    SetLength(Pts, Length(Pts) + 1);
    Pts[High(Pts)] := APt;
  end;

begin
  Result := Default(TCadSnap);
  Result.P := P;
  Best := PickTol;
  Drawing := AllowCurve and not (FTool in [tkSelect, tkDimension, tkTrim, tkChamfer, tkFillet, tkExtend]);
  SetLength(Pts, 0);
  { origem }
  AddPt(V2(0, 0));
  D := Dist2(P, V2(0, 0));
  if D <= Best then
  begin
    Best := D;
    Result.P := V2(0, 0);
    Result.Ent := CAD_SKETCH_ORIGIN;
    Result.Pt := 1;
  end;
  { pontos das entidades e pontos medios das linhas }
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    E := FSketch.Entity(I);
    case E.Kind of
      seLine: NP := 2;
      seArc: NP := 3;
      sePoint, seCircle: NP := 1;
    else
      NP := 0;
    end;
    for K := 1 to NP do
    begin
      case K of
        1: Q := E.P1;
        2: Q := E.P2;
      else
        Q := E.P3;
      end;
      AddPt(Q);
      D := Dist2(P, Q);
      if D < Best then
      begin
        Best := D;
        Result.P := Q;
        Result.Ent := E.Id;
        Result.Pt := K;
      end;
    end;
    if Drawing and (E.Kind = seLine) then
    begin
      Q := V2((E.P1.X + E.P2.X) / 2, (E.P1.Y + E.P2.Y) / 2);
      D := Dist2(P, Q);
      if D < Best * 0.8 then
      begin
        Best := D;
        Result.P := Q;
        Result.Ent := E.Id;
        Result.Pt := -1;
      end;
    end;
  end;
  { o ponto ja clicado tambem guia o alinhamento }
  for I := 0 to High(FClicks) do
    AddPt(FClicks[I].P);
  if (Result.Ent <> 0) or not AllowCurve then
    Exit;
  { sobre linha ou curva }
  Best := PickTol;
  BestEnt := 0;
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    E := FSketch.Entity(I);
    if not (E.Kind in [seLine, seCircle, seArc]) then
      Continue;
    D := DistToEntity(E, P);
    if D < Best * 0.6 then
    begin
      Best := D;
      BestEnt := E.Id;
      if E.Kind = seLine then
        SegDist(P, E.P1, E.P2, BestQ)
      else
      begin
        D := Max(Dist2(P, E.P1), 1E-12);
        BestQ := V2(E.P1.X + (P.X - E.P1.X) * E.Radius / D, E.P1.Y + (P.Y - E.P1.Y) * E.Radius / D);
      end;
    end;
  end;
  if BestEnt <> 0 then
  begin
    Result.P := BestQ;
    Result.Ent := BestEnt;
    Result.Pt := 0;
    Exit;
  end;
  { linhas de inferencia: alinhado na vertical/horizontal com pontos }
  if Drawing then
  begin
    BX := PickTol * 0.8;
    BY := PickTol * 0.8;
    for I := 0 to High(Pts) do
    begin
      if (Abs(P.X - Pts[I].X) < BX) and (Abs(P.Y - Pts[I].Y) > PickTol) then
      begin
        BX := Abs(P.X - Pts[I].X);
        Result.GuideX := True;
        Result.GX := Pts[I];
      end;
      if (Abs(P.Y - Pts[I].Y) < BY) and (Abs(P.X - Pts[I].X) > PickTol) then
      begin
        BY := Abs(P.Y - Pts[I].Y);
        Result.GuideY := True;
        Result.GY := Pts[I];
      end;
    end;
    if Result.GuideX then
      Result.P.X := Result.GX.X;
    if Result.GuideY then
      Result.P.Y := Result.GY.Y;
  end;
  { grade }
  if Drawing and GridSnap and (GridStep > 0) then
  begin
    if not Result.GuideX then
      Result.P.X := Round(P.X / GridStep) * GridStep;
    if not Result.GuideY then
      Result.P.Y := Round(P.Y / GridStep) * GridStep;
    Result.OnGrid := True;
  end;
end;

function TCadSketchSession.Hit(const P: TCadVec2; out Item: TCadPickItem): Boolean;
var
  S: TCadSnap;
  I: Integer;
  Best, D: Double;
begin
  Item := PickItem(0, 0);
  S := Snap(P, False);
  if (S.Ent <> 0) and (Dist2(S.P, P) <= PickTol * 0.7) then
  begin
    Item := PickItem(S.Ent, S.Pt);
    if (FTool=tkDimension) and (Item.Pt<0) then Item.Pt:=0;
    Exit(True);
  end;
  Best := PickTol;
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    D := DistToEntity(FSketch.Entity(I), P);
    if D < Best then
    begin
      Best := D;
      Item := PickItem(FSketch.Entity(I).Id, 0);
    end;
  end;
  if (Item.Ent=0) and (FTool=tkDimension) then
    for I:=0 to High(FReferences) do begin
      D:=Dist2(P,FReferences[I].P);
      if D<Best then begin Best:=D;Item:=PickItem(-2-I,1);end;
    end;
  Result := Item.Ent <> 0;
end;

function TCadSketchSession.Infer(const A: TCadSnap; var B: TCadSnap): TConstraintKind;
var
  DX, DY, Ang: Double;
begin
  Result := ckFixed;   { = nenhuma }
  if B.Ent <> 0 then
    Exit;
  DX := B.P.X - A.P.X;
  DY := B.P.Y - A.P.Y;
  if Sqrt(DX * DX + DY * DY) < PickTol then
    Exit;
  Ang := RadToDeg(ArcTan2(Abs(DY), Abs(DX)));
  if Ang <= INFER_TOL then
  begin
    B.P.Y := A.P.Y;
    Result := ckHorizontal;
  end
  else if Ang >= 90 - INFER_TOL then
  begin
    B.P.X := A.P.X;
    Result := ckVertical;
  end;
end;

procedure TCadSketchSession.MouseMove(const P: TCadVec2);
var
  K: TConstraintKind;
  I: Integer;
begin
  if FTool = tkTrim then
  begin
    Cursor := Default(TCadSnap); Cursor.P := P; CursorInfer := 0;
    Exit;
  end;
  if FPlaceId <> 0 then
  begin
    I := FSketch.ConstraintIndex(FPlaceId);
    if I >= 0 then begin UpdateDimensionDirection(P);MoveDimText(I, P);end;
  end;
  Cursor := Snap(P);
  CursorInfer := 0;
  if (FTool in [tkLine, tkCenterline]) and (Length(FClicks) = 1) then
  begin
    K := Infer(FClicks[0], Cursor);
    if K = ckHorizontal then
      CursorInfer := 1
    else if K = ckVertical then
      CursorInfer := 2;
  end;
end;

procedure TCadSketchSession.Bind(AEnt, APt: Integer; const S: TCadSnap);
begin
  if S.Ent = 0 then
    Exit;
  if S.Pt < 0 then
    FSketch.AddConstraint(ckMidpoint, AEnt, APt, S.Ent, 0)
  else if S.Pt > 0 then
    FSketch.AddConstraint(ckCoincident, AEnt, APt, S.Ent, S.Pt)
  else
    FSketch.AddConstraint(ckCoincident, AEnt, APt, S.Ent, 0);
end;

function TCadSketchSession.CreateLine(const A, B: TCadSnap; AConstr, ACenter: Boolean): Integer;
var
  BB: TCadSnap;
  K: TConstraintKind;
begin
  BB := B;
  K := Infer(A, BB);
  if Dist2(A.P, BB.P) < 1E-6 then
    Exit(0);
  if ACenter then
    Result := FSketch.AddCenterline(A.P.X, A.P.Y, BB.P.X, BB.P.Y)
  else
    Result := FSketch.AddLine(A.P.X, A.P.Y, BB.P.X, BB.P.Y, AConstr);
  Bind(Result, 1, A);
  Bind(Result, 2, BB);
  if K in [ckHorizontal, ckVertical] then
    FSketch.AddConstraint(K, Result, 0, 0, 0);
end;

function TCadSketchSession.Click(const P: TCadVec2; AAdd: Boolean): Boolean;
var
  S, Prev: TCadSnap;
  Id, I: Integer;
  Item: TCadPickItem;
  R, D1, D2: Double;
  Tg: TCadVec2;
  Arc: TSketchEntity;
  Txt: string;
  HitOk: Boolean;
  NBefore: Integer;

  { "2", "2 x 3", "2;3" }
  function ParsePair(const T: string; out A, B: Double): Boolean;
  var
    U, E1, E2: string;
    K: Integer;
  begin
    U := StringReplace(LowerCase(Trim(T)), '×', 'x', [rfReplaceAll]);
    K := Pos('x', U);
    if K = 0 then
      K := Pos(';', U);
    if K = 0 then
    begin
      Result := FDoc.Eval(U, A, E1);
      B := A;
      Exit;
    end;
    Result := FDoc.Eval(Copy(U, 1, K - 1), A, E1) and FDoc.Eval(Copy(U, K + 1, MaxInt), B, E2);
  end;

begin
  Result := False;
  LastMessage := '';
  MouseMove(P);
  S := Cursor;
  NBefore := FSketch.EntityCount;
  case FTool of
    tkSelect:
      begin
        if not AAdd then
          ClearSelection;
        if Hit(P, Item) then
        begin
          if IsSelected(Item.Ent, Item.Pt) then
          begin
            for I := 0 to High(Selection) do
              if (Selection[I].Ent = Item.Ent) and (Selection[I].Pt = Item.Pt) then
              begin
                Delete(Selection, I, 1);
                Break;
              end;
          end
          else
            Insert(Item, Selection, Length(Selection));
        end;
      end;
    tkPoint:
      begin
        Id := FSketch.AddPoint(S.P.X, S.P.Y);
        Bind(Id, 1, S);
        Result := True;
      end;
    tkLine, tkCenterline:
      begin
        if Length(FClicks) = 0 then
        begin
          SetLength(FClicks, 1);
          FClicks[0] := S;
          FChainEnt := 0;
        end
        else
        begin
          Prev := FClicks[0];
          if FChainEnt <> 0 then
          begin
            Prev.Ent := FChainEnt;
            Prev.Pt := 2;
          end;
          Id := CreateLine(Prev, S, False, FTool = tkCenterline);
          if Id <> 0 then
          begin
            Result := True;
            if (S.Ent <> 0) and (S.Pt > 0) or (FTool = tkCenterline) then
              { fechou num ponto existente (ou linha de centro): fim da cadeia }
              SetLength(FClicks, 0)
            else
            begin
              FClicks[0].P := FSketch.Entity(FSketch.EntityIndex(Id)).P2;
              FChainEnt := Id;
            end;
          end;
        end;
      end;
    tkRectangle:
      if Length(FClicks) = 0 then
      begin
        SetLength(FClicks, 1);
        FClicks[0] := S;
      end
      else
      begin
        if (Abs(S.P.X - FClicks[0].P.X) > 1E-6) and (Abs(S.P.Y - FClicks[0].P.Y) > 1E-6) then
        begin
          Id := FSketch.AddRectangle(FClicks[0].P.X, FClicks[0].P.Y, S.P.X, S.P.Y);
          { canto inicial e o canto oposto: o retangulo comeca no inferior esquerdo }
          if (FClicks[0].Ent <> 0) then
          begin
            if Dist2(FSketch.Entity(FSketch.EntityIndex(Id)).P1, FClicks[0].P) < 1E-9 then
              Bind(Id, 1, FClicks[0])
            else if Dist2(FSketch.Entity(FSketch.EntityIndex(Id + 1)).P1, FClicks[0].P) < 1E-9 then
              Bind(Id + 1, 1, FClicks[0])
            else if Dist2(FSketch.Entity(FSketch.EntityIndex(Id + 2)).P1, FClicks[0].P) < 1E-9 then
              Bind(Id + 2, 1, FClicks[0])
            else
              Bind(Id + 3, 1, FClicks[0]);
          end;
          Result := True;
        end;
        SetLength(FClicks, 0);
      end;
    tkCircle:
      if Length(FClicks) = 0 then
      begin
        SetLength(FClicks, 1);
        FClicks[0] := S;
      end
      else
      begin
        R := Dist2(FClicks[0].P, S.P);
        if R > 1E-6 then
        begin
          Id := FSketch.AddCircle(FClicks[0].P.X, FClicks[0].P.Y, R);
          if (FClicks[0].Ent <> 0) and (FClicks[0].Pt > 0) then
            Bind(Id, 1, FClicks[0]);
          Result := True;
        end;
        SetLength(FClicks, 0);
      end;
    tkArc3P:
      begin
        Insert(S, FClicks, Length(FClicks));
        if Length(FClicks) = 3 then
        begin
          Id := FSketch.AddArc3P(FClicks[0].P.X, FClicks[0].P.Y, FClicks[2].P.X,
            FClicks[2].P.Y, FClicks[1].P.X, FClicks[1].P.Y);
          if Id <> 0 then
          begin
            { AddArc3P guarda inicio/fim anti-horario: liga cada clique ao ponto certo }
            for I := 0 to 1 do
              if FClicks[I].Ent <> 0 then
              begin
                if Dist2(FSketch.Entity(FSketch.EntityIndex(Id)).P2, FClicks[I].P) < 1E-6 then
                  Bind(Id, 2, FClicks[I])
                else
                  Bind(Id, 3, FClicks[I]);
              end;
            Result := True;
          end
          else
            LastMessage := 'Os três pontos estão alinhados';
          SetLength(FClicks, 0);
        end;
      end;
    tkArcCenter:
      begin
        Insert(S, FClicks, Length(FClicks));
        if Length(FClicks) = 3 then
        begin
          R := Dist2(FClicks[0].P, FClicks[1].P);
          if (R > 1E-6) and (Dist2(FClicks[0].P, FClicks[2].P) > 1E-6) then
          begin
            Id := FSketch.AddArc(FClicks[0].P.X, FClicks[0].P.Y, FClicks[1].P.X,
              FClicks[1].P.Y, FClicks[2].P.X, FClicks[2].P.Y);
            if (FClicks[0].Ent <> 0) and (FClicks[0].Pt > 0) then
              Bind(Id, 1, FClicks[0]);
            Bind(Id, 2, FClicks[1]);
            if (FClicks[2].Ent <> 0) and (FClicks[2].Pt <> 0) then
              Bind(Id, 3, FClicks[2]);
            Result := True;
          end;
          SetLength(FClicks, 0);
        end;
      end;
    tkArcTangent:
      if Length(FClicks) = 0 then
      begin
        if StartTangent(S, Tg) then
        begin
          SetLength(FClicks, 1);
          FClicks[0] := S;
        end
        else
          LastMessage := 'Comece o arco tangente no fim de uma linha ou arco';
      end
      else
      begin
        if TangentArc(FClicks[0], S.P, Arc) then
        begin
          Id := FSketch.AddArc(Arc.P1.X, Arc.P1.Y, Arc.P2.X, Arc.P2.Y, Arc.P3.X, Arc.P3.Y);
          { o inicio do arco tangente e P2 (anti-horario) ou P3 (horario) }
          if Dist2(Arc.P2, FClicks[0].P) < 1E-6 then
          begin
            Bind(Id, 2, FClicks[0]);
            if S.Ent <> 0 then
              Bind(Id, 3, S);
          end
          else
          begin
            Bind(Id, 3, FClicks[0]);
            if S.Ent <> 0 then
              Bind(Id, 2, S);
          end;
          FSketch.AddConstraint(ckTangent, Id, 0, FClicks[0].Ent, 0);
          Result := True;
        end
        else
          LastMessage := 'O fim está na direção da tangente: use uma linha';
        SetLength(FClicks, 0);
      end;
    tkTrim: Exit(TrimAt(P));
    tkExtend: Exit(ExtendAt(P));
    tkFillet:
      begin
        R := FilletRadius;
        if R <= 0 then R := 2;
        if Assigned(FOnAskValue) then
        begin
          Txt := FormatFloat('0.###', R);
          if not FOnAskValue(Self, 'Filete de esboço: raio (mm)', Txt) then
            Exit;
          if not FDoc.Eval(Txt, R, Txt) then
          begin
            LastMessage := 'Valor inválido';
            Exit;
          end;
        end;
        Result := FilletCorner(P, R);
        if Result then
          FilletRadius := R;
      end;
    tkPolygon:
      if Length(FClicks) = 0 then
      begin
        SetLength(FClicks, 1);
        FClicks[0] := S;
      end
      else
      begin
        I := PolygonSides;
        if I < 3 then I := 6;
        if Assigned(FOnAskValue) then
        begin
          Txt := IntToStr(I);
          if not FOnAskValue(Self, 'Polígono: número de lados (3 a 64)', Txt) then
          begin
            SetLength(FClicks, 0);
            Exit;
          end;
          I := StrToIntDef(Trim(Txt), 0);
        end;
        if (I < 3) or (I > 64) then
          LastMessage := 'Use de 3 a 64 lados'
        else
        begin
          Result := PolygonAt(FClicks[0], S, I) <> 0;
          if Result then PolygonSides := I;
        end;
        SetLength(FClicks, 0);
      end;
    tkSlot:
      begin
        Insert(S, FClicks, Length(FClicks));
        if Length(FClicks) = 3 then
        begin
          Result := SlotAt(FClicks[0], FClicks[1], S.P) <> 0;
          SetLength(FClicks, 0);
        end;
      end;
    tkEllipse:
      begin
        Insert(S, FClicks, Length(FClicks));
        if Length(FClicks) = 3 then
        begin
          Result := EllipseAt(FClicks[0], FClicks[1], S.P) <> 0;
          SetLength(FClicks, 0);
        end;
      end;
    tkSpline:
      begin
        { fecha a spline ao clicar no primeiro ponto }
        if (Length(FClicks) >= 3) and (Dist2(S.P, FClicks[0].P) <= Max(PickTol, 1E-6)) then
        begin
          S := FClicks[0];
          Insert(S, FClicks, Length(FClicks));
          Result := SplineThrough(FClicks) <> 0;
          SetLength(FClicks, 0);
        end
        else
          Insert(S, FClicks, Length(FClicks));
      end;
    tkChamfer:
      begin
        D1 := ChamferD1;
        D2 := ChamferD2;
        if Assigned(FOnAskValue) then
        begin
          Txt := FormatFloat('0.###', D1);
          if Abs(D2 - D1) > 1E-9 then
            Txt := Txt + ' x ' + FormatFloat('0.###', D2);
          if not FOnAskValue(Self, 'Chanfro: distância ou "d1 x d2" (mm)', Txt) then
            Exit;
          if not ParsePair(Txt, D1, D2) then
          begin
            LastMessage := 'Valor inválido: ' + Txt;
            Exit;
          end;
        end;
        Result := ChamferCorner(P, D1, D2);
        if Result then
        begin
          ChamferD1 := D1;
          ChamferD2 := D2;
        end;
      end;
    tkDimension:
      begin
        { como a Cota inteligente do SolidWorks: escolher a linha/circulo (ou
          dois itens), a cota segue o mouse e o clique seguinte a coloca }
        HitOk := Hit(P, Item);
        if FPairDone or ((FPlaceId <> 0) and not HitOk) then
        begin
          FinishDimension(P);
          Result := True;
        end
        else if HitOk and not FHasDimFirst then
        begin
          FDimFirst := Item;
          FHasDimFirst := True;
          ClearSelection;
          Insert(Item, Selection, 0);
          if Item.Pt = 0 then
          begin
            FPlaceId := AddSmartDimension(LocalDimensionItem(Item), PickItem(0, 0), False, '');
            if FPlaceId <> 0 then
              MoveDimText(FSketch.ConstraintIndex(FPlaceId), P);
            LastMessage := '';
          end;
        end
        else if HitOk and FHasDimFirst and
          not ((Item.Ent = FDimFirst.Ent) and (Item.Pt = FDimFirst.Pt)) then
        begin
          if FPlaceId <> 0 then
          begin
            FSketch.DeleteConstraint(FPlaceId);
            FPlaceId := 0;
          end;
          FPlaceId := AddSmartDimension(LocalDimensionItem(FDimFirst), LocalDimensionItem(Item), True, '');
          if FPlaceId <> 0 then
          begin
            FPairDone := True;
            Insert(Item, Selection, Length(Selection));
            MoveDimText(FSketch.ConstraintIndex(FPlaceId), P);
          end
          else
          begin
            FHasDimFirst := False;
            ClearSelection;
          end;
        end;
      end;
  end;
  if Result and ConstructionMode and (FTool in [tkLine, tkRectangle, tkCircle, tkArc3P,
    tkPoint, tkArcCenter, tkArcTangent]) then
    MarkNewConstruction(NBefore);
  if Result then
    Solve;
end;

procedure TCadSketchSession.MarkNewConstruction(AFrom: Integer);
var
  I: Integer;
  E: TSketchEntity;
begin
  for I := AFrom to FSketch.EntityCount - 1 do
  begin
    E := FSketch.Entity(I);
    if E.Centerline then
      Continue;
    E.Construction := True;
    FSketch.SetEntity(I, E);
  end;
end;

procedure TCadSketchSession.FinishDimension(const P: TCadVec2);
var
  I: Integer;
  Txt, Err: string;
  RefOnly, Ok: Boolean;
begin
  UpdateDimensionDirection(P);
  I := FSketch.ConstraintIndex(FPlaceId);
  FPlaceId := 0;
  FPairDone := False;
  FHasDimFirst := False;
  ClearSelection;
  if I < 0 then
    Exit;
  MoveDimText(I, P);
  Txt := FormatFloat('0.###', FSketch.Constraint(I).Value);
  RefOnly := not FSketch.Constraint(I).Driving;
  if Assigned(FOnAskDim) then
    Ok := FOnAskDim(Self, FSketch.Constraint(I).DimName, Txt, RefOnly)
  else if Assigned(FOnAskValue) then
  begin
    Ok := FOnAskValue(Self, FSketch.Constraint(I).DimName, Txt);
    RefOnly := False;
  end
  else
    Ok := False;
  if not Ok then
    Exit;   { fica com o valor medido }
  if RefOnly then
  begin
    FSketch.SetConstraintDriving(I, False);
    FSketch.SetConstraintExpr(I, '');
  end
  else
  begin
    FSketch.SetConstraintDriving(I, True);
    if (Trim(Txt) <> '') and not FSketch.SetConstraintText(I, Trim(Txt), Err) then
      LastMessage := Err;
  end;
  Solve;
  if LastSolve.Status in [ssConflict, ssOverDefined] then
  begin
    if not RefOnly then
    begin
      FSketch.SetConstraintDriving(I, False);
      FSketch.SetConstraintExpr(I, '');
      Solve;
    end;
    LastMessage := 'A cota superdefine o esboço: ficou só marcando a medida';
  end;
end;

procedure TCadSketchSession.Cancel;
var Pts: array of TCadSnap;
begin
  { Esc / duplo clique termina a spline com os pontos ja clicados }
  if (FTool = tkSpline) and (Length(FClicks) >= 2) then
  begin
    Pts := Copy(FClicks);
    SetLength(FClicks, 0);
    SplineThrough(Pts);
  end;
  if FPlaceId <> 0 then
  begin
    FSketch.DeleteConstraint(FPlaceId);
    FPlaceId := 0;
    Solve;
  end;
  FSketch.DeleteUnusedReferencePoints;
  FPairDone := False;
  SetLength(FClicks, 0);
  FChainEnt := 0;
  FHasDimFirst := False;
  CursorInfer := 0;
end;

function TCadSketchSession.SetSelectionConstruction(AValue: Boolean): Boolean;
var
  I, Idx: Integer;
  E: TSketchEntity;
begin
  Result := False;
  for I := 0 to High(Selection) do
    if Selection[I].Pt = 0 then
    begin
      Idx := FSketch.EntityIndex(Selection[I].Ent);
      if Idx < 0 then
        Continue;
      E := FSketch.Entity(Idx);
      if E.Centerline or (E.Construction = AValue) then
        Continue;
      E.Construction := AValue;
      FSketch.SetEntity(Idx, E);
      Result := True;
    end;
end;

function TCadSketchSession.SelectionConstructionState: Integer;
var
  I, Idx: Integer;
  E: TSketchEntity;
  HasN, HasC: Boolean;
begin
  HasN := False;
  HasC := False;
  for I := 0 to High(Selection) do
    if Selection[I].Pt = 0 then
    begin
      Idx := FSketch.EntityIndex(Selection[I].Ent);
      if Idx < 0 then
        Continue;
      E := FSketch.Entity(Idx);
      if E.Construction or E.Centerline then
        HasC := True
      else
        HasN := True;
    end;
  Result := Ord(HasN) + 2 * Ord(HasC);
end;

function TCadSketchSession.SelectionText: string;
var
  Idx: Integer;
  E: TSketchEntity;
  L, A, Sw: Double;
begin
  Result := '';
  if Length(Selection) = 0 then
    Exit;
  if Length(Selection) > 1 then
    Exit(Format('%d itens selecionados', [Length(Selection)]));
  if Selection[0].Ent = CAD_SKETCH_ORIGIN then
    Exit('Origem do esboço');
  Idx := FSketch.EntityIndex(Selection[0].Ent);
  if Idx < 0 then
    Exit;
  E := FSketch.Entity(Idx);
  if Selection[0].Pt > 0 then
  begin
    case Selection[0].Pt of
      2: Result := Format('Ponto: X %s  Y %s mm', [FormatFloat('0.##', E.P2.X), FormatFloat('0.##', E.P2.Y)]);
      3: Result := Format('Ponto: X %s  Y %s mm', [FormatFloat('0.##', E.P3.X), FormatFloat('0.##', E.P3.Y)]);
    else
      Result := Format('Ponto: X %s  Y %s mm', [FormatFloat('0.##', E.P1.X), FormatFloat('0.##', E.P1.Y)]);
    end;
    Exit;
  end;
  case E.Kind of
    seLine:
      begin
        L := Dist2(E.P1, E.P2);
        A := RadToDeg(ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X));
        if E.Centerline then
          Result := 'Linha de centro'
        else if E.Construction then
          Result := 'Linha de apoio'
        else
          Result := 'Linha';
        Result := Result + Format(': %s mm, %s°', [FormatFloat('0.##', L), FormatFloat('0.#', A)]);
      end;
    seCircle:
      Result := Format('Círculo: Ø%s mm', [FormatFloat('0.##', 2 * E.Radius)]);
    seArc:
      begin
        Sw := RadToDeg(ArcTan2(E.P3.Y - E.P1.Y, E.P3.X - E.P1.X) - ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X));
        while Sw <= 0 do Sw := Sw + 360;
        Result := Format('Arco: R%s mm, %s°', [FormatFloat('0.##', E.Radius), FormatFloat('0.#', Sw)]);
      end;
    sePoint:
      Result := Format('Ponto: X %s  Y %s mm', [FormatFloat('0.##', E.P1.X), FormatFloat('0.##', E.P1.Y)]);
  end;
  if E.Construction and (E.Kind <> seLine) then
    Result := Result + ' (apoio)';
end;

procedure TCadSketchSession.ClearSelection;
begin
  SetLength(Selection, 0);
end;

function TCadSketchSession.IsSelected(AEnt, APt: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Selection) do
    if (Selection[I].Ent = AEnt) and (Selection[I].Pt = APt) then
      Exit(True);
  Result := False;
end;

procedure TCadSketchSession.UpdateDimensionDirection(const P: TCadVec2);
var I,IA,IB:Integer;C:TSketchConstraint;G:TCadDimGeom;K:TConstraintKind;V,DX,DY:Double;
  LineLength,PointPair:Boolean;
begin
  I:=FSketch.ConstraintIndex(FPlaceId);if I<0 then Exit;C:=FSketch.Constraint(I);
  if not (C.Kind in [ckDistance,ckHorizontalDistance,ckVerticalDistance]) then Exit;
  IA:=FSketch.EntityIndex(C.EntityA);IB:=FSketch.EntityIndex(C.EntityB);
  LineLength:=(C.EntityB=0) and (IA>=0) and (FSketch.Entity(IA).Kind=seLine);
  PointPair:=(C.EntityB<>0) and ((IA<0) or (FSketch.Entity(IA).Kind<>seLine) or (C.PointA>0)) and
    ((IB<0) or (FSketch.Entity(IB).Kind<>seLine) or (C.PointB>0));
  if not (LineLength or PointPair) or not DimGeometry(I,G) then Exit;
  DX:=Abs(G.B.X-G.A.X);DY:=Abs(G.B.Y-G.A.Y);K:=ckDistance;
  if DX<1E-9 then K:=ckVerticalDistance
  else if DY<1E-9 then K:=ckHorizontalDistance
  else if (P.X>=Min(G.A.X,G.B.X)) and (P.X<=Max(G.A.X,G.B.X)) and
    ((P.Y<Min(G.A.Y,G.B.Y)) or (P.Y>Max(G.A.Y,G.B.Y))) then K:=ckHorizontalDistance
  else if (P.Y>=Min(G.A.Y,G.B.Y)) and (P.Y<=Max(G.A.Y,G.B.Y)) and
    ((P.X<Min(G.A.X,G.B.X)) or (P.X>Max(G.A.X,G.B.X))) then K:=ckVerticalDistance;
  if K=C.Kind then Exit;
  FSketch.SetConstraintKind(I,K);FSketch.SetConstraintExpr(I,'');FSketch.SetConstraintDriving(I,True);
  if CadMeasureDimension(FSketch,I,V) then FSketch.SetConstraintValue(I,Abs(V));
  Solve;
  if LastSolve.Status in [ssConflict,ssOverDefined] then begin FSketch.SetConstraintDriving(I,False);Solve;end;
end;

function TCadSketchSession.MakeDimension(const A: TCadPickItem; const B: TCadPickItem;
  HasB: Boolean): Integer;
var
  Txt, Err: string;
  I: Integer;
  V: Double;
begin
  Result := AddSmartDimension(A, B, HasB, '');
  if Result = 0 then
    Exit;
  I := FSketch.ConstraintIndex(Result);
  if Assigned(FOnAskValue) and (I >= 0) then
  begin
    V := FSketch.Constraint(I).Value;
    Txt := FormatFloat('0.###', V);
    if FOnAskValue(Self, FSketch.Constraint(I).DimName, Txt) and (Trim(Txt) <> '') then
    begin
      if not FSketch.SetConstraintText(I, Trim(Txt), Err) then
        LastMessage := Err;
      Solve;
      if LastSolve.Status = ssConflict then
        LastMessage := LastSolve.Message;
    end;
  end;
end;

function TCadSketchSession.AddSmartDimension(const A: TCadPickItem; const B: TCadPickItem;
  HasB: Boolean; const AValueText: string): Integer;
var
  EA, EB: TSketchEntity;
  KA, KB: TSketchEntityKind;
  IA, IB, I: Integer;
  Kind: TConstraintKind;
  V, Cr: Double;
  Ok: Boolean;

  function KindOf(const It: TCadPickItem; out E: TSketchEntity; out Idx: Integer): TSketchEntityKind;
  begin
    Idx := -1;
    if It.Ent = CAD_SKETCH_ORIGIN then
      Exit(sePoint);
    Idx := FSketch.EntityIndex(It.Ent);
    if Idx < 0 then
      Exit(sePoint);
    E := FSketch.Entity(Idx);
    if It.Pt > 0 then
      Result := sePoint
    else
      Result := E.Kind;
  end;

begin
  Result := 0;
  LastMessage := '';
  KA := KindOf(A, EA, IA);
  if (A.Ent <> CAD_SKETCH_ORIGIN) and (IA < 0) then
    Exit;
  Ok := False;
  if not HasB then
  begin
    case KA of
      seLine:
        begin
          Result := FSketch.AddDimension(ckDistance, A.Ent, 0, 0, 0, 0);
          Ok := True;
        end;
      seCircle:
        begin
          Result := FSketch.AddDimension(ckDiameter, A.Ent, 0, 0, 0, 0);
          Ok := True;
        end;
      seArc:
        begin
          Result := FSketch.AddDimension(ckRadius, A.Ent, 0, 0, 0, 0);
          Ok := True;
        end;
    end;
  end
  else
  begin
    KB := KindOf(B, EB, IB);
    if (B.Ent <> CAD_SKETCH_ORIGIN) and (IB < 0) then
      Exit;
    if (KA = seLine) and (KB = seLine) then
    begin
      Cr := (EA.P2.X - EA.P1.X) * (EB.P2.Y - EB.P1.Y) - (EA.P2.Y - EA.P1.Y) * (EB.P2.X - EB.P1.X);
      if Abs(Cr) > 1E-6 * Max(1, Dist2(EA.P1, EA.P2) * Dist2(EB.P1, EB.P2)) then
        Kind := ckAngle
      else
        Kind := ckDistance;
      if Kind = ckAngle then
        Result := FSketch.AddDimension(ckAngle, A.Ent, 0, B.Ent, 0, 0)
      else
        Result := FSketch.AddDimension(ckDistance, A.Ent, 1, B.Ent, 0, 0);
      Ok := True;
    end
    else if (KA in [sePoint, seCircle, seArc]) and (KB in [sePoint, seCircle, seArc]) then
    begin
      { centro de curva quando a entidade inteira foi escolhida (Pt = 0) }
      Result := FSketch.AddDimension(ckDistance, A.Ent, A.Pt, B.Ent, B.Pt, 0);
      Ok := True;
    end
    else if (KA in [sePoint, seCircle, seArc]) and (KB = seLine) then
    begin
      Result := FSketch.AddDimension(ckDistance, A.Ent, A.Pt, B.Ent, 0, 0);
      Ok := True;
    end
    else if (KA = seLine) and (KB in [sePoint, seCircle, seArc]) then
    begin
      Result := FSketch.AddDimension(ckDistance, B.Ent, B.Pt, A.Ent, 0, 0);
      Ok := True;
    end;
  end;
  if not Ok or (Result = 0) then
  begin
    LastMessage := 'Não é possível cotar essa seleção';
    Exit(0);
  end;
  { valor atual medido }
  I := FSketch.ConstraintIndex(Result);
  if CadMeasureDimension(FSketch, I, V) then
    FSketch.SetConstraintValue(I, Abs(V));
  if AValueText <> '' then
    FSketch.SetConstraintExpr(I, AValueText);
  Solve;
  if LastSolve.Status in [ssOverDefined, ssConflict] then
  begin
    { como no SolidWorks: cota que superdefine vira dirigida }
    FSketch.SetConstraintDriving(I, False);
    FSketch.SetConstraintExpr(I, '');
    Solve;
    LastMessage := 'A cota superdefine o esboço: criada como cota dirigida';
  end;
end;

function TCadSketchSession.AddRelation(K: TConstraintKind): Boolean;
var
  N, I, CId: Integer;
  A, B: TCadPickItem;
  EA, EB: TSketchEntity;

  function Kind(const It: TCadPickItem; out E: TSketchEntity): TSketchEntityKind;
  var
    Idx: Integer;
  begin
    if It.Ent = CAD_SKETCH_ORIGIN then
      Exit(sePoint);
    Idx := FSketch.EntityIndex(It.Ent);
    E := FSketch.Entity(Idx);
    if It.Pt > 0 then
      Result := sePoint
    else
      Result := E.Kind;
  end;

begin
  Result := False;
  LastMessage := '';
  N := Length(Selection);
  CId := 0;
  if N = 0 then
  begin
    LastMessage := 'Selecione entidades do esboço';
    Exit;
  end;
  A := Selection[0];
  if N >= 2 then
    B := Selection[1]
  else
    B := PickItem(0, 0);
  case K of
    ckHorizontal, ckVertical:
      if (N = 1) and (Kind(A, EA) = seLine) then
        CId := FSketch.AddConstraint(K, A.Ent, 0, 0, 0)
      else if (N = 2) and (Kind(A, EA) = sePoint) and (Kind(B, EB) = sePoint) then
        CId := FSketch.AddConstraint(K, A.Ent, Max(A.Pt, 1), B.Ent, Max(B.Pt, 1))
      else if N >= 1 then
      begin
        { varias linhas de uma vez }
        for I := 0 to N - 1 do
          if Kind(Selection[I], EA) = seLine then
            CId := FSketch.AddConstraint(K, Selection[I].Ent, 0, 0, 0);
      end;
    ckCoincident:
      if (N = 2) and (Kind(A, EA) = sePoint) and (Kind(B, EB) = sePoint) then
        CId := FSketch.AddConstraint(K, A.Ent, Max(A.Pt, 1), B.Ent, Max(B.Pt, 1))
      else if (N = 2) and (Kind(A, EA) = sePoint) and (Kind(B, EB) in [seLine, seCircle, seArc]) then
        CId := FSketch.AddConstraint(K, A.Ent, Max(A.Pt, 1), B.Ent, 0)
      else if (N = 2) and (Kind(B, EB) = sePoint) and (Kind(A, EA) in [seLine, seCircle, seArc]) then
        CId := FSketch.AddConstraint(K, B.Ent, Max(B.Pt, 1), A.Ent, 0);
    ckParallel, ckPerpendicular:
      if (N = 2) and (Kind(A, EA) = seLine) and (Kind(B, EB) = seLine) then
        CId := FSketch.AddConstraint(K, A.Ent, 0, B.Ent, 0);
    ckEqual:
      if (N >= 2) then
      begin
        for I := 1 to N - 1 do
          if (Kind(A, EA) = Kind(Selection[I], EB)) or
            ((Kind(A, EA) in [seCircle, seArc]) and (Kind(Selection[I], EB) in [seCircle, seArc])) then
            CId := FSketch.AddConstraint(K, A.Ent, 0, Selection[I].Ent, 0);
      end;
    ckTangent:
      if (N = 2) and ((Kind(A, EA) in [seCircle, seArc]) or (Kind(B, EB) in [seCircle, seArc])) and
        (Kind(A, EA) <> sePoint) and (Kind(B, EB) <> sePoint) then
        CId := FSketch.AddConstraint(K, A.Ent, 0, B.Ent, 0);
    ckConcentric:
      if (N = 2) and (Kind(A, EA) in [seCircle, seArc]) and (Kind(B, EB) in [seCircle, seArc]) then
        CId := FSketch.AddConstraint(K, A.Ent, 0, B.Ent, 0)
      else if (N = 2) and (Kind(A, EA) in [seCircle, seArc]) and (Kind(B, EB) = sePoint) then
        CId := FSketch.AddConstraint(K, A.Ent, 0, B.Ent, Max(B.Pt, 1))
      else if (N = 2) and (Kind(B, EB) in [seCircle, seArc]) and (Kind(A, EA) = sePoint) then
        CId := FSketch.AddConstraint(K, B.Ent, 0, A.Ent, Max(A.Pt, 1));
    ckMidpoint:
      if (N = 2) and (Kind(A, EA) = sePoint) and (Kind(B, EB) = seLine) then
        CId := FSketch.AddConstraint(K, A.Ent, Max(A.Pt, 1), B.Ent, 0)
      else if (N = 2) and (Kind(B, EB) = sePoint) and (Kind(A, EA) = seLine) then
        CId := FSketch.AddConstraint(K, B.Ent, Max(B.Pt, 1), A.Ent, 0);
    ckFixed:
      for I := 0 to N - 1 do
        if Selection[I].Ent > 0 then
          CId := FSketch.AddFixed(Selection[I].Ent, Selection[I].Pt);
    ckSymmetric:
      if (N = 3) and (Kind(Selection[2], EA) = seLine) and (Kind(A, EA) = sePoint) and
        (Kind(B, EB) = sePoint) then
        CId := FSketch.AddSymmetric(A.Ent, Max(A.Pt, 1), B.Ent, Max(B.Pt, 1), Selection[2].Ent);
  end;
  if CId = 0 then
  begin
    LastMessage := 'A relação "' + CadConstraintName(K) + '" não se aplica a essa seleção';
    Exit;
  end;
  Solve;
  if LastSolve.Status = ssConflict then
  begin
    FSketch.DeleteConstraint(CId);
    Solve;
    LastMessage := 'A relação gera conflito e foi desfeita';
    Exit;
  end;
  Result := True;
end;

function TCadSketchSession.DeleteSelection: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Selection) do
    if (Selection[I].Ent > 0) and (FSketch.EntityIndex(Selection[I].Ent) >= 0) then
    begin
      FSketch.DeleteEntity(Selection[I].Ent);
      Result := True;
    end;
  ClearSelection;
  if Result then
    Solve;
end;

function TCadSketchSession.DimAnchor(AIndex: Integer; out P: TCadVec2): Boolean;
var
  G: TCadDimGeom;
begin
  Result := DimGeometry(AIndex, G);
  P := G.T;
end;

function CadDimText(const C: TSketchConstraint): string;
var
  V, N: string;
  K: Integer;
  Auto: Boolean;
begin
  V := FormatFloat('0.##', Abs(C.Value));
  case C.Kind of
    ckDiameter: Result := 'Ø' + V + ' mm';
    ckRadius: Result := 'R' + V + ' mm';
    ckAngle: Result := V + '°';
  else
    Result := V + ' mm';
  end;
  { cota com nome proprio (variavel): "aresta = 25 mm" }
  N := C.DimName;
  Auto := (Length(N) >= 2) and (UpCase(N[1]) = 'D');
  if Auto then
    for K := 2 to Length(N) do
      if not (N[K] in ['0'..'9']) then
        Auto := False;
  if (N <> '') and not Auto then
    Result := N + ' = ' + Result;
  if not C.Driving then
    Result := '(' + Result + ')';
end;

function Perp(const U: TCadVec2): TCadVec2;
begin
  Result := V2(-U.Y, U.X);
end;

function Unit2(const A, B: TCadVec2): TCadVec2;
var
  L: Double;
begin
  L := Max(Dist2(A, B), 1E-12);
  Result := V2((B.X - A.X) / L, (B.Y - A.Y) / L);
end;

function TCadSketchSession.DimGeometry(AIndex: Integer; out G: TCadDimGeom): Boolean;
var
  C: TSketchConstraint;
  IA, IB: Integer;
  EA, EB: TSketchEntity;
  PA, PB, U, N, Dir, M: TCadVec2;
  H, Den, T, A0, A1, Am, Sweep: Double;
  Gap: Double;
  Cen: TCadVec2;

  function SketchCenter: TCadVec2;
  var
    K, Cnt: Integer;
    E: TSketchEntity;
  begin
    Result := V2(0, 0);
    Cnt := 0;
    for K := 0 to FSketch.EntityCount - 1 do
    begin
      E := FSketch.Entity(K);
      if E.Construction then
        Continue;
      Result := V2(Result.X + E.P1.X, Result.Y + E.P1.Y);
      Inc(Cnt);
      if E.Kind = seLine then
      begin
        Result := V2(Result.X + E.P2.X, Result.Y + E.P2.Y);
        Inc(Cnt);
      end;
    end;
    if Cnt > 0 then
      Result := V2(Result.X / Cnt, Result.Y / Cnt);
  end;

  function PtOf(AEnt, APt: Integer; out Q: TCadVec2): Boolean;
  var
    Idx: Integer;
    E: TSketchEntity;
  begin
    Result := True;
    if AEnt = CAD_SKETCH_ORIGIN then
    begin
      Q := V2(0, 0);
      Exit;
    end;
    Idx := FSketch.EntityIndex(AEnt);
    if Idx < 0 then
      Exit(False);
    E := FSketch.Entity(Idx);
    case APt of
      2: Q := E.P2;
      3: Q := E.P3;
    else
      Q := E.P1;
    end;
  end;

begin
  Result := False;
  G := Default(TCadDimGeom);
  C := FSketch.Constraint(AIndex);
  if not IsDimensionKind(C.Kind) then
    Exit;
  G.Text := CadDimText(C);
  Gap := PickTol * 4;     { afastamento padrao da linha de cota (~28 px) }
  IA := FSketch.EntityIndex(C.EntityA);
  case C.Kind of
    ckRadius, ckDiameter:
      begin
        if IA < 0 then
          Exit;
        EA := FSketch.Entity(IA);
        G.C := EA.P1;
        G.R := EA.Radius;
        G.Base := EA.P1;
        if C.HasTextOff then
          G.T := V2(G.Base.X + C.TextOff.X, G.Base.Y + C.TextOff.Y)
        else
        begin
          { arco: no meio do arco; circulo: a 45 graus }
          if EA.Kind = seArc then
          begin
            A0 := ArcTan2(EA.P2.Y - EA.P1.Y, EA.P2.X - EA.P1.X);
            A1 := ArcTan2(EA.P3.Y - EA.P1.Y, EA.P3.X - EA.P1.X);
            Sweep := A1 - A0;
            while Sweep <= 0 do
              Sweep := Sweep + 2 * Pi;
            Am := A0 + Sweep / 2;
          end
          else
            Am := Pi / 4;
          G.T := V2(G.C.X + (G.R + Gap) * Cos(Am), G.C.Y + (G.R + Gap) * Sin(Am));
        end;
        Dir := Unit2(G.C, G.T);
        if Dist2(G.C, G.T) < 1E-9 then
          Dir := V2(1, 0);
        if C.Kind = ckDiameter then
        begin
          G.Kind := dgDiameter;
          G.DA := V2(G.C.X - Dir.X * G.R, G.C.Y - Dir.Y * G.R);
          G.DB := V2(G.C.X + Dir.X * G.R, G.C.Y + Dir.Y * G.R);
        end
        else
        begin
          G.Kind := dgRadius;
          G.DA := G.C;
          G.DB := V2(G.C.X + Dir.X * G.R, G.C.Y + Dir.Y * G.R);
        end;
        G.A := G.DA;
        G.B := G.DB;
        Exit(True);
      end;
    ckAngle:
      begin
        IB := FSketch.EntityIndex(C.EntityB);
        if (IA < 0) or (IB < 0) then
          Exit;
        EA := FSketch.Entity(IA);
        EB := FSketch.Entity(IB);
        G.Kind := dgAngle;
        { vertice: intersecao das retas }
        U := Unit2(EA.P1, EA.P2);
        N := Unit2(EB.P1, EB.P2);
        Den := U.X * N.Y - U.Y * N.X;
        if Abs(Den) < 1E-12 then
          G.C := EA.P2
        else
        begin
          T := ((EB.P1.X - EA.P1.X) * N.Y - (EB.P1.Y - EA.P1.Y) * N.X) / Den;
          G.C := V2(EA.P1.X + U.X * T, EA.P1.Y + U.Y * T);
        end;
        G.Base := G.C;
        { lados: do vertice para o meio de cada linha }
        PA := V2((EA.P1.X + EA.P2.X) / 2, (EA.P1.Y + EA.P2.Y) / 2);
        PB := V2((EB.P1.X + EB.P2.X) / 2, (EB.P1.Y + EB.P2.Y) / 2);
        if Dist2(PA, G.C) < 1E-9 then PA := EA.P2;
        if Dist2(PB, G.C) < 1E-9 then PB := EB.P2;
        A0 := ArcTan2(PA.Y - G.C.Y, PA.X - G.C.X);
        A1 := ArcTan2(PB.Y - G.C.Y, PB.X - G.C.X);
        Sweep := A1 - A0;
        while Sweep <= -Pi do Sweep := Sweep + 2 * Pi;
        while Sweep > Pi do Sweep := Sweep - 2 * Pi;
        if Sweep < 0 then
        begin
          G.Ang0 := A1;
          G.Ang1 := A0;
        end
        else
        begin
          G.Ang0 := A0;
          G.Ang1 := A1;
        end;
        G.R := Max(Min(Dist2(G.C, PA), Dist2(G.C, PB)) * 0.6, Gap);
        Am := G.Ang0 + Abs(Sweep) / 2;
        if C.HasTextOff then
        begin
          G.T := V2(G.Base.X + C.TextOff.X, G.Base.Y + C.TextOff.Y);
          G.R := Max(Dist2(G.C, G.T), PickTol);
        end
        else
          G.T := V2(G.C.X + G.R * Cos(Am), G.C.Y + G.R * Sin(Am));
        G.A := PA;
        G.B := PB;
        Exit(True);
      end;
  end;
  { lineares }
  G.Kind := dgLinear;
  if (C.EntityB = 0) and (IA >= 0) and (FSketch.Entity(IA).Kind = seLine) then
  begin
    EA := FSketch.Entity(IA);
    PA := EA.P1;
    PB := EA.P2;
  end
  else
  begin
    IB := FSketch.EntityIndex(C.EntityB);
    if (IB >= 0) and (FSketch.Entity(IB).Kind = seLine) and (C.PointB = 0) then
    begin
      { ponto ate reta: pe da perpendicular }
      if not PtOf(C.EntityA, C.PointA, PA) then
        Exit;
      EB := FSketch.Entity(IB);
      U := Unit2(EB.P1, EB.P2);
      T := (PA.X - EB.P1.X) * U.X + (PA.Y - EB.P1.Y) * U.Y;
      PB := V2(EB.P1.X + U.X * T, EB.P1.Y + U.Y * T);
    end
    else if not PtOf(C.EntityA, C.PointA, PA) or not PtOf(C.EntityB, C.PointB, PB) then
      Exit;
  end;
  G.A := PA;
  G.B := PB;
  M := V2((PA.X + PB.X) / 2, (PA.Y + PB.Y) / 2);
  G.Base := M;
  case C.Kind of
    ckHorizontalDistance: begin U := V2(1, 0); N := V2(0, 1); end;
    ckVerticalDistance: begin U := V2(0, 1); N := V2(-1, 0); end;
  else
    if Dist2(PA, PB) < 1E-9 then
      U := V2(1, 0)
    else
      U := Unit2(PA, PB);
    N := Perp(U);
  end;
  if C.HasTextOff then
    G.T := V2(M.X + C.TextOff.X, M.Y + C.TextOff.Y)
  else
  begin
    { cota para fora do desenho: lado oposto ao centro do esboco }
    Cen := SketchCenter;
    if (M.X - Cen.X) * N.X + (M.Y - Cen.Y) * N.Y < 0 then
      N := V2(-N.X, -N.Y);
    G.T := V2(M.X + N.X * Gap, M.Y + N.Y * Gap);
  end;
  { linha de cota paralela a U passando pela altura do texto }
  H := (G.T.X - PA.X) * N.X + (G.T.Y - PA.Y) * N.Y;
  G.DA := V2(PA.X + N.X * H, PA.Y + N.Y * H);
  H := (G.T.X - PB.X) * N.X + (G.T.Y - PB.Y) * N.Y;
  G.DB := V2(PB.X + N.X * H, PB.Y + N.Y * H);
  Result := True;
end;

procedure TCadSketchSession.MoveDimText(AIndex: Integer; const P: TCadVec2);
var
  G: TCadDimGeom;
begin
  if not DimGeometry(AIndex, G) then
    Exit;
  FSketch.SetConstraintTextOffset(AIndex, V2(P.X - G.Base.X, P.Y - G.Base.Y));
end;

{ ---------- digitar a medida ---------- }

function TCadSketchSession.CanType: Boolean;
begin
  Result := (FTool in [tkLine, tkCenterline, tkRectangle, tkCircle]) and (Length(FClicks) = 1);
end;

function TCadSketchSession.TypeHint: string;
begin
  case FTool of
    tkLine, tkCenterline: Result := 'Comprimento em mm (ex.: 80, ou 80<30 para 30°)';
    tkRectangle: Result := 'Largura x altura em mm (ex.: 80 x 50)';
    tkCircle: Result := 'Diâmetro em mm (ex.: 12)';
  else
    Result := '';
  end;
end;

procedure TCadSketchSession.AddLinkedDim(AKind: TConstraintKind; AEnt, APt, BEnt, BPt: Integer;
  AValue: Double; const AText: string);
var
  CId, I: Integer;
  V: Double;
  Err: string;
begin
  CId := FSketch.AddDimension(AKind, AEnt, APt, BEnt, BPt, AValue);
  I := FSketch.ConstraintIndex(CId);
  if Pos('=', AText) > 0 then
  begin
    { "aresta=80": cota com nome proprio }
    if not FSketch.SetConstraintText(I, AText, Err) then
      LastMessage := Err;
  end
  else if (AText <> '') and not TryStrToFloat(StringReplace(AText, ',', '.', []), V,
    DefaultFormatSettings) and not TryStrToFloat(AText, V) then
    FSketch.SetConstraintExpr(I, AText);
end;

{ Parte do valor de "nome=expressao" (ou o texto todo). }
function ExprOf(const S: string): string;
var
  N: string;
begin
  CadSplitNamedValue(S, N, Result);
end;

{ Separador de "largura x altura": ';' ou um 'x' fora de palavra
  (entre numero/parentese/espaco e o proximo valor), senao espaco. }
function TypedSeparator(const T: string): Integer;
var
  I: Integer;
  Before, After: Char;
begin
  Result := Pos(';', T);
  if Result > 0 then
    Exit;
  for I := 2 to Length(T) - 1 do
    if T[I] in ['x', 'X'] then
    begin
      Before := T[I - 1];
      After := T[I + 1];
      if (Before in ['0'..'9', ')', ' ', '.', ','] ) and
        ((After in ['0'..'9', '(', ' ', '.', ',']) or (Before = ' ')) and
        not ((Before = ' ') and (After in ['A'..'Z', 'a'..'z', '_'])) then
        Exit(I);
    end;
  Result := Pos(' ', T);
end;

function TCadSketchSession.ApplyTyped(const AText: string): Boolean;
var
  T, A, B, Err: string;
  K, Id: Integer;
  L, Ang, W, H, D: Double;
  S0, E: TCadSnap;
  Dir: TCadVec2;
  SX, SY: Double;
  HasAng: Boolean;
  NB: Integer;
begin
  Result := False;
  LastMessage := '';
  if not CanType then
    Exit;
  { mantem maiusculas e o "mm" dentro de nomes (aresta=35-10mm, Cubo.comprimento);
    o avaliador ja entende "mm" depois de numero }
  T := StringReplace(Trim(AText), '×', 'x', [rfReplaceAll]);
  S0 := FClicks[0];
  NB := FSketch.EntityCount;
  case FTool of
    tkLine, tkCenterline:
      begin
        K := Pos('<', T);
        HasAng := K > 0;
        if HasAng then
        begin
          A := Trim(Copy(T, 1, K - 1));
          B := Trim(Copy(T, K + 1, MaxInt));
        end
        else
          A := T;
        if not FDoc.Eval(ExprOf(A), L, Err) or (L <= 0) then
        begin
          LastMessage := 'Comprimento inválido: ' + A;
          Exit;
        end;
        if HasAng then
        begin
          B := StringReplace(B, '°', '', [rfReplaceAll]);
          if not FDoc.Eval(B, Ang, Err) then
          begin
            LastMessage := 'Ângulo inválido: ' + B;
            Exit;
          end;
          Dir := V2(Cos(DegToRad(Ang)), Sin(DegToRad(Ang)));
        end
        else
        begin
          Dir := Unit2(S0.P, Cursor.P);
          if Dist2(S0.P, Cursor.P) < 1E-9 then
            Dir := V2(1, 0);
          { travas H/V da inferencia }
          if CursorInfer = 1 then Dir := V2(Sign(Dir.X), 0);
          if CursorInfer = 2 then Dir := V2(0, Sign(Dir.Y));
          if (Dir.X = 0) and (Dir.Y = 0) then Dir := V2(1, 0);
        end;
        E := Default(TCadSnap);
        E.P := V2(S0.P.X + Dir.X * L, S0.P.Y + Dir.Y * L);
        if FChainEnt <> 0 then
        begin
          S0.Ent := FChainEnt;
          S0.Pt := 2;
        end;
        Id := CreateLine(S0, E, False, FTool = tkCenterline);
        if Id = 0 then
          Exit;
        AddLinkedDim(ckDistance, Id, 0, 0, 0, L, A);
        if FTool = tkCenterline then
          SetLength(FClicks, 0)
        else
        begin
          FClicks[0].P := FSketch.Entity(FSketch.EntityIndex(Id)).P2;
          FClicks[0].Ent := 0;
          FChainEnt := Id;
        end;
        Result := True;
      end;
    tkRectangle:
      begin
        K := TypedSeparator(T);
        if K = 0 then
        begin
          LastMessage := 'Digite largura x altura (ex.: 80 x 50, ou larg=80; alt=50)';
          Exit;
        end;
        A := Trim(Copy(T, 1, K - 1));
        B := Trim(Copy(T, K + 1, MaxInt));
        if not FDoc.Eval(ExprOf(A), W, Err) or not FDoc.Eval(ExprOf(B), H, Err) or (W <= 0) or (H <= 0) then
        begin
          LastMessage := 'Medidas inválidas: ' + T;
          Exit;
        end;
        SX := 1;
        SY := 1;
        if Cursor.P.X < S0.P.X then SX := -1;
        if Cursor.P.Y < S0.P.Y then SY := -1;
        Id := FSketch.AddRectangle(S0.P.X, S0.P.Y, S0.P.X + SX * W, S0.P.Y + SY * H);
        if S0.Ent <> 0 then
        begin
          for K := 0 to 3 do
            if Dist2(FSketch.Entity(FSketch.EntityIndex(Id + K)).P1, S0.P) < 1E-9 then
            begin
              Bind(Id + K, 1, S0);
              Break;
            end;
        end;
        AddLinkedDim(ckHorizontalDistance, Id, 0, 0, 0, W, A);
        AddLinkedDim(ckVerticalDistance, Id + 1, 0, 0, 0, H, B);
        SetLength(FClicks, 0);
        Result := True;
      end;
    tkCircle:
      begin
        if not FDoc.Eval(ExprOf(T), D, Err) or (D <= 0) then
        begin
          LastMessage := 'Diâmetro inválido: ' + T;
          Exit;
        end;
        Id := FSketch.AddCircle(S0.P.X, S0.P.Y, D / 2);
        if (S0.Ent <> 0) and (S0.Pt > 0) then
          Bind(Id, 1, S0);
        AddLinkedDim(ckDiameter, Id, 0, 0, 0, D, T);
        SetLength(FClicks, 0);
        Result := True;
      end;
  end;
  if Result then
  begin
    if ConstructionMode then
      MarkNewConstruction(NB);
    Solve;
    if LastSolve.Status = ssConflict then
      LastMessage := LastSolve.Message;
  end;
end;

{ ---------- construcao ---------- }

function TCadSketchSession.ToggleConstruction: Boolean;
var
  I, Idx: Integer;
  E: TSketchEntity;
begin
  Result := False;
  for I := 0 to High(Selection) do
    if Selection[I].Pt = 0 then
    begin
      Idx := FSketch.EntityIndex(Selection[I].Ent);
      if Idx < 0 then
        Continue;
      E := FSketch.Entity(Idx);
      if E.Centerline then
        Continue;
      E.Construction := not E.Construction;
      FSketch.SetEntity(Idx, E);
      Result := True;
    end;
  if not Result then
    LastMessage := 'Selecione linhas, arcos ou círculos';
end;

{ ---------- arco tangente ---------- }

function TCadSketchSession.StartTangent(const S: TCadSnap; out T: TCadVec2): Boolean;
var
  Idx: Integer;
  E: TSketchEntity;
  R: TCadVec2;
begin
  Result := False;
  T := V2(1, 0);
  if (S.Ent <= 0) or (S.Pt <= 0) then
    Exit;
  Idx := FSketch.EntityIndex(S.Ent);
  if Idx < 0 then
    Exit;
  E := FSketch.Entity(Idx);
  case E.Kind of
    seLine:
      if S.Pt = 2 then
        T := Unit2(E.P1, E.P2)
      else
        T := Unit2(E.P2, E.P1);
    seArc:
      begin
        if S.Pt = 2 then
        begin
          R := Unit2(E.P1, E.P2);
          T := V2(R.Y, -R.X);      { sai do inicio no sentido horario }
        end
        else if S.Pt = 3 then
        begin
          R := Unit2(E.P1, E.P3);
          T := V2(-R.Y, R.X);      { continua no sentido anti-horario }
        end
        else
          Exit;
      end;
  else
    Exit;
  end;
  Result := True;
end;

function TCadSketchSession.TangentArc(const S: TCadSnap; const E: TCadVec2;
  out Arc: TSketchEntity): Boolean;
var
  T, N, D, C: TCadVec2;
  Den, R: Double;
begin
  Result := False;
  Arc := Default(TSketchEntity);
  if not StartTangent(S, T) then
    Exit;
  N := Perp(T);
  D := V2(E.X - S.P.X, E.Y - S.P.Y);
  Den := 2 * (N.X * D.X + N.Y * D.Y);
  if Abs(Den) < 1E-9 * Max(1, D.X * D.X + D.Y * D.Y) then
    Exit;
  R := (D.X * D.X + D.Y * D.Y) / Den;
  C := V2(S.P.X + N.X * R, S.P.Y + N.Y * R);
  Arc.Kind := seArc;
  Arc.P1 := C;
  Arc.Radius := Abs(R);
  if R > 0 then
  begin
    Arc.P2 := S.P;   { vira a esquerda: anti-horario de S para E }
    Arc.P3 := E;
  end
  else
  begin
    Arc.P2 := E;
    Arc.P3 := S.P;
  end;
  Result := True;
end;

{ ---------- filete e chanfro ---------- }

function TCadSketchSession.FindCorner(const P: TCadVec2; out L1, P1, L2, P2: Integer): Boolean;
var
  I, J, K, M: Integer;
  EI, EJ: TSketchEntity;
  QI, QJ: TCadVec2;
  Best, D: Double;
begin
  Result := False;
  L1 := 0; P1 := 0; L2 := 0; P2 := 0;
  Best := PickTol * 1.5;
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    EI := FSketch.Entity(I);
    if (EI.Kind <> seLine) or EI.Construction or EI.Centerline then
      Continue;
    for K := 1 to 2 do
    begin
      if K = 1 then QI := EI.P1 else QI := EI.P2;
      D := Dist2(P, QI);
      if D > Best then
        Continue;
      for J := I + 1 to FSketch.EntityCount - 1 do
      begin
        EJ := FSketch.Entity(J);
        if (EJ.Kind <> seLine) or EJ.Construction or EJ.Centerline then
          Continue;
        for M := 1 to 2 do
        begin
          if M = 1 then QJ := EJ.P1 else QJ := EJ.P2;
          if Dist2(QI, QJ) < 1E-5 then
          begin
            Best := D;
            L1 := EI.Id; P1 := K;
            L2 := EJ.Id; P2 := M;
            Result := True;
          end;
        end;
      end;
    end;
  end;
end;

{ apaga a coincidente entre (A, PA) e (B, PB) }
procedure DropCoincident(S: TCadSketch; A, PA, B, PB: Integer);
var
  I: Integer;
  C: TSketchConstraint;
begin
  for I := S.ConstraintCount - 1 downto 0 do
  begin
    C := S.Constraint(I);
    if (C.Kind = ckCoincident) and (((C.EntityA = A) and (C.PointA = PA) and
      (C.EntityB = B) and (C.PointB = PB)) or ((C.EntityA = B) and (C.PointA = PB) and
      (C.EntityB = A) and (C.PointB = PA))) then
      S.DeleteConstraint(C.Id);
  end;
end;

{ Canto virtual (como o "virtual sharp" do SolidWorks): ponto de construcao
  no canto original, preso as duas linhas; as restricoes e cotas que usavam
  a ponta cortada passam a usar esse ponto, entao as medidas da peca nao
  mudam com o filete/chanfro. Devolve o Id do ponto. }
function VirtualSharp(S: TCadSketch; const V: TCadVec2; L1, P1, L2, P2: Integer): Integer;
var
  Idx: Integer;
  E: TSketchEntity;
  C: TSketchConstraint;

  procedure Retarget(L, Pt: Integer);
  var
    K: Integer;
  begin
    for K := 0 to S.ConstraintCount - 1 do
    begin
      C := S.Constraint(K);
      if IsDimensionKind(C.Kind) and (C.EntityA = L) and (C.EntityB = 0) and
        (C.PointA = 0) and (C.Kind <> ckAngle) then
      begin
        { cota do comprimento da linha: vira cota ate o canto virtual }
        if Pt = 1 then
          S.SetConstraintRefs(K, Result, 1, L, 2)
        else
          S.SetConstraintRefs(K, L, 1, Result, 1);
        Continue;
      end;
      if (C.EntityA = L) and (C.PointA = Pt) then
        S.SetConstraintRefs(K, Result, 1, C.EntityB, C.PointB)
      else if (C.EntityB = L) and (C.PointB = Pt) then
        S.SetConstraintRefs(K, C.EntityA, C.PointA, Result, 1);
    end;
  end;

begin
  Result := S.AddPoint(V.X, V.Y);
  Idx := S.EntityIndex(Result);
  E := S.Entity(Idx);
  E.Construction := True;
  S.SetEntity(Idx, E);
  Retarget(L1, P1);
  Retarget(L2, P2);
  S.AddConstraint(ckCoincident, Result, 1, L1, 0);
  S.AddConstraint(ckCoincident, Result, 1, L2, 0);
end;

{ move a extremidade APt da linha AEnt para Q }
procedure MoveEnd(S: TCadSketch; AEnt, APt: Integer; const Q: TCadVec2);
var
  Idx: Integer;
  E: TSketchEntity;
begin
  Idx := S.EntityIndex(AEnt);
  E := S.Entity(Idx);
  if APt = 1 then E.P1 := Q else E.P2 := Q;
  S.SetEntity(Idx, E);
end;

function TCadSketchSession.CornerFromSelection(out P: TCadVec2): Boolean;
var
  I, K, Idx: Integer;
  E, E2: TSketchEntity;
  Lines: array of TSketchEntity;
  A: array[0..1] of TCadVec2;
begin
  Result := False;
  P := V2(0, 0);
  SetLength(Lines, 0);
  for I := 0 to High(Selection) do
  begin
    Idx := FSketch.EntityIndex(Selection[I].Ent);
    if Idx < 0 then
      Continue;
    E := FSketch.Entity(Idx);
    if (Selection[I].Pt in [1, 2]) and (E.Kind = seLine) then
    begin
      if Selection[I].Pt = 1 then P := E.P1 else P := E.P2;
      Exit(True);
    end;
    if (Selection[I].Pt = 0) and (E.Kind = seLine) then
    begin
      SetLength(Lines, Length(Lines) + 1);
      Lines[High(Lines)] := E;
    end;
  end;
  if Length(Lines) <> 2 then
    Exit;
  E := Lines[0];
  E2 := Lines[1];
  A[0] := E.P1;
  A[1] := E.P2;
  for K := 0 to 1 do
    if (Dist2(A[K], E2.P1) < 1E-5) or (Dist2(A[K], E2.P2) < 1E-5) then
    begin
      P := A[K];
      Exit(True);
    end;
end;

function TCadSketchSession.TrimPreview(const P: TCadVec2; out Segment: TSketchEntity): Boolean;
var Cut: TCadTrimSegment;
begin
  Segment := Default(TSketchEntity);
  Result := CadSketchTrimPreview(FSketch, P, PickTol, Cut);
  if Result then
  begin
    Segment := FSketch.Entity(FSketch.EntityIndex(Cut.EntityId));
    Segment.P1 := Cut.A; Segment.P2 := Cut.B;
  end;
end;

function TCadSketchSession.TrimAt(const P: TCadVec2): Boolean;
var Cut: TCadTrimSegment; BeforeCount, RightId: Integer;
begin
  Result := False;
  LastMessage := '';
  if not CadSketchTrimPreview(FSketch, P, PickTol, Cut) then
  begin
    LastMessage := 'Clique dentro do trecho de reta que deseja aparar';
    Exit;
  end;
  BeforeCount := FSketch.EntityCount;
  Result := FSketch.TrimLine(Cut.EntityId, Cut.T0, Cut.T1);
  if Result then
  begin
    { Os novos extremos continuam ligados as curvas que limitaram o corte. }
    if (Cut.T0 > 0) and (Cut.Boundary0 > 0) then
      FSketch.AddConstraint(ckCoincident, Cut.EntityId, 2, Cut.Boundary0, 0);
    if (Cut.T1 < 1) and (Cut.Boundary1 > 0) then
    begin
      RightId := Cut.EntityId;
      if FSketch.EntityCount > BeforeCount then RightId := FSketch.Entity(FSketch.EntityCount - 1).Id;
      FSketch.AddConstraint(ckCoincident, RightId, 1, Cut.Boundary1, 0);
    end;
    ClearSelection;
    Solve;
    if LastSolve.Status = ssConflict then LastMessage := LastSolve.Message
    else LastMessage := 'Trecho aparado. Clique em outro trecho ou pressione Esc para terminar';
  end;
end;

function TCadSketchSession.FilletPreview(const P: TCadVec2; R: Double; out Arc: TSketchEntity): Boolean;
var
  L1, P1, L2, P2: Integer;
  E1, E2: TSketchEntity;
  V, O1, O2, U1, U2, T1, T2, Bis, C: TCadVec2;
  Ang, D, Cr: Double;
begin
  Result := False;
  Arc := Default(TSketchEntity);
  if (R <= 0) or not FindCorner(P, L1, P1, L2, P2) then
    Exit;
  E1 := FSketch.Entity(FSketch.EntityIndex(L1));
  E2 := FSketch.Entity(FSketch.EntityIndex(L2));
  if P1 = 1 then begin V := E1.P1; O1 := E1.P2; end else begin V := E1.P2; O1 := E1.P1; end;
  if P2 = 1 then O2 := E2.P2 else O2 := E2.P1;
  U1 := Unit2(V, O1);
  U2 := Unit2(V, O2);
  Ang := ArcCos(EnsureRange(U1.X * U2.X + U1.Y * U2.Y, -1, 1));
  if (Ang < DegToRad(1)) or (Ang > DegToRad(179)) then
    Exit;
  D := R / Tan(Ang / 2);
  if (D >= Dist2(V, O1) - 1E-6) or (D >= Dist2(V, O2) - 1E-6) then
    Exit;
  T1 := V2(V.X + U1.X * D, V.Y + U1.Y * D);
  T2 := V2(V.X + U2.X * D, V.Y + U2.Y * D);
  Bis := Unit2(V2(0, 0), V2(U1.X + U2.X, U1.Y + U2.Y));
  C := V2(V.X + Bis.X * R / Sin(Ang / 2), V.Y + Bis.Y * R / Sin(Ang / 2));
  Cr := (T1.X - C.X) * (T2.Y - C.Y) - (T1.Y - C.Y) * (T2.X - C.X);
  Arc.Kind := seArc;
  Arc.P1 := C;
  Arc.Radius := R;
  if Cr > 0 then
  begin
    Arc.P2 := T1;
    Arc.P3 := T2;
  end
  else
  begin
    Arc.P2 := T2;
    Arc.P3 := T1;
  end;
  Result := True;
end;

function TCadSketchSession.FilletCorner(const P: TCadVec2; R: Double): Boolean;
var
  L1, P1, L2, P2, Id: Integer;
  E1, E2: TSketchEntity;
  V, O1, O2, U1, U2, T1, T2, Bis, C: TCadVec2;
  Ang, D, Cr: Double;
begin
  Result := False;
  LastMessage := '';
  if R <= 0 then
  begin
    LastMessage := 'O raio deve ser maior que zero';
    Exit;
  end;
  if not FindCorner(P, L1, P1, L2, P2) then
  begin
    LastMessage := 'Clique no canto onde duas linhas se encontram';
    Exit;
  end;
  E1 := FSketch.Entity(FSketch.EntityIndex(L1));
  E2 := FSketch.Entity(FSketch.EntityIndex(L2));
  if P1 = 1 then begin V := E1.P1; O1 := E1.P2; end else begin V := E1.P2; O1 := E1.P1; end;
  if P2 = 1 then O2 := E2.P2 else O2 := E2.P1;
  U1 := Unit2(V, O1);
  U2 := Unit2(V, O2);
  Ang := ArcCos(EnsureRange(U1.X * U2.X + U1.Y * U2.Y, -1, 1));
  if (Ang < DegToRad(1)) or (Ang > DegToRad(179)) then
  begin
    LastMessage := 'As linhas estão alinhadas: não há canto para o filete';
    Exit;
  end;
  D := R / Tan(Ang / 2);
  if (D >= Dist2(V, O1) - 1E-6) or (D >= Dist2(V, O2) - 1E-6) then
  begin
    LastMessage := 'Raio grande demais para as linhas do canto';
    Exit;
  end;
  T1 := V2(V.X + U1.X * D, V.Y + U1.Y * D);
  T2 := V2(V.X + U2.X * D, V.Y + U2.Y * D);
  Bis := Unit2(V2(0, 0), V2(U1.X + U2.X, U1.Y + U2.Y));
  C := V2(V.X + Bis.X * R / Sin(Ang / 2), V.Y + Bis.Y * R / Sin(Ang / 2));
  DropCoincident(FSketch, L1, P1, L2, P2);
  VirtualSharp(FSketch, V, L1, P1, L2, P2);
  MoveEnd(FSketch, L1, P1, T1);
  MoveEnd(FSketch, L2, P2, T2);
  { arco curto entre T1 e T2, anti-horario }
  Cr := (T1.X - C.X) * (T2.Y - C.Y) - (T1.Y - C.Y) * (T2.X - C.X);
  if Cr > 0 then
  begin
    Id := FSketch.AddArc(C.X, C.Y, T1.X, T1.Y, T2.X, T2.Y);
    FSketch.AddConstraint(ckCoincident, Id, 2, L1, P1);
    FSketch.AddConstraint(ckCoincident, Id, 3, L2, P2);
  end
  else
  begin
    Id := FSketch.AddArc(C.X, C.Y, T2.X, T2.Y, T1.X, T1.Y);
    FSketch.AddConstraint(ckCoincident, Id, 2, L2, P2);
    FSketch.AddConstraint(ckCoincident, Id, 3, L1, P1);
  end;
  FSketch.AddConstraint(ckTangent, Id, 0, L1, 0);
  FSketch.AddConstraint(ckTangent, Id, 0, L2, 0);
  FSketch.AddDimension(ckRadius, Id, 0, 0, 0, R);
  Solve;
  if LastSolve.Status = ssConflict then
    LastMessage := LastSolve.Message;
  Result := True;
end;

function TCadSketchSession.ChamferCorner(const P: TCadVec2; D1, D2: Double): Boolean;
var
  L1, P1, L2, P2, Id: Integer;
  E1, E2: TSketchEntity;
  V, O1, O2, U1, U2, T1, T2: TCadVec2;
begin
  Result := False;
  LastMessage := '';
  if (D1 <= 0) or (D2 <= 0) then
  begin
    LastMessage := 'As distâncias devem ser maiores que zero';
    Exit;
  end;
  if not FindCorner(P, L1, P1, L2, P2) then
  begin
    LastMessage := 'Clique no canto onde duas linhas se encontram';
    Exit;
  end;
  E1 := FSketch.Entity(FSketch.EntityIndex(L1));
  E2 := FSketch.Entity(FSketch.EntityIndex(L2));
  if P1 = 1 then begin V := E1.P1; O1 := E1.P2; end else begin V := E1.P2; O1 := E1.P1; end;
  if P2 = 1 then O2 := E2.P2 else O2 := E2.P1;
  if (D1 >= Dist2(V, O1) - 1E-6) or (D2 >= Dist2(V, O2) - 1E-6) then
  begin
    LastMessage := 'Chanfro maior que as linhas do canto';
    Exit;
  end;
  U1 := Unit2(V, O1);
  U2 := Unit2(V, O2);
  if Abs(U1.X * U2.Y - U1.Y * U2.X) < 1E-6 then
  begin
    LastMessage := 'As linhas estão alinhadas: não há canto para o chanfro';
    Exit;
  end;
  T1 := V2(V.X + U1.X * D1, V.Y + U1.Y * D1);
  T2 := V2(V.X + U2.X * D2, V.Y + U2.Y * D2);
  DropCoincident(FSketch, L1, P1, L2, P2);
  VirtualSharp(FSketch, V, L1, P1, L2, P2);
  MoveEnd(FSketch, L1, P1, T1);
  MoveEnd(FSketch, L2, P2, T2);
  Id := FSketch.AddLine(T1.X, T1.Y, T2.X, T2.Y);
  FSketch.AddConstraint(ckCoincident, Id, 1, L1, P1);
  FSketch.AddConstraint(ckCoincident, Id, 2, L2, P2);
  Solve;
  if LastSolve.Status = ssConflict then
    LastMessage := LastSolve.Message;
  Result := True;
end;

{ ---------------- poligono, rasgo, elipse, spline ---------------- }

function TCadSketchSession.PolygonAt(const C, V: TCadSnap; N: Integer): Integer;
var R: Double;
begin
  Result := 0;
  R := Dist2(C.P, V.P);
  if R < 1E-6 then
  begin
    LastMessage := 'Clique o vértice longe do centro';
    Exit;
  end;
  Result := FSketch.AddPolygon(C.P.X, C.P.Y, R, N, RadToDeg(ArcTan2(V.P.Y - C.P.Y, V.P.X - C.P.X)));
  if (Result <> 0) and (C.Ent <> 0) and (C.Pt > 0) then
    Bind(Result, 1, C);
  if Result <> 0 then Solve;
end;

function TCadSketchSession.SlotAt(const A, B: TCadSnap; const W: TCadVec2): Integer;
var L, Dist: Double; U: TCadVec2;
begin
  Result := 0;
  L := Dist2(A.P, B.P);
  if L < 1E-6 then
  begin
    LastMessage := 'Os dois centros do rasgo coincidem';
    Exit;
  end;
  U := V2((B.P.X - A.P.X) / L, (B.P.Y - A.P.Y) / L);
  Dist := Abs((W.X - A.P.X) * U.Y - (W.Y - A.P.Y) * U.X);
  if Dist < 1E-6 then
  begin
    LastMessage := 'Afaste o terceiro clique do eixo para dar a largura';
    Exit;
  end;
  Result := FSketch.AddSlot(A.P.X, A.P.Y, B.P.X, B.P.Y, 2 * Dist);
  if Result = 0 then Exit;
  { arcos: Result+1 no centro B, Result+3 no centro A }
  if (A.Ent <> 0) and (A.Pt > 0) then Bind(Result + 3, 1, A);
  if (B.Ent <> 0) and (B.Pt > 0) then Bind(Result + 1, 1, B);
  Solve;
end;

{ cadeia de retas pelos pontos; Closed liga o ultimo ao primeiro }
function AddChain(S: TCadSketch; const Pts: array of TCadVec2; Closed: Boolean): Integer;
var I, N, Id, Prev, First: Integer;
begin
  Result := 0;
  N := Length(Pts);
  Prev := 0; First := 0;
  for I := 0 to N - 2 do
  begin
    if (Abs(Pts[I].X - Pts[I + 1].X) < 1E-9) and (Abs(Pts[I].Y - Pts[I + 1].Y) < 1E-9) then Continue;
    Id := S.AddLine(Pts[I].X, Pts[I].Y, Pts[I + 1].X, Pts[I + 1].Y);
    if First = 0 then First := Id;
    if Prev <> 0 then S.AddConstraint(ckCoincident, Prev, 2, Id, 1);
    Prev := Id;
  end;
  if Closed and (First <> 0) and (Prev <> First) then
    S.AddConstraint(ckCoincident, Prev, 2, First, 1);
  Result := First;
end;

function TCadSketchSession.EllipseAt(const C, M: TCadSnap; const W: TCadVec2): Integer;
var A, B, Ang, T: Double; U: TCadVec2; Pts: array of TCadVec2; I: Integer;
begin
  Result := 0;
  A := Dist2(C.P, M.P);
  if A < 1E-6 then
  begin
    LastMessage := 'Clique o fim do eixo maior longe do centro';
    Exit;
  end;
  U := V2((M.P.X - C.P.X) / A, (M.P.Y - C.P.Y) / A);
  B := Abs((W.X - C.P.X) * U.Y - (W.Y - C.P.Y) * U.X);
  if B < 1E-6 then
  begin
    LastMessage := 'Afaste o terceiro clique do eixo maior';
    Exit;
  end;
  Ang := ArcTan2(U.Y, U.X);
  SetLength(Pts, CAD_ELLIPSE_SEGMENTS + 1);
  for I := 0 to CAD_ELLIPSE_SEGMENTS do
  begin
    T := 2 * Pi * I / CAD_ELLIPSE_SEGMENTS;
    Pts[I] := V2(C.P.X + A * Cos(T) * Cos(Ang) - B * Sin(T) * Sin(Ang),
                 C.P.Y + A * Cos(T) * Sin(Ang) + B * Sin(T) * Cos(Ang));
  end;
  Pts[CAD_ELLIPSE_SEGMENTS] := Pts[0];
  Result := AddChain(FSketch, Pts, True);
  { eixos como linhas de construcao: ajudam a cotar e a alinhar }
  I := FSketch.AddLine(C.P.X - A * U.X, C.P.Y - A * U.Y, C.P.X + A * U.X, C.P.Y + A * U.Y, True);
  if (C.Ent <> 0) and (C.Pt > 0) then
    FSketch.AddConstraint(ckMidpoint, C.Ent, C.Pt, I, 0);
  FSketch.AddLine(C.P.X + B * U.Y, C.P.Y - B * U.X, C.P.X - B * U.Y, C.P.Y + B * U.X, True);
  Solve;
end;

function TCadSketchSession.PenStroke(const APoints: array of TCadVec2): Integer;
const NAMES: array[TCadPenKind] of string = ('linha', 'arco', 'círculo');
var
  P: array of TCadVec2; Shapes: TCadPenShapes; Closed, HasS, HasE: Boolean; S0, S1: TCadSnap; I, N, Before: Integer; T, Keep, Ang: Double;
  Ids, PA, PB: array of Integer; Tidy: array of Integer; U, W: TCadVec2; Count: array[TCadPenKind] of Integer; K: TCadPenKind; Box, Snug: Boolean;

  procedure Neat(AId: Integer);
  begin if AId > 0 then begin SetLength(Tidy, Length(Tidy) + 1); Tidy[High(Tidy)] := AId; end; end;

  { a ponta que ja existe ali perto }
  function Near_(const Q: TCadVec2; out S: TCadSnap): Boolean;
  begin
    Keep := PickTol; PickTol := 2.2 * Keep; S := Snap(Q, False); PickTol := Keep; Result := S.Ent <> 0;
  end;

begin
  Result := 0; LastMessage := ''; Before := FSketch.EntityCount; Tidy := nil;
  if Length(APoints) < 2 then Exit;
  SetLength(P, Length(APoints)); for I := 0 to High(P) do P[I] := APoints[I];
  Closed := CadPenCloses(P, PickTol); HasS := False; HasE := False;
  if not Closed then
  begin
    HasS := Near_(P[0], S0); HasE := Near_(P[High(P)], S1);
    { leva o traco inteiro ate as pontas: so a ponta faria um gancho }
    U := V2(0, 0); W := V2(0, 0);
    if HasS then U := V2(S0.P.X - P[0].X, S0.P.Y - P[0].Y); if HasE then W := V2(S1.P.X - P[High(P)].X, S1.P.Y - P[High(P)].Y);
    for I := 0 to High(P) do begin T := I / High(P); P[I] := V2(P[I].X + U.X * (1 - T) + W.X * T, P[I].Y + U.Y * (1 - T) + W.Y * T); end;
  end;
  if not CadPenShapes(P, PickTol, Shapes, Closed) then begin LastMessage := 'Traço curto demais'; Exit; end;
  N := Length(Shapes); SetLength(Ids, N); SetLength(PA, N); SetLength(PB, N); for K := Low(K) to High(K) do Count[K] := 0;
  for I := 0 to N - 1 do
    with Shapes[I] do
    begin
      Inc(Count[Kind]); PA[I] := 1; PB[I] := 2;
      case Kind of
        pkLine: Ids[I] := FSketch.AddLine(A.X, A.Y, B.X, B.Y);
        pkCircle: begin HasS := Near_(C, S0); Ids[I] := FSketch.AddCircle(C.X, C.Y, R); if HasS then Neat(FSketch.AddConstraint(ckCoincident, Ids[I], 1, S0.Ent, S0.Pt)); end;
        pkArc: if CCW then begin Ids[I] := FSketch.AddArc(C.X, C.Y, A.X, A.Y, B.X, B.Y); PA[I] := 2; PB[I] := 3; end
               else begin Ids[I] := FSketch.AddArc(C.X, C.Y, B.X, B.Y, A.X, A.Y); PA[I] := 3; PB[I] := 2; end;
      end;
    end;
  if Shapes[0].Kind <> pkCircle then
  begin
    for I := 1 to N - 1 do FSketch.AddConstraint(ckCoincident, Ids[I - 1], PB[I - 1], Ids[I], PA[I]);
    if Closed and (N > 1) then FSketch.AddConstraint(ckCoincident, Ids[N - 1], PB[N - 1], Ids[0], PA[0]);
    if HasS then Bind(Ids[0], PA[0], S0); if HasE then Bind(Ids[N - 1], PB[N - 1], S1);
    { curva lisa continua lisa quando uma medida muda }
    if N <= 24 then
      for I := 0 to N - 1 do
        if Shapes[I].Smooth and ((I > 0) or Closed) and ((Shapes[I].Kind = pkArc) or (Shapes[(I + N - 1) mod N].Kind = pkArc)) then
          Neat(FSketch.AddConstraint(ckTangent, Ids[(I + N - 1) mod N], 0, Ids[I], 0));
    { quase em pe ou deitada: em pe ou deitada. Quatro lados quase retos: retangulo }
    Box := Closed and (N = 4) and (Count[pkLine] = 4);
    if Box then for I := 0 to 3 do
    begin
      Ang := Abs(RadToDeg(ArcTan2(Shapes[I].B.Y - Shapes[I].A.Y, Shapes[I].B.X - Shapes[I].A.X))); while Ang > 45 do Ang := Abs(Ang - 90);
      if Ang > 16 then Box := False;
    end;
    for I := 0 to N - 1 do
      if Shapes[I].Kind = pkLine then
      begin
        U := V2(Shapes[I].B.X - Shapes[I].A.X, Shapes[I].B.Y - Shapes[I].A.Y); Ang := RadToDeg(ArcTan2(Min(Abs(U.X), Abs(U.Y)), Max(Abs(U.X), Abs(U.Y))));
        if Box or (Ang <= 8) then
          if Abs(U.X) > Abs(U.Y) then Neat(FSketch.AddConstraint(ckHorizontal, Ids[I], 0, 0, 0)) else Neat(FSketch.AddConstraint(ckVertical, Ids[I], 0, 0, 0));
      end;
  end;
  Solve;
  { o arrumado nao pode brigar com o que ja havia: sai de tras para a frente }
  Snug := LastSolve.Converged and not (LastSolve.Status in [ssOverDefined, ssConflict]);
  I := High(Tidy);
  while not Snug and (I >= 0) do
  begin
    FSketch.DeleteConstraint(Tidy[I]); Dec(I); Solve; Snug := LastSolve.Converged and not (LastSolve.Status in [ssOverDefined, ssConflict]);
  end;
  if ConstructionMode then MarkNewConstruction(Before);
  Result := N; ClearSelection;
  for K := Low(K) to High(K) do if Count[K] > 0 then begin if LastMessage <> '' then LastMessage := LastMessage + ', '; LastMessage := LastMessage + Format('%d %s', [Count[K], NAMES[K]]); if Count[K] > 1 then LastMessage := LastMessage + 's'; end;
  if Closed then LastMessage := LastMessage + ' (contorno fechado)';
end;

function TCadSketchSession.SplineThrough(const Pts: array of TCadSnap): Integer;
var
  N, I, K, Seg: Integer; Closed: Boolean; P: array of TCadVec2; Outp: array of TCadVec2;
  P0, P1, P2, P3: TCadVec2; T0, T1, T2, T3, T, A1x, A1y, A2x, A2y, A3x, A3y, B1x, B1y, B2x, B2y: Double;

  function Knot(Ti: Double; const A, B: TCadVec2): Double;
  begin
    Result := Ti + Max(Sqrt(Dist2(A, B)), 1E-6);   { centripeta: raiz da distancia }
  end;

  function Pt(Idx: Integer): TCadVec2;
  begin
    if Closed then Result := P[(Idx + N) mod N]
    else if Idx < 0 then Result := V2(2 * P[0].X - P[1].X, 2 * P[0].Y - P[1].Y)
    else if Idx >= N then Result := V2(2 * P[N - 1].X - P[N - 2].X, 2 * P[N - 1].Y - P[N - 2].Y)
    else Result := P[Idx];
  end;

begin
  Result := 0;
  N := Length(Pts);
  Closed := (N >= 4) and (Dist2(Pts[0].P, Pts[N - 1].P) < 1E-9);
  if Closed then Dec(N);
  if N < 2 then
  begin
    LastMessage := 'A spline precisa de pelo menos dois pontos';
    Exit;
  end;
  SetLength(P, N);
  for I := 0 to N - 1 do P[I] := Pts[I].P;
  if Closed then Seg := N else Seg := N - 1;
  SetLength(Outp, 0);
  Insert(P[0], Outp, Length(Outp));
  for I := 0 to Seg - 1 do
  begin
    P0 := Pt(I - 1); P1 := Pt(I); P2 := Pt(I + 1); P3 := Pt(I + 2);
    T0 := 0; T1 := Knot(T0, P0, P1); T2 := Knot(T1, P1, P2); T3 := Knot(T2, P2, P3);
    for K := 1 to CAD_SPLINE_SUBDIV do
    begin
      T := T1 + (T2 - T1) * K / CAD_SPLINE_SUBDIV;
      A1x := (T1 - T) / (T1 - T0) * P0.X + (T - T0) / (T1 - T0) * P1.X;
      A1y := (T1 - T) / (T1 - T0) * P0.Y + (T - T0) / (T1 - T0) * P1.Y;
      A2x := (T2 - T) / (T2 - T1) * P1.X + (T - T1) / (T2 - T1) * P2.X;
      A2y := (T2 - T) / (T2 - T1) * P1.Y + (T - T1) / (T2 - T1) * P2.Y;
      A3x := (T3 - T) / (T3 - T2) * P2.X + (T - T2) / (T3 - T2) * P3.X;
      A3y := (T3 - T) / (T3 - T2) * P2.Y + (T - T2) / (T3 - T2) * P3.Y;
      B1x := (T2 - T) / (T2 - T0) * A1x + (T - T0) / (T2 - T0) * A2x;
      B1y := (T2 - T) / (T2 - T0) * A1y + (T - T0) / (T2 - T0) * A2y;
      B2x := (T3 - T) / (T3 - T1) * A2x + (T - T1) / (T3 - T1) * A3x;
      B2y := (T3 - T) / (T3 - T1) * A2y + (T - T1) / (T3 - T1) * A3y;
      if K = CAD_SPLINE_SUBDIV then
        Insert(P2, Outp, Length(Outp))      { passa exatamente pelos pontos clicados }
      else
        Insert(V2((T2 - T) / (T2 - T1) * B1x + (T - T1) / (T2 - T1) * B2x,
                  (T2 - T) / (T2 - T1) * B1y + (T - T1) / (T2 - T1) * B2y), Outp, Length(Outp));
    end;
  end;
  Result := AddChain(FSketch, Outp, Closed);
  if Result = 0 then Exit;
  if not Closed then
  begin
    { pontas ligadas ao que foi capturado }
    Bind(Result, 1, Pts[0]);
    K := FSketch.Entity(FSketch.EntityCount - 1).Id;
    Bind(K, 2, Pts[High(Pts)]);
  end;
  Solve;
end;

{ ---------------- estender ---------------- }

function TCadSketchSession.ExtendPreview(const P: TCadVec2; out Line: TSketchEntity): Boolean;
var
  I, Best: Integer; E, O: TSketchEntity; D, BestD, T, BestT, L, Den, U, Bq, Cq, Disc, R, A, A0, A1: Double;
  FromP, Dir, Q: TCadVec2; AtEnd: Boolean; K: Integer; Roots: array[0..1] of Double;

  function AngleIn(Ang, S0, S1: Double): Boolean;
  begin
    while S1 < S0 do S1 := S1 + 2 * Pi;
    while Ang < S0 do Ang := Ang + 2 * Pi;
    Result := Ang <= S1 + 1E-9;
  end;

begin
  Result := False;
  Line := Default(TSketchEntity);
  Best := -1; BestD := MaxDouble;
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    E := FSketch.Entity(I);
    if (E.Kind <> seLine) or (E.SourceRef <> '') then Continue;
    D := DistToEntity(E, P);
    if (D <= PickTol) and (D < BestD) then begin Best := I; BestD := D; end;
  end;
  if Best < 0 then Exit;
  Line := FSketch.Entity(Best);
  AtEnd := Dist2(P, Line.P2) <= Dist2(P, Line.P1);
  if AtEnd then begin FromP := Line.P2; Dir := V2(Line.P2.X - Line.P1.X, Line.P2.Y - Line.P1.Y); end
  else begin FromP := Line.P1; Dir := V2(Line.P1.X - Line.P2.X, Line.P1.Y - Line.P2.Y); end;
  L := Sqrt(Dir.X * Dir.X + Dir.Y * Dir.Y);
  if L < 1E-9 then Exit;
  Dir := V2(Dir.X / L, Dir.Y / L);
  BestT := 1E300;
  for I := 0 to FSketch.EntityCount - 1 do
  begin
    if I = Best then Continue;
    O := FSketch.Entity(I);
    case O.Kind of
      seLine:
        begin
          Den := Dir.X * (O.P2.Y - O.P1.Y) - Dir.Y * (O.P2.X - O.P1.X);
          if Abs(Den) < 1E-12 then Continue;
          T := ((O.P1.X - FromP.X) * (O.P2.Y - O.P1.Y) - (O.P1.Y - FromP.Y) * (O.P2.X - O.P1.X)) / Den;
          U := ((O.P1.X - FromP.X) * Dir.Y - (O.P1.Y - FromP.Y) * Dir.X) / Den;
          if (T > 1E-6) and (U >= -1E-9) and (U <= 1 + 1E-9) and (T < BestT) then BestT := T;
        end;
      seCircle, seArc:
        begin
          R := O.Radius;
          if O.Kind = seArc then R := Dist2(O.P1, O.P2);
          Bq := 2 * ((FromP.X - O.P1.X) * Dir.X + (FromP.Y - O.P1.Y) * Dir.Y);
          Cq := Sqr(FromP.X - O.P1.X) + Sqr(FromP.Y - O.P1.Y) - R * R;
          Disc := Bq * Bq - 4 * Cq;
          if Disc < 0 then Continue;
          Roots[0] := (-Bq - Sqrt(Disc)) / 2;
          Roots[1] := (-Bq + Sqrt(Disc)) / 2;
          for K := 0 to 1 do
          begin
            T := Roots[K];
            if (T <= 1E-6) or (T >= BestT) then Continue;
            if O.Kind = seArc then
            begin
              Q := V2(FromP.X + Dir.X * T, FromP.Y + Dir.Y * T);
              A := ArcTan2(Q.Y - O.P1.Y, Q.X - O.P1.X);
              A0 := ArcTan2(O.P2.Y - O.P1.Y, O.P2.X - O.P1.X);
              A1 := ArcTan2(O.P3.Y - O.P1.Y, O.P3.X - O.P1.X);
              if not AngleIn(A, A0, A1) then Continue;
            end;
            BestT := T;
          end;
        end;
    end;
  end;
  if BestT >= 1E299 then Exit;
  Q := V2(FromP.X + Dir.X * BestT, FromP.Y + Dir.Y * BestT);
  if AtEnd then Line.P2 := Q else Line.P1 := Q;
  Result := True;
end;

function TCadSketchSession.ExtendAt(const P: TCadVec2): Boolean;
var Line, Old: TSketchEntity; Idx, I, Pt: Integer; C: TSketchConstraint;
begin
  Result := False;
  LastMessage := '';
  if not ExtendPreview(P, Line) then
  begin
    LastMessage := 'Clique perto da ponta de uma reta que encontre outra entidade se prolongada';
    Exit;
  end;
  Idx := FSketch.EntityIndex(Line.Id);
  Old := FSketch.Entity(Idx);
  if Dist2(Old.P1, Line.P1) > 1E-9 then Pt := 1 else Pt := 2;
  for I := 0 to FSketch.ConstraintCount - 1 do
  begin
    C := FSketch.Constraint(I);
    if (C.Kind = ckCoincident) and (((C.EntityA = Line.Id) and (C.PointA = Pt)) or
       ((C.EntityB = Line.Id) and (C.PointB = Pt))) then
    begin
      LastMessage := 'Essa ponta já está ligada a outra entidade';
      Exit;
    end;
  end;
  FSketch.SetEntity(Idx, Line);
  Solve;
  Result := True;
end;

{ ---------------- deslocar, espelhar, converter ---------------- }

function TCadSketchSession.OffsetSelection(D: Double): Boolean;
var
  I, J, Idx, Id: Integer; E, F: TSketchEntity; N: TCadVec2; L, R, Den, T: Double;
  Src, Dst: array of Integer; NewE: array of TSketchEntity;
begin
  Result := False;
  LastMessage := '';
  if Abs(D) < 1E-9 then
  begin
    LastMessage := 'A distância deve ser diferente de zero';
    Exit;
  end;
  SetLength(Src, 0); SetLength(NewE, 0);
  for I := 0 to High(Selection) do
  begin
    if Selection[I].Pt <> 0 then Continue;
    Idx := FSketch.EntityIndex(Selection[I].Ent);
    if Idx < 0 then Continue;
    E := FSketch.Entity(Idx);
    if E.Construction then Continue;
    F := E;
    case E.Kind of
      seLine:
        begin
          L := Dist2(E.P1, E.P2);
          if L < 1E-9 then Continue;
          N := V2(-(E.P2.Y - E.P1.Y) / L * D, (E.P2.X - E.P1.X) / L * D);
          F.P1 := V2(E.P1.X + N.X, E.P1.Y + N.Y);
          F.P2 := V2(E.P2.X + N.X, E.P2.Y + N.Y);
        end;
      seCircle:
        begin
          F.Radius := E.Radius + D;
          if F.Radius <= 1E-6 then Continue;
        end;
      seArc:
        begin
          R := Dist2(E.P1, E.P2);
          if R + D <= 1E-6 then Continue;
          F.P2 := V2(E.P1.X + (E.P2.X - E.P1.X) * (R + D) / R, E.P1.Y + (E.P2.Y - E.P1.Y) * (R + D) / R);
          F.P3 := V2(E.P1.X + (E.P3.X - E.P1.X) * (R + D) / R, E.P1.Y + (E.P3.Y - E.P1.Y) * (R + D) / R);
          F.Radius := R + D;
        end;
    else
      Continue;
    end;
    Insert(E.Id, Src, Length(Src));
    Insert(F, NewE, Length(NewE));
  end;
  if Length(NewE) = 0 then
  begin
    LastMessage := 'Selecione retas, arcos ou círculos para deslocar';
    Exit;
  end;
  { cantos: retas originais que se tocam viram retas deslocadas que se cruzam }
  for I := 0 to High(NewE) do
    for J := 0 to High(NewE) do
    begin
      if (I = J) or (NewE[I].Kind <> seLine) or (NewE[J].Kind <> seLine) then Continue;
      E := FSketch.Entity(FSketch.EntityIndex(Src[I]));
      F := FSketch.Entity(FSketch.EntityIndex(Src[J]));
      if Dist2(E.P2, F.P1) > 1E-6 then Continue;
      Den := (NewE[I].P2.X - NewE[I].P1.X) * (NewE[J].P2.Y - NewE[J].P1.Y) -
             (NewE[I].P2.Y - NewE[I].P1.Y) * (NewE[J].P2.X - NewE[J].P1.X);
      if Abs(Den) < 1E-12 then Continue;
      T := ((NewE[J].P1.X - NewE[I].P1.X) * (NewE[J].P2.Y - NewE[J].P1.Y) -
            (NewE[J].P1.Y - NewE[I].P1.Y) * (NewE[J].P2.X - NewE[J].P1.X)) / Den;
      NewE[I].P2 := V2(NewE[I].P1.X + (NewE[I].P2.X - NewE[I].P1.X) * T, NewE[I].P1.Y + (NewE[I].P2.Y - NewE[I].P1.Y) * T);
      NewE[J].P1 := NewE[I].P2;
    end;
  SetLength(Dst, Length(NewE));
  for I := 0 to High(NewE) do
  begin
    F := NewE[I];
    case F.Kind of
      seLine: Id := FSketch.AddLine(F.P1.X, F.P1.Y, F.P2.X, F.P2.Y);
      seCircle: Id := FSketch.AddCircle(F.P1.X, F.P1.Y, F.Radius);
    else
      Id := FSketch.AddArc(F.P1.X, F.P1.Y, F.P2.X, F.P2.Y, F.P3.X, F.P3.Y);
    end;
    Dst[I] := Id;
    if F.Kind = seLine then FSketch.AddConstraint(ckParallel, Src[I], 0, Id, 0)
    else FSketch.AddConstraint(ckConcentric, Src[I], 0, Id, 0);
  end;
  for I := 0 to High(NewE) do
    for J := 0 to High(NewE) do
      if (I <> J) and (NewE[I].Kind = seLine) and (NewE[J].Kind = seLine) and
         (Dist2(NewE[I].P2, NewE[J].P1) < 1E-6) then
        FSketch.AddConstraint(ckCoincident, Dst[I], 2, Dst[J], 1);
  OffsetDistance := D;
  ClearSelection;
  Solve;
  Result := True;
end;

function TCadSketchSession.MirrorSelection: Boolean;
var
  I, Idx, Axis, Id: Integer; E, A: TSketchEntity; L: Double; U, Q1, Q2, Q3: TCadVec2;
  Items: array of Integer;

  function Refl(const P: TCadVec2): TCadVec2;
  var T: Double;
  begin
    T := (P.X - A.P1.X) * U.X + (P.Y - A.P1.Y) * U.Y;
    Result := V2(2 * (A.P1.X + U.X * T) - P.X, 2 * (A.P1.Y + U.Y * T) - P.Y);
  end;

begin
  Result := False;
  LastMessage := '';
  Axis := 0;
  SetLength(Items, 0);
  { eixo: a linha de centro selecionada, senao a ultima reta selecionada }
  for I := High(Selection) downto 0 do
    if Selection[I].Pt = 0 then
    begin
      Idx := FSketch.EntityIndex(Selection[I].Ent);
      if (Idx >= 0) and (FSketch.Entity(Idx).Kind = seLine) and FSketch.Entity(Idx).Centerline then
      begin
        Axis := Selection[I].Ent;
        Break;
      end;
    end;
  if Axis = 0 then
    for I := High(Selection) downto 0 do
      if Selection[I].Pt = 0 then
      begin
        Idx := FSketch.EntityIndex(Selection[I].Ent);
        if (Idx >= 0) and (FSketch.Entity(Idx).Kind = seLine) then
        begin
          Axis := Selection[I].Ent;
          Break;
        end;
      end;
  if Axis = 0 then
  begin
    LastMessage := 'Selecione as entidades e, por último, a linha de centro (eixo do espelho)';
    Exit;
  end;
  A := FSketch.Entity(FSketch.EntityIndex(Axis));
  L := Dist2(A.P1, A.P2);
  if L < 1E-9 then Exit;
  U := V2((A.P2.X - A.P1.X) / L, (A.P2.Y - A.P1.Y) / L);
  for I := 0 to High(Selection) do
    if (Selection[I].Pt = 0) and (Selection[I].Ent <> Axis) then
      Insert(Selection[I].Ent, Items, Length(Items));
  if Length(Items) = 0 then
  begin
    LastMessage := 'Selecione o que espelhar além do eixo';
    Exit;
  end;
  for I := 0 to High(Items) do
  begin
    Idx := FSketch.EntityIndex(Items[I]);
    if Idx < 0 then Continue;
    E := FSketch.Entity(Idx);
    Q1 := Refl(E.P1); Q2 := Refl(E.P2); Q3 := Refl(E.P3);
    case E.Kind of
      sePoint:
        begin
          Id := FSketch.AddPoint(Q1.X, Q1.Y);
          FSketch.AddSymmetric(E.Id, 1, Id, 1, Axis);
        end;
      seLine:
        begin
          Id := FSketch.AddLine(Q1.X, Q1.Y, Q2.X, Q2.Y, E.Construction);
          FSketch.AddSymmetric(E.Id, 1, Id, 1, Axis);
          FSketch.AddSymmetric(E.Id, 2, Id, 2, Axis);
        end;
      seCircle:
        begin
          Id := FSketch.AddCircle(Q1.X, Q1.Y, E.Radius);
          FSketch.AddSymmetric(E.Id, 1, Id, 1, Axis);
          FSketch.AddConstraint(ckEqual, E.Id, 0, Id, 0);
        end;
      seArc:
        begin
          { espelhar inverte o sentido: o fim vira o inicio }
          Id := FSketch.AddArc(Q1.X, Q1.Y, Q3.X, Q3.Y, Q2.X, Q2.Y);
          FSketch.AddSymmetric(E.Id, 1, Id, 1, Axis);
          FSketch.AddSymmetric(E.Id, 2, Id, 3, Axis);
          FSketch.AddSymmetric(E.Id, 3, Id, 2, Axis);
        end;
    end;
  end;
  ClearSelection;
  Solve;
  Result := True;
end;

function TCadSketchSession.ConvertFrom(ASource: TCadSketch; AOnlyIds: array of Integer): Integer;
var I, J, Id: Integer; E: TSketchEntity; Use: Boolean;
begin
  Result := 0;
  LastMessage := '';
  if (ASource = nil) or (ASource = FSketch) then Exit;
  if ASource.PlaneRef <> FSketch.PlaneRef then
  begin
    LastMessage := 'O outro esboço está em outro plano';
    Exit;
  end;
  for I := 0 to ASource.EntityCount - 1 do
  begin
    E := ASource.Entity(I);
    if E.Construction or (E.SourceRef <> '') then Continue;
    Use := Length(AOnlyIds) = 0;
    for J := 0 to High(AOnlyIds) do Use := Use or (AOnlyIds[J] = E.Id);
    if not Use then Continue;
    case E.Kind of
      sePoint: Id := FSketch.AddPoint(E.P1.X, E.P1.Y);
      seLine: Id := FSketch.AddLine(E.P1.X, E.P1.Y, E.P2.X, E.P2.Y);
      seCircle: Id := FSketch.AddCircle(E.P1.X, E.P1.Y, E.Radius);
      seArc: Id := FSketch.AddArc(E.P1.X, E.P1.Y, E.P2.X, E.P2.Y, E.P3.X, E.P3.Y);
    else
      Continue;
    end;
    { como no SolidWorks: a copia fica presa no lugar (relacao Fixa) }
    FSketch.AddFixed(Id, 0);
    Inc(Result);
  end;
  if Result > 0 then Solve
  else LastMessage := 'Nada para converter';
end;

end.
