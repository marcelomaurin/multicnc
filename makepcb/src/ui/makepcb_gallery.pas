unit makepcb_gallery;

{ Galeria de componentes do MakePCB (como o "PCB Component Gallery" do
  PCB Wizard): miniaturas em duas colunas, filtradas por categoria e por
  texto. As miniaturas sao desenhadas pelo proprio renderizador da placa,
  na vista Mundo real, e guardadas em cache. Clique escolhe o footprint. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics, Forms,
  makepcb_model, makepcb_library, makepcb_render;

type
  TMPPickEvent = procedure(Sender: TObject; FP: TMPFootprint) of object;

  TMPGallery = class(TCustomControl)
  private
    FLib: TMPLibrary;
    FItems: TList;
    FCategory, FFilter: string;
    FSelected, FHot: Integer;
    FCache: array of TBitmap;
    FCacheFP: TList;
    FRender: TMPRenderer;
    FOnPick: TMPPickEvent;
    FCols: Integer;
    FGrouped: Boolean;
    FTiles: array of TRect;
    FHeadText: array of string;
    FHeadTop: array of Integer;
    FHeadCount: array of Integer;
    FContentH: Integer;
    FCollapsible: Boolean;
    FExpanded: TStringList;     { grupos abertos no modo acordeao }
    FHotHead: Integer;
    procedure SetCollapsible(AValue: Boolean);
    function HeadAt(X, Y: Integer): Integer;
    function GroupOpen(const Cat: string): Boolean;
    procedure Relayout;
    procedure Rebuild;
    procedure Layout;
    procedure SetGrouped(AValue: Boolean);
    procedure SetCategory(const AValue: string);
    procedure SetFilter(const AValue: string);
    procedure SetLib(AValue: TMPLibrary);
    function TileRect(I: Integer): TRect;
    function IndexAt(X, Y: Integer): Integer;
    function Thumb(FP: TMPFootprint): TBitmap;
    function GetSelectedFootprint: TMPFootprint;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function NeededHeight: Integer;
    procedure ClearSelection;
    { refaz miniaturas e lista (footprint editado ou biblioteca mudou) }
    procedure Reload;
    property Lib: TMPLibrary read FLib write SetLib;
    property Category: string read FCategory write SetCategory;
    property Filter: string read FFilter write SetFilter;
    { agrupa as miniaturas por categoria, com um titulo por grupo }
    property Grouped: Boolean read FGrouped write SetGrouped;
    { com Grouped: cada grupo vira uma faixa que abre e fecha (acordeao);
      todos comecam fechados; com texto na busca os grupos com resultado abrem }
    property Collapsible: Boolean read FCollapsible write SetCollapsible;
    procedure ToggleGroup(const Cat: string);
    procedure ExpandAll(AOpen: Boolean);
    property SelectedFootprint: TMPFootprint read GetSelectedFootprint;
    property OnPick: TMPPickEvent read FOnPick write FOnPick;
  end;

{ itens de uma lista de grupos: 'Todos os grupos (N)' e 'Grupo (n)' }
procedure MPCategoryCaptions(Lib: TMPLibrary; Into: TStrings);
{ nome do grupo para exibir (com acentos); a categoria guardada nao muda }
function MPCategoryTitle(const Cat: string): string;
{ categoria do item Index dessa lista ('' = todos) }
function MPCategoryAt(Lib: TMPLibrary; Index: Integer): string;

implementation

uses LazUTF8, multisuite_controls;

function MPCategoryTitle(const Cat: string): string;
const
  RAW: array[0..10] of string = ('Protecao', 'Memorias', 'Modulos', 'Logica e flip-flops',
    'Reguladores e alimentacao', 'Drivers e potencia', 'Interface e comunicacao',
    'Processadores e perifericos', 'Soquetes e barras femea', 'Conversores AD/DA', 'Circuitos integrados');
  NICE: array[0..10] of string = ('Proteção', 'Memórias', 'Módulos', 'Lógica e flip-flops',
    'Reguladores e alimentação', 'Drivers e potência', 'Interface e comunicação',
    'Processadores e periféricos', 'Soquetes e barras fêmea', 'Conversores A/D e D/A', 'CIs genéricos');
var
  I: Integer;
begin
  for I := 0 to High(RAW) do
    if SameText(Cat, RAW[I]) then Exit(NICE[I]);
  Result := Cat;
end;

procedure MPCategoryCaptions(Lib: TMPLibrary; Into: TStrings);
var
  I, J, N: Integer;
begin
  Into.BeginUpdate;
  try
    Into.Clear;
    if Lib = nil then Exit;
    Into.Add(Format('Todos os grupos (%d)', [Lib.Count]));
    for I := 0 to Lib.Categories.Count - 1 do
    begin
      N := 0;
      for J := 0 to Lib.Count - 1 do
        if SameText(Lib.Item(J).Category, Lib.Categories[I]) then Inc(N);
      Into.Add(Format('%s (%d)', [MPCategoryTitle(Lib.Categories[I]), N]));
    end;
  finally
    Into.EndUpdate;
  end;
end;

function MPCategoryAt(Lib: TMPLibrary; Index: Integer): string;
begin
  if (Lib = nil) or (Index < 1) or (Index > Lib.Categories.Count) then Result := ''
  else Result := Lib.Categories[Index - 1];
end;

const
  TILE_H = 104;
  GAP = 8;
  HEAD_H = 26;
  ACC_H = 38;      { faixa do grupo no modo acordeao }

constructor TMPGallery.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TList.Create;
  FCacheFP := TList.Create;
  FRender := TMPRenderer.Create;
  FSelected := -1; FHot := -1;
  FCols := 2;
  FExpanded := TStringList.Create;
  FExpanded.CaseSensitive := False;
  FHotHead := -1;
  Color := clSuiteCard;
  DoubleBuffered := True;
end;

destructor TMPGallery.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FCache) do FCache[I].Free;
  FCacheFP.Free;
  FExpanded.Free;
  FItems.Free;
  FRender.Free;
  inherited Destroy;
end;

procedure TMPGallery.SetLib(AValue: TMPLibrary);
begin
  FLib := AValue;
  Rebuild;
end;

procedure TMPGallery.SetCategory(const AValue: string);
begin
  FCategory := AValue;
  Rebuild;
end;

procedure TMPGallery.SetFilter(const AValue: string);
begin
  FFilter := AValue;
  Rebuild;
end;

procedure TMPGallery.SetGrouped(AValue: Boolean);
begin
  if FGrouped = AValue then Exit;
  FGrouped := AValue;
  Rebuild;
end;

procedure TMPGallery.SetCollapsible(AValue: Boolean);
begin
  if FCollapsible = AValue then Exit;
  FCollapsible := AValue;
  Rebuild;
end;

function TMPGallery.GroupOpen(const Cat: string): Boolean;
begin
  Result := (not FCollapsible) or (Trim(FFilter) <> '') or (FExpanded.IndexOf(Cat) >= 0);
end;

procedure TMPGallery.ToggleGroup(const Cat: string);
var
  I: Integer;
begin
  I := FExpanded.IndexOf(Cat);
  if I >= 0 then FExpanded.Delete(I) else FExpanded.Add(Cat);
  Relayout;
end;

procedure TMPGallery.ExpandAll(AOpen: Boolean);
var
  I: Integer;
begin
  FExpanded.Clear;
  if AOpen and (FLib <> nil) then
    for I := 0 to FLib.Categories.Count - 1 do FExpanded.Add(FLib.Categories[I]);
  Relayout;
end;

procedure TMPGallery.Relayout;
begin
  FHot := -1; FHotHead := -1;
  Layout;
  Height := NeededHeight;
  Invalidate;
end;

function TMPGallery.HeadAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if not (FCollapsible and FGrouped and (FCategory = '')) then Exit;
  for I := 0 to High(FHeadTop) do
    if (Y >= FHeadTop[I]) and (Y < FHeadTop[I] + ACC_H) and (X >= 0) and (X < ClientWidth) then Exit(I);
end;

procedure TMPGallery.Rebuild;
var
  I, C: Integer;
  FP: TMPFootprint;
  F: string;
  Found, Sorted: TList;
begin
  FItems.Clear;
  FSelected := -1; FHot := -1;
  if FLib <> nil then
  begin
    F := LowerCase(Trim(FFilter));
    for I := 0 to FLib.Count - 1 do
    begin
      FP := FLib.Item(I);
      if (FCategory <> '') and not SameText(FP.Category, FCategory) then Continue;
      if (F <> '') and (Pos(F, LowerCase(FP.Name + ' ' + FP.Description + ' ' + FP.DefaultValue)) = 0) then Continue;
      FItems.Add(FP);
    end;
    { agrupado: reordena na ordem das categorias da biblioteca }
    if FGrouped and (FCategory = '') then
    begin
      Found := TList.Create;
      Sorted := TList.Create;
      try
        Found.Assign(FItems);
        for C := 0 to FLib.Categories.Count - 1 do
          for I := 0 to Found.Count - 1 do
            if (Found[I] <> nil) and SameText(TMPFootprint(Found[I]).Category, FLib.Categories[C]) then
            begin
              Sorted.Add(Found[I]);
              Found[I] := nil;
            end;
        for I := 0 to Found.Count - 1 do
          if Found[I] <> nil then Sorted.Add(Found[I]);
        FItems.Assign(Sorted);
      finally
        Sorted.Free;
        Found.Free;
      end;
    end;
  end;
  Layout;
  Height := NeededHeight;
  Invalidate;
end;

procedure TMPGallery.Layout;
var
  I, W, Col, Y, N: Integer;
  Cat, Last: string;
  Heads, Acc, Open: Boolean;
begin
  W := (ClientWidth - GAP * (FCols + 1)) div FCols;
  Heads := FGrouped and (FCategory = '');
  Acc := Heads and FCollapsible;
  SetLength(FTiles, FItems.Count);
  SetLength(FHeadText, 0);
  SetLength(FHeadTop, 0);
  SetLength(FHeadCount, 0);
  Col := 0; Last := #0; Open := True;
  if Acc then Y := 0 else Y := GAP;
  for I := 0 to FItems.Count - 1 do
  begin
    Cat := TMPFootprint(FItems[I]).Category;
    if Heads and ((I = 0) or not SameText(Cat, Last)) then
    begin
      if Col > 0 then begin Col := 0; Inc(Y, TILE_H + GAP); end;
      N := Length(FHeadText);
      SetLength(FHeadText, N + 1); SetLength(FHeadTop, N + 1); SetLength(FHeadCount, N + 1);
      FHeadText[N] := Cat; FHeadTop[N] := Y; FHeadCount[N] := 0;
      if Acc then
      begin
        Inc(Y, ACC_H);
        Open := GroupOpen(Cat);
        if Open then Inc(Y, GAP);
      end
      else Inc(Y, HEAD_H);
      Last := Cat;
    end;
    if Heads then Inc(FHeadCount[High(FHeadCount)]);
    if Acc and not Open then
    begin
      FTiles[I] := Rect(0, 0, 0, 0);    { grupo fechado: miniatura oculta }
      Continue;
    end;
    FTiles[I] := Rect(GAP + Col * (W + GAP), Y, GAP + Col * (W + GAP) + W, Y + TILE_H);
    Inc(Col);
    if Col = FCols then begin Col := 0; Inc(Y, TILE_H + GAP); end;
  end;
  if Col > 0 then Inc(Y, TILE_H + GAP);
  FContentH := Y;
end;

function TMPGallery.NeededHeight: Integer;
begin
  Result := Max(FContentH, 40);
end;

function TMPGallery.TileRect(I: Integer): TRect;
begin
  if (I >= 0) and (I <= High(FTiles)) then Result := FTiles[I]
  else Result := Rect(0, 0, 0, 0);
end;

function TMPGallery.IndexAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    if PtInRect(TileRect(I), Point(X, Y)) then Exit(I);
  Result := -1;
end;

function TMPGallery.Thumb(FP: TMPFootprint): TBitmap;
var
  I: Integer;
  W: Integer;
begin
  W := Max(40, (ClientWidth - GAP * (FCols + 1)) div FCols - 8);
  I := FCacheFP.IndexOf(FP);
  if (I >= 0) and (FCache[I].Width = W) then Exit(FCache[I]);
  if I < 0 then
  begin
    I := FCacheFP.Add(FP);
    SetLength(FCache, FCacheFP.Count);
    FCache[I] := TBitmap.Create;
  end;
  Result := FCache[I];
  Result.SetSize(W, TILE_H - 30);
  FRender.PaintFootprint(Result.Canvas, FP, Rect(0, 0, W, TILE_H - 30), vmRealWorld);
end;

procedure TMPGallery.Paint;
var
  I: Integer;
  R: TRect;
  FP: TMPFootprint;
  S: string;
  Open: Boolean;
  K: Integer;
begin
  Canvas.Brush.Color := clSuiteCard;
  Canvas.FillRect(ClientRect);
  Canvas.Font.Name := SUITE_FONT;
  if FCollapsible and FGrouped and (FCategory = '') then
    for I := 0 to High(FHeadText) do
    begin
      { faixa do grupo, como um acordeao: nome, quantidade e seta }
      R := Rect(0, FHeadTop[I], ClientWidth, FHeadTop[I] + ACC_H);
      Open := GroupOpen(FHeadText[I]);
      if Open then Canvas.Brush.Color := TColor($FFF1E3)
      else if I = FHotHead then Canvas.Brush.Color := TColor($FBF8F6)
      else Canvas.Brush.Color := clSuiteCard;
      Canvas.Pen.Style := psClear;
      Canvas.FillRect(R);
      Canvas.Pen.Style := psSolid;
      Canvas.Pen.Width := 1;
      Canvas.Pen.Color := clSuiteBorder;
      Canvas.Line(0, R.Bottom - 1, ClientWidth, R.Bottom - 1);
      if Open then
      begin
        Canvas.Brush.Color := clSuitePrimary;
        Canvas.FillRect(Rect(0, R.Top, 4, R.Bottom - 1));
      end;
      Canvas.Brush.Style := bsClear;
      Canvas.Font.Size := 10;
      Canvas.Font.Style := [fsBold];
      if Open then Canvas.Font.Color := clSuitePrimary else Canvas.Font.Color := clSuiteText;
      S := MPCategoryTitle(FHeadText[I]);
      Canvas.TextOut(12, R.Top + (ACC_H - Canvas.TextHeight(S)) div 2, S);
      K := 12 + Canvas.TextWidth(S) + 8;    { medido na fonte do titulo }
      Canvas.Font.Style := [];
      Canvas.Font.Size := 9;
      Canvas.Font.Color := clSuiteMuted;
      Canvas.TextOut(K, R.Top + (ACC_H - Canvas.TextHeight('0')) div 2,
        '(' + IntToStr(FHeadCount[I]) + ')');
      { seta: para baixo fechado, para cima aberto }
      if Open then Canvas.Pen.Color := clSuitePrimary else Canvas.Pen.Color := clSuiteText;
      Canvas.Pen.Width := 2;
      if Open then
      begin
        Canvas.Line(ClientWidth - 24, R.Top + ACC_H div 2 + 3, ClientWidth - 18, R.Top + ACC_H div 2 - 3);
        Canvas.Line(ClientWidth - 18, R.Top + ACC_H div 2 - 3, ClientWidth - 12, R.Top + ACC_H div 2 + 3);
      end
      else
      begin
        Canvas.Line(ClientWidth - 24, R.Top + ACC_H div 2 - 3, ClientWidth - 18, R.Top + ACC_H div 2 + 3);
        Canvas.Line(ClientWidth - 18, R.Top + ACC_H div 2 + 3, ClientWidth - 12, R.Top + ACC_H div 2 - 3);
      end;
      Canvas.Pen.Width := 1;
      Canvas.Brush.Style := bsSolid;
    end
  else
  for I := 0 to High(FHeadText) do
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Size := 9;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := clSuiteMuted;
    Canvas.TextOut(GAP, FHeadTop[I] + 3, UTF8UpperCase(MPCategoryTitle(FHeadText[I])));
    Canvas.Pen.Width := 1;
    Canvas.Pen.Color := clSuiteBorder;
    Canvas.Line(GAP, FHeadTop[I] + HEAD_H - 5, ClientWidth - GAP, FHeadTop[I] + HEAD_H - 5);
    Canvas.Brush.Style := bsSolid;
  end;
  for I := 0 to FItems.Count - 1 do
  begin
    FP := TMPFootprint(FItems[I]);
    R := TileRect(I);
    if R.Right <= R.Left then Continue;   { grupo fechado }
    Canvas.Pen.Width := 1;
    if I = FSelected then
    begin
      Canvas.Brush.Color := TColor($FFF1E3);
      Canvas.Pen.Color := clSuitePrimary;
      Canvas.Pen.Width := 2;
    end
    else if I = FHot then
    begin
      Canvas.Brush.Color := TColor($FBF8F6);
      Canvas.Pen.Color := clSuitePrimary;
    end
    else
    begin
      Canvas.Brush.Color := TColor($FBF8F6);
      Canvas.Pen.Color := clSuiteBorder;
    end;
    Canvas.RoundRect(R, 10, 10);
    Canvas.Draw(R.Left + 4, R.Top + 4, Thumb(FP));
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Size := 8;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := clSuiteText;
    S := FP.Name;
    while (Canvas.TextWidth(S) > R.Right - R.Left - 8) and (Length(S) > 3) do
      S := Copy(S, 1, Length(S) - 2) + '.';
    Canvas.TextOut(R.Left + (R.Right - R.Left - Canvas.TextWidth(S)) div 2, R.Bottom - 24, S);
    Canvas.Font.Style := [];
    Canvas.Font.Size := 7;
    Canvas.Font.Color := clSuiteMuted;
    S := FP.DefaultValue;
    if S = '' then S := FP.Category;
    Canvas.TextOut(R.Left + (R.Right - R.Left - Canvas.TextWidth(S)) div 2, R.Bottom - 12, S);
    Canvas.Brush.Style := bsSolid;
  end;
  if FItems.Count = 0 then
  begin
    Canvas.Font.Color := clSuiteMuted;
    Canvas.TextOut(GAP, GAP, 'Nenhum componente.');
  end;
end;

procedure TMPGallery.Resize;
begin
  inherited Resize;
  Layout;
  Invalidate;
end;

procedure TMPGallery.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  I := HeadAt(X, Y);
  if I >= 0 then
  begin
    if Trim(FFilter) = '' then ToggleGroup(FHeadText[I]);
    Exit;
  end;
  I := IndexAt(X, Y);
  if I < 0 then Exit;
  FSelected := I;
  Invalidate;
  if Assigned(FOnPick) then FOnPick(Self, TMPFootprint(FItems[I]));
end;

procedure TMPGallery.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  I := HeadAt(X, Y);
  if I <> FHotHead then
  begin
    FHotHead := I;
    if I >= 0 then Cursor := crHandPoint else Cursor := crDefault;
    Invalidate;
  end;
  I := IndexAt(X, Y);
  if I <> FHot then
  begin
    FHot := I;
    if I >= 0 then Hint := TMPFootprint(FItems[I]).Description else Hint := '';
    Invalidate;
  end;
end;

procedure TMPGallery.MouseLeave;
begin
  inherited MouseLeave;
  FHot := -1;
  FHotHead := -1;
  Invalidate;
end;

procedure TMPGallery.Reload;
var
  I: Integer;
begin
  for I := 0 to High(FCache) do FCache[I].Free;
  SetLength(FCache, 0);
  FCacheFP.Clear;
  Rebuild;
end;

procedure TMPGallery.ClearSelection;
begin
  FSelected := -1;
  Invalidate;
end;

function TMPGallery.GetSelectedFootprint: TMPFootprint;
begin
  if (FSelected >= 0) and (FSelected < FItems.Count) then Result := TMPFootprint(FItems[FSelected])
  else Result := nil;
end;

end.
