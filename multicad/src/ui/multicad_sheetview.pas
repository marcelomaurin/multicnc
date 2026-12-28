unit multicad_sheetview;

{ MultiCAD - Tela interativa da folha de desenho 2D (CAD1).
  Suporta pan (botao do meio), zoom no cursor (roda), F para enquadrar,
  selecao e arraste de vistas com linhas de alinhamento, e colocacao de novas
  vistas. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, LCLType, LCLIntf,
  multicad_sheet, multicad_drawing;

type
  TCadSheetSelectEvent = procedure(Sender: TObject; ViewId: Integer) of object;
  TCadSheetPlaceEvent = procedure(Sender: TObject; SheetX, SheetY: Double) of object;
  TCadSheetToolMode = (stmSelect, stmPlaceView, stmSectionStart, stmSectionEnd, stmSectionPlace,
    stmDetailCenter, stmDetailRadius, stmDetailPlace,
    stmDimP1, stmDimP2, stmDimOffset, stmGeomTol, stmFinish);
  TCadSheetSectionEvent = procedure(Sender: TObject; ViewId: Integer;
    X1, Y1, X2, Y2, TargetX, TargetY: Double) of object;
  TCadSheetDetailEvent = procedure(Sender: TObject; ViewId: Integer;
    CX, CY, Radius, TargetX, TargetY: Double) of object;
  TCadSheetDimEvent = procedure(Sender: TObject; ViewId: Integer;
    X1, Y1, X2, Y2, OffsetMM: Double) of object;
  TCadSheetPointEvent = procedure(Sender: TObject; ViewId: Integer;
    SX, SY: Double) of object;

  TCadSheetCanvas = class(TCustomControl)
  private
    FSheet: TCadSheet;
    FDrawing: TCadDrawing;
    FZoom: Double;              { pixels por mm }
    FOffsetX, FOffsetY: Double; { canto superior-esquerdo da folha na tela }
    FSelectedViewId: Integer;
    FSelectedDimId: Integer;
    FSelectedGeomTolId: Integer;
    FSelectedFinishId: Integer;
    FToolMode: TCadSheetToolMode;
    FPlacingKind: TCadDrawViewKind;
    FToolViewId: Integer;
    FToolX1, FToolY1, FToolX2, FToolY2, FToolCurX, FToolCurY: Double;
    FSnapped: Boolean;
    FPanning: Boolean;
    FDraggingView: Boolean;
    FDraggingDim: Boolean;
    FDragUndoPushed: Boolean;
    FLastMX, FLastMY: Integer;
    FDragStartViewX, FDragStartViewY: Double;
    FDragStartSheetX, FDragStartSheetY: Double;
    FOnSelectView: TCadSheetSelectEvent;
    FOnSelectAnnotation: TNotifyEvent;
    FOnBeforeChange: TNotifyEvent;
    FOnDragMove: TNotifyEvent;
    FOnChanged: TNotifyEvent;
    FOnPlaceView: TCadSheetPlaceEvent;
    FOnSectionCreate: TCadSheetSectionEvent;
    FOnDetailCreate: TCadSheetDetailEvent;
    FOnDimCreate: TCadSheetDimEvent;
    FOnGeomTolCreate: TCadSheetPointEvent;
    FOnFinishCreate: TCadSheetPointEvent;
    FOnToolStatus: TNotifyEvent;
    FOnZoomChanged: TNotifyEvent;
    procedure ScreenToSheet(PX, PY: Integer; out SX, SY: Double);
    function SnapToCenter(var SX, SY: Double): Boolean;
    function SnapToViewPoint(var SX, SY: Double): Boolean;
    function HitTestAnnotation(SX, SY: Double; out ADimId, AGeomId, AFinId: Integer): Boolean;
    procedure SetSelectedViewId(AId: Integer);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetData(ASheet: TCadSheet; ADrawing: TCadDrawing);
    procedure FitToView;
    procedure SheetToScreen(SX, SY: Double; out PX, PY: Integer);
    procedure TestMouseDown(Button: TMouseButton; X, Y: Integer);
    procedure TestMouseMove(X, Y: Integer);
    procedure TestMouseUp(Button: TMouseButton; X, Y: Integer);
    procedure BeginPlaceView(AKind: TCadDrawViewKind);
    procedure BeginSectionTool;
    procedure BeginDetailTool;
    procedure BeginDimTool;
    procedure BeginGeomTolTool;
    procedure BeginFinishTool;
    procedure CancelPlaceView;
    procedure ClearAnnotationSelection;
    function IsPlacing: Boolean;
    function ZoomPercent: Integer;
    property ToolMode: TCadSheetToolMode read FToolMode;
    property SelectedViewId: Integer read FSelectedViewId write SetSelectedViewId;
    property SelectedDimId: Integer read FSelectedDimId write FSelectedDimId;
    property SelectedGeomTolId: Integer read FSelectedGeomTolId write FSelectedGeomTolId;
    property SelectedFinishId: Integer read FSelectedFinishId write FSelectedFinishId;
    property PlacingKind: TCadDrawViewKind read FPlacingKind;
    property OnSelectView: TCadSheetSelectEvent read FOnSelectView write FOnSelectView;
    property OnSelectAnnotation: TNotifyEvent read FOnSelectAnnotation write FOnSelectAnnotation;
    property OnBeforeChange: TNotifyEvent read FOnBeforeChange write FOnBeforeChange;
    property OnDragMove: TNotifyEvent read FOnDragMove write FOnDragMove;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    property OnPlaceView: TCadSheetPlaceEvent read FOnPlaceView write FOnPlaceView;
    property OnSectionCreate: TCadSheetSectionEvent read FOnSectionCreate write FOnSectionCreate;
    property OnDetailCreate: TCadSheetDetailEvent read FOnDetailCreate write FOnDetailCreate;
    property OnDimCreate: TCadSheetDimEvent read FOnDimCreate write FOnDimCreate;
    property OnGeomTolCreate: TCadSheetPointEvent read FOnGeomTolCreate write FOnGeomTolCreate;
    property OnFinishCreate: TCadSheetPointEvent read FOnFinishCreate write FOnFinishCreate;
    property OnToolStatus: TNotifyEvent read FOnToolStatus write FOnToolStatus;
    property OnZoomChanged: TNotifyEvent read FOnZoomChanged write FOnZoomChanged;
  end;

implementation

constructor TCadSheetCanvas.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
  TabStop := True;
  FZoom := 2.5;
  FOffsetX := 30;
  FOffsetY := 20;
end;

procedure TCadSheetCanvas.SetData(ASheet: TCadSheet; ADrawing: TCadDrawing);
begin
  FSheet := ASheet;
  FDrawing := ADrawing;
  Invalidate;
end;

procedure TCadSheetCanvas.SetSelectedViewId(AId: Integer);
begin
  if FSelectedViewId <> AId then
  begin
    FSelectedViewId := AId;
    Invalidate;
  end;
end;

procedure TCadSheetCanvas.FitToView;
var
  W, H, ZX, ZY: Double;
begin
  if (FDrawing = nil) or (FDrawing.Width <= 0) or (FDrawing.Height <= 0) then Exit;
  if (ClientWidth < 40) or (ClientHeight < 40) then Exit;
  W := FDrawing.Width;
  H := FDrawing.Height;
  ZX := (ClientWidth - 48) / W;
  ZY := (ClientHeight - 48) / H;
  FZoom := Max(0.3, Min(20.0, Min(ZX, ZY)));
  FOffsetX := (ClientWidth - W * FZoom) * 0.5;
  FOffsetY := (ClientHeight - H * FZoom) * 0.5;
  if Assigned(FOnZoomChanged) then FOnZoomChanged(Self);
  Invalidate;
end;

function TCadSheetCanvas.ZoomPercent: Integer;
begin
  { 3.78 px/mm ~ 96 DPI = 100% aproximado }
  Result := Max(10, Round(FZoom / 3.78 * 100));
end;

function TCadSheetCanvas.IsPlacing: Boolean;
begin
  Result := FToolMode <> stmSelect;
end;

procedure TCadSheetCanvas.BeginPlaceView(AKind: TCadDrawViewKind);
begin
  FToolMode := stmPlaceView;
  FPlacingKind := AKind;
  Cursor := crCross;
end;

procedure TCadSheetCanvas.BeginSectionTool;
begin
  FToolMode := stmSectionStart;
  Cursor := crCross;
  if Assigned(FOnToolStatus) then FOnToolStatus(Self);
end;

procedure TCadSheetCanvas.BeginDetailTool;
begin
  FToolMode := stmDetailCenter;
  Cursor := crCross;
  if Assigned(FOnToolStatus) then FOnToolStatus(Self);
end;

procedure TCadSheetCanvas.BeginDimTool;
begin
  FToolMode := stmDimP1;
  Cursor := crCross;
  if Assigned(FOnToolStatus) then FOnToolStatus(Self);
end;

procedure TCadSheetCanvas.BeginGeomTolTool;
begin
  FToolMode := stmGeomTol;
  Cursor := crCross;
  if Assigned(FOnToolStatus) then FOnToolStatus(Self);
end;

procedure TCadSheetCanvas.BeginFinishTool;
begin
  FToolMode := stmFinish;
  Cursor := crCross;
  if Assigned(FOnToolStatus) then FOnToolStatus(Self);
end;

procedure TCadSheetCanvas.ClearAnnotationSelection;
begin
  FSelectedDimId := 0;
  FSelectedGeomTolId := 0;
  FSelectedFinishId := 0;
  Invalidate;
end;

procedure TCadSheetCanvas.TestMouseDown(Button: TMouseButton; X, Y: Integer);
begin
  MouseDown(Button, [], X, Y);
end;

procedure TCadSheetCanvas.TestMouseMove(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure TCadSheetCanvas.TestMouseUp(Button: TMouseButton; X, Y: Integer);
begin
  MouseUp(Button, [], X, Y);
end;

procedure TCadSheetCanvas.CancelPlaceView;
begin
  FToolMode := stmSelect;
  Cursor := crDefault;
  Invalidate;
end;

procedure TCadSheetCanvas.SheetToScreen(SX, SY: Double; out PX, PY: Integer);
var
  H: Double;
begin
  if FDrawing <> nil then H := FDrawing.Height else H := 210;
  PX := Round(FOffsetX + SX * FZoom);
  PY := Round(FOffsetY + (H - SY) * FZoom);
end;

procedure TCadSheetCanvas.ScreenToSheet(PX, PY: Integer; out SX, SY: Double);
var
  H: Double;
begin
  if FDrawing <> nil then H := FDrawing.Height else H := 210;
  if FZoom <= 0.01 then Exit;
  SX := (PX - FOffsetX) / FZoom;
  SY := H - (PY - FOffsetY) / FZoom;
end;

function TCadSheetCanvas.SnapToCenter(var SX, SY: Double): Boolean;
var
  I, J: Integer;
  Tol, BestD, CX, CY, D: Double;
  L1, L2: TCadDrawLine;
  DX1, DY1, DX2, DY2, Den, T, U: Double;
begin
  Result := False;
  if FDrawing = nil then Exit;
  Tol := 6.0 / Max(0.5, FZoom);
  BestD := Tol;
  for I := 0 to High(FDrawing.Lines) - 1 do
  begin
    L1 := FDrawing.Lines[I];
    if L1.Layer <> 'CENTRO' then Continue;
    DX1 := L1.X2 - L1.X1; DY1 := L1.Y2 - L1.Y1;
    for J := I + 1 to High(FDrawing.Lines) do
    begin
      L2 := FDrawing.Lines[J];
      if L2.Layer <> 'CENTRO' then Continue;
      DX2 := L2.X2 - L2.X1; DY2 := L2.Y2 - L2.Y1;
      Den := DX1 * DY2 - DY1 * DX2;
      if Abs(Den) < 1e-6 then Continue;
      T := ((L2.X1 - L1.X1) * DY2 - (L2.Y1 - L1.Y1) * DX2) / Den;
      U := ((L2.X1 - L1.X1) * DY1 - (L2.Y1 - L1.Y1) * DX1) / Den;
      if (T >= -0.05) and (T <= 1.05) and (U >= -0.05) and (U <= 1.05) then
      begin
        CX := L1.X1 + T * DX1;
        CY := L1.Y1 + T * DY1;
        D := Hypot(CX - SX, CY - SY);
        if D < BestD then
        begin
          BestD := D;
          SX := CX;
          SY := CY;
          Result := True;
        end;
      end;
    end;
  end;
end;

function TCadSheetCanvas.SnapToViewPoint(var SX, SY: Double): Boolean;
var
  I: Integer;
  Tol, BestD, D, MX, MY, CursorX, CursorY: Double;
  L: TCadDrawLine;
begin
  Result := SnapToCenter(SX, SY);
  if Result or (FDrawing = nil) then Exit;
  Tol := 6.0 / Max(0.5, FZoom);
  BestD := Tol; CursorX:=SX; CursorY:=SY;
  for I := 0 to High(FDrawing.Lines) do
  begin
    L := FDrawing.Lines[I];
    if (L.Layer <> 'VISIVEL') and (L.Layer <> 'CENTRO') then Continue;
    D := Hypot(L.X1 - CursorX, L.Y1 - CursorY);
    if D < BestD then begin BestD := D; SX := L.X1; SY := L.Y1; Result := True; end;
    D := Hypot(L.X2 - CursorX, L.Y2 - CursorY);
    if D < BestD then begin BestD := D; SX := L.X2; SY := L.Y2; Result := True; end;
    MX := (L.X1 + L.X2) * 0.5;
    MY := (L.Y1 + L.Y2) * 0.5;
    D := Hypot(MX - CursorX, MY - CursorY);
    if D < BestD then begin BestD := D; SX := MX; SY := MY; Result := True; end;
  end;
end;

function TCadSheetCanvas.HitTestAnnotation(SX, SY: Double; out ADimId, AGeomId, AFinId: Integer): Boolean;
var
  I: Integer;
  Tol, D, DX, DY, Len2, T, PX, PY: Double;
  L: TCadDrawLine;
  Tx: TCadDrawText;
begin
  ADimId := 0; AGeomId := 0; AFinId := 0;
  Result := False;
  if (FDrawing = nil) or (FSheet = nil) then Exit;
  Tol := 6.0 / Max(0.5, FZoom);
  for I := 0 to High(FDrawing.Texts) do
  begin
    Tx := FDrawing.Texts[I];
    if ((Tx.Layer = 'COTA') or (Tx.Layer = 'COTA_PERDIDA')) and (Tx.ViewId > 0) then
    begin
      if (SX >= Tx.X - Tol) and (SX <= Tx.X + Max(8.0, Length(Tx.Text) * Tx.H * 0.65) + Tol) and
         (SY >= Tx.Y - Tol) and (SY <= Tx.Y + Tx.H + Tol) then
      begin
        if FSheet.FindDimById(Tx.ViewId) <> nil then ADimId := Tx.ViewId
        else if FSheet.FindGeomTolById(Tx.ViewId) <> nil then AGeomId := Tx.ViewId
        else if FSheet.FindFinishById(Tx.ViewId) <> nil then AFinId := Tx.ViewId;
        if (ADimId > 0) or (AGeomId > 0) or (AFinId > 0) then Exit(True);
      end;
    end;
  end;
  for I := 0 to High(FDrawing.Lines) do
  begin
    L := FDrawing.Lines[I];
    if ((L.Layer = 'COTA') or (L.Layer = 'COTA_PERDIDA')) and (L.ViewId > 0) then
    begin
      DX := L.X2 - L.X1; DY := L.Y2 - L.Y1;
      Len2 := DX * DX + DY * DY;
      if Len2 < 1e-8 then T := 0 else T := Max(0.0, Min(1.0, ((SX - L.X1) * DX + (SY - L.Y1) * DY) / Len2));
      PX := L.X1 + T * DX; PY := L.Y1 + T * DY;
      D := Hypot(SX - PX, SY - PY);
      if D <= Tol then
      begin
        if FSheet.FindDimById(L.ViewId) <> nil then ADimId := L.ViewId
        else if FSheet.FindGeomTolById(L.ViewId) <> nil then AGeomId := L.ViewId
        else if FSheet.FindFinishById(L.ViewId) <> nil then AFinId := L.ViewId;
        if (ADimId > 0) or (AGeomId > 0) or (AFinId > 0) then Exit(True);
      end;
    end;
  end;
end;

procedure TCadSheetCanvas.Resize;
begin
  inherited Resize;
  if FDrawing <> nil then FitToView;
end;

procedure TCadSheetCanvas.Paint;
var
  I, X1, Y1, X2, Y2, PX, PY, FH: Integer;
  PaperR: TRect;
  L: TCadDrawLine;
  T: TCadDrawText;
  VB, PB: TCadViewBounds;
  V: TCadSheetView;
  B: TBitmap;
begin
  B := TBitmap.Create;
  try
    B.SetSize(Max(1, ClientWidth), Max(1, ClientHeight));
    with B.Canvas do
    begin
      Brush.Color := $00E5DCD4;
      Brush.Style := bsSolid;
      FillRect(0, 0, ClientWidth, ClientHeight);
      if FDrawing = nil then
      begin
        Font.Color := $00605040;
        TextOut(20, 20, 'Sem folha de desenho.');
        Canvas.Draw(0, 0, B);
        Exit;
      end;

      SheetToScreen(0, FDrawing.Height, PaperR.Left, PaperR.Top);
      SheetToScreen(FDrawing.Width, 0, PaperR.Right, PaperR.Bottom);

      { sombra da folha }
      Brush.Color := $00C8BEB4;
      FillRect(PaperR.Left + 5, PaperR.Top + 5, PaperR.Right + 5, PaperR.Bottom + 5);

      { papel branco }
      Brush.Color := clWhite;
      Pen.Color := $00A09080;
      Pen.Width := 1;
      Pen.Style := psSolid;
      Rectangle(PaperR);

      { linhas de alinhamento quando ha vista selecionada }
      if (FSheet <> nil) and (FSelectedViewId > 0) then
      begin
        V := FSheet.FindViewById(FSelectedViewId);
        if (V <> nil) and FDrawing.FindViewBounds(V.Id, VB) then
        begin
          Pen.Color := $00E09030;
          Pen.Style := psDash;
          Pen.Width := 1;
          for I := 0 to FSheet.ViewCount - 1 do
            if ((FSheet.View(I).AlignToId = V.Id) or (V.AlignToId = FSheet.View(I).Id)) and
               FDrawing.FindViewBounds(FSheet.View(I).Id, PB) then
            begin
              SheetToScreen(VB.CenterX, VB.CenterY, X1, Y1);
              SheetToScreen(PB.CenterX, PB.CenterY, X2, Y2);
              MoveTo(X1, Y1);
              LineTo(X2, Y2);
            end;
        end;
      end;

      { caixa da vista selecionada }
      if (FSelectedViewId > 0) and FDrawing.FindViewBounds(FSelectedViewId, VB) then
      begin
        SheetToScreen(VB.MinX - 3, VB.MaxY + 3, X1, Y1);
        SheetToScreen(VB.MaxX + 3, VB.MinY - 7, X2, Y2);
        Pen.Color := $00D07020;
        Pen.Style := psDot;
        Pen.Width := 1;
        Brush.Style := bsClear;
        Rectangle(X1, Y1, X2, Y2);
        Brush.Style := bsSolid;
      end;

      { linhas do desenho }
      for I := 0 to High(FDrawing.Lines) do
      begin
        L := FDrawing.Lines[I];
        SheetToScreen(L.X1, L.Y1, X1, Y1);
        SheetToScreen(L.X2, L.Y2, X2, Y2);
        Pen.Style := psSolid;
        if L.Layer = 'VISIVEL' then
        begin
          if (FSelectedViewId > 0) and (L.ViewId = FSelectedViewId) then
            Pen.Color := $00A04010
          else
            Pen.Color := clBlack;
          Pen.Width := Max(1, Min(3, Round(0.50 * FZoom)));
        end
        else if L.Layer = 'OCULTA' then
        begin
          Pen.Color := $00505050;
          Pen.Style := psDash;
          Pen.Width := Max(1, Round(0.25 * FZoom));
        end
        else if L.Layer = 'CENTRO' then
        begin
          Pen.Color := $002020B0;
          Pen.Style := psDashDot;
          Pen.Width := Max(1, Round(0.25 * FZoom));
        end
        else if L.Layer = 'CORTE' then
        begin
          Pen.Color := $00A04F1F;
          Pen.Style := psDashDot;
          Pen.Width := Max(1, Min(3, Round(0.50 * FZoom)));
        end
        else if L.Layer = 'HACHURA' then
        begin
          Pen.Color := $00707070;
          Pen.Width := 1;
        end
        else if (L.Layer = 'COTA') or (L.Layer = 'COTA_PERDIDA') then
        begin
          if L.Layer = 'COTA_PERDIDA' then
            Pen.Color := $001080FF
          else if ((FSelectedDimId > 0) and (L.ViewId = FSelectedDimId)) or
                  ((FSelectedGeomTolId > 0) and (L.ViewId = FSelectedGeomTolId)) or
                  ((FSelectedFinishId > 0) and (L.ViewId = FSelectedFinishId)) then
            Pen.Color := $00D06010
          else
            Pen.Color := $00705030;
          Pen.Width := IfThen(Pen.Color = $00D06010, 2, 1);
        end
        else
        begin
          Pen.Color := $00202020;
          Pen.Width := 1;
        end;
        MoveTo(X1, Y1);
        LineTo(X2, Y2);
      end;

      { previa da linha de corte / circulo de detalhe }
      if FToolMode in [stmSectionEnd, stmSectionPlace] then
      begin
        SheetToScreen(FToolX1, FToolY1, X1, Y1);
        if FToolMode = stmSectionEnd then
          SheetToScreen(FToolCurX, FToolCurY, X2, Y2)
        else
        begin
          SheetToScreen(FToolX2, FToolY2, X2, Y2);
          SheetToScreen(FToolCurX, FToolCurY, PX, PY);
          Pen.Color := $00A04F1F;
          Pen.Style := psDash;
          Pen.Width := 1;
          Brush.Style := bsClear;
          Rectangle(PX - Round(18 * FZoom), PY - Round(14 * FZoom),
            PX + Round(18 * FZoom), PY + Round(14 * FZoom));
          Brush.Style := bsSolid;
        end;
        Pen.Color := $00A04F1F;
        Pen.Style := psDashDot;
        Pen.Width := 2;
        MoveTo(X1, Y1);
        LineTo(X2, Y2);
      end
      else if FToolMode in [stmDetailRadius, stmDetailPlace] then
      begin
        if FToolMode = stmDetailRadius then
        begin
          SheetToScreen(FToolX1, FToolY1, X1, Y1);
          PX := Round(Hypot(FToolCurX - FToolX1, FToolCurY - FToolY1) * FZoom);
        end
        else
        begin
          SheetToScreen(FToolCurX, FToolCurY, X1, Y1);
          PX := Round(FToolX2 * 2.0 * FZoom);
        end;
        Pen.Color := $00A04F1F;
        Pen.Style := psDash;
        Pen.Width := 1;
        Brush.Style := bsClear;
        Ellipse(X1 - PX, Y1 - PX, X1 + PX, Y1 + PX);
        Brush.Style := bsSolid;
      end
      else if FToolMode in [stmDimP2, stmDimOffset] then
      begin
        SheetToScreen(FToolX1, FToolY1, X1, Y1);
        if FToolMode = stmDimP2 then
          SheetToScreen(FToolCurX, FToolCurY, X2, Y2)
        else
          SheetToScreen(FToolX2, FToolY2, X2, Y2);
        Pen.Color := $00D06010;
        Pen.Style := psDash;
        Pen.Width := 1;
        MoveTo(X1, Y1);
        LineTo(X2, Y2);
      end;
      if FSnapped and (FToolMode in [stmSectionStart, stmSectionEnd, stmDetailCenter, stmDimP1, stmDimP2, stmGeomTol, stmFinish]) then
      begin
        SheetToScreen(FToolCurX, FToolCurY, X1, Y1);
        Pen.Color := $00208020;
        Pen.Style := psSolid;
        Pen.Width := 2;
        Brush.Style := bsClear;
        Ellipse(X1 - 5, Y1 - 5, X1 + 5, Y1 + 5);
        Brush.Style := bsSolid;
      end;

      { textos }
      Brush.Style := bsClear;
      Font.Name := 'Segoe UI';
      for I := 0 to High(FDrawing.Texts) do
      begin
        T := FDrawing.Texts[I];
        SheetToScreen(T.X, T.Y + T.H, PX, PY);
        FH := Max(7, Round(T.H * FZoom));
        Font.Height := -FH;
        if T.Layer = 'COTA_PERDIDA' then Font.Color := $001080FF
        else if (T.Layer = 'COTA') and
                (((FSelectedDimId > 0) and (T.ViewId = FSelectedDimId)) or
                 ((FSelectedGeomTolId > 0) and (T.ViewId = FSelectedGeomTolId)) or
                 ((FSelectedFinishId > 0) and (T.ViewId = FSelectedFinishId))) then
          Font.Color := $00D06010
        else if T.Layer = 'COTA' then Font.Color := $00705030
        else Font.Color := clBlack;
        TextOut(PX, PY, T.Text);
      end;
      Brush.Style := bsSolid;
    end;
    Canvas.Draw(0, 0, B);
  finally
    B.Free;
  end;
end;

procedure TCadSheetCanvas.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  SX, SY, OffMM: Double;
  HitId, HDim, HGeom, HFin: Integer;
  V: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  Dm: TCadSheetDim;
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocus;
  FLastMX := X;
  FLastMY := Y;
  if Button = mbMiddle then
  begin
    FPanning := True;
    Cursor := crSizeAll;
    Exit;
  end;
  if Button = mbLeft then
  begin
    ScreenToSheet(X, Y, SX, SY);
    case FToolMode of
      stmPlaceView:
        begin
          FToolMode := stmSelect;
          Cursor := crDefault;
          if Assigned(FOnPlaceView) then FOnPlaceView(Self, SX, SY);
          Exit;
        end;
      stmSectionStart:
        begin
          SnapToCenter(SX, SY);
          if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
          if HitId > 0 then
          begin
            FToolViewId := HitId;
            FToolX1 := SX; FToolY1 := SY;
            FToolCurX := SX; FToolCurY := SY;
            FToolMode := stmSectionEnd;
            if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          end;
          Exit;
        end;
      stmSectionEnd:
        begin
          SnapToCenter(SX, SY);
          FToolX2 := SX; FToolY2 := SY;
          FToolMode := stmSectionPlace;
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Invalidate;
          Exit;
        end;
      stmSectionPlace:
        begin
          FToolMode := stmSelect;
          FSnapped := False;
          Cursor := crDefault;
          if Assigned(FOnSectionCreate) then
            FOnSectionCreate(Self, FToolViewId, FToolX1, FToolY1, FToolX2, FToolY2, SX, SY);
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Exit;
        end;
      stmDetailCenter:
        begin
          SnapToCenter(SX, SY);
          if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
          if HitId > 0 then
          begin
            FToolViewId := HitId;
            FToolX1 := SX; FToolY1 := SY;
            FToolCurX := SX; FToolCurY := SY;
            FToolMode := stmDetailRadius;
            if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          end;
          Exit;
        end;
      stmDetailRadius:
        begin
          FToolX2 := Max(3.0, Hypot(SX - FToolX1, SY - FToolY1));
          FToolMode := stmDetailPlace;
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Invalidate;
          Exit;
        end;
      stmDetailPlace:
        begin
          FToolMode := stmSelect;
          Cursor := crDefault;
          if Assigned(FOnDetailCreate) then
            FOnDetailCreate(Self, FToolViewId, FToolX1, FToolY1, FToolX2, SX, SY);
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Exit;
        end;
      stmDimP1:
        begin
          if not SnapToViewPoint(SX,SY) then Exit;
          if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
          if HitId > 0 then
          begin
            FToolViewId := HitId;
            FToolX1 := SX; FToolY1 := SY;
            FToolCurX := SX; FToolCurY := SY;
            FToolMode := stmDimP2;
            if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          end;
          Exit;
        end;
      stmDimP2:
        begin
          if not SnapToViewPoint(SX,SY) then Exit;
          if (FDrawing=nil) or (FDrawing.HitTestView(SX,SY)<>FToolViewId) then Exit;
          FToolX2 := SX; FToolY2 := SY;
          FToolMode := stmDimOffset;
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Invalidate;
          Exit;
        end;
      stmDimOffset:
        begin
          FToolMode := stmSelect;
          FSnapped := False;
          Cursor := crDefault;
          if Abs(FToolX2 - FToolX1) >= Abs(FToolY2 - FToolY1) then
            OffMM := SY - (FToolY1 + FToolY2) * 0.5
          else
            OffMM := SX - (FToolX1 + FToolX2) * 0.5;
          if Assigned(FOnDimCreate) then
            FOnDimCreate(Self, FToolViewId, FToolX1, FToolY1, FToolX2, FToolY2, OffMM);
          if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          Exit;
        end;
      stmGeomTol:
        begin
          SnapToViewPoint(SX, SY);
          if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
          if HitId > 0 then
          begin
            FToolMode := stmSelect;
            FSnapped := False;
            Cursor := crDefault;
            if Assigned(FOnGeomTolCreate) then FOnGeomTolCreate(Self, HitId, SX, SY);
            if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          end;
          Exit;
        end;
      stmFinish:
        begin
          SnapToViewPoint(SX, SY);
          if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
          if HitId > 0 then
          begin
            FToolMode := stmSelect;
            FSnapped := False;
            Cursor := crDefault;
            if Assigned(FOnFinishCreate) then FOnFinishCreate(Self, HitId, SX, SY);
            if Assigned(FOnToolStatus) then FOnToolStatus(Self);
          end;
          Exit;
        end;
    end;
    if HitTestAnnotation(SX, SY, HDim, HGeom, HFin) then
    begin
      FSelectedDimId := HDim;
      FSelectedGeomTolId := HGeom;
      FSelectedFinishId := HFin;
      if (HDim > 0) and (FSheet <> nil) then
      begin
        Dm := FSheet.FindDimById(HDim);
        if Dm <> nil then
        begin
          FDraggingDim := True;
          FDragUndoPushed := False;
          FDragStartViewX := Dm.TextX;
          FDragStartViewY := Dm.TextY;
          FDragStartSheetX := SX;
          FDragStartSheetY := SY;
          Cursor := crSizeAll;
        end;
      end;
      if Assigned(FOnSelectAnnotation) then FOnSelectAnnotation(Self);
      Invalidate;
      Exit;
    end;
    if (FSelectedDimId > 0) or (FSelectedGeomTolId > 0) or (FSelectedFinishId > 0) then
    begin
      FSelectedDimId := 0;
      FSelectedGeomTolId := 0;
      FSelectedFinishId := 0;
      if Assigned(FOnSelectAnnotation) then FOnSelectAnnotation(Self);
    end;
    if FDrawing <> nil then HitId := FDrawing.HitTestView(SX, SY) else HitId := 0;
    if HitId <> FSelectedViewId then
    begin
      FSelectedViewId := HitId;
      if Assigned(FOnSelectView) then FOnSelectView(Self, FSelectedViewId);
      Invalidate;
    end;
    if (HitId > 0) and (FSheet <> nil) then
    begin
      V := FSheet.FindViewById(HitId);
      if V <> nil then
      begin
        FDraggingView := True;
        FDragUndoPushed := False;
        FDragStartViewX := V.X;
        FDragStartViewY := V.Y;
        FDragStartSheetX := SX;
        FDragStartSheetY := SY;
        Cursor := crSizeAll;
      end
      else
      begin
        Sec := FSheet.FindSectionById(HitId);
        if Sec <> nil then
        begin
          FDraggingView := True;
          FDragUndoPushed := False;
          FDragStartViewX := Sec.TargetX;
          FDragStartViewY := Sec.TargetY;
          FDragStartSheetX := SX;
          FDragStartSheetY := SY;
          Cursor := crSizeAll;
        end
        else
        begin
          Det := FSheet.FindDetailById(HitId);
          if Det <> nil then
          begin
            FDraggingView := True;
            FDragUndoPushed := False;
            FDragStartViewX := Det.TargetX;
            FDragStartViewY := Det.TargetY;
            FDragStartSheetX := SX;
            FDragStartSheetY := SY;
            Cursor := crSizeAll;
          end;
        end;
      end;
    end;
  end;
end;

procedure TCadSheetCanvas.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  SX, SY, NX, NY: Double;
begin
  inherited MouseMove(Shift, X, Y);
  if FToolMode in [stmSectionStart, stmSectionEnd, stmSectionPlace,
                   stmDetailCenter, stmDetailRadius, stmDetailPlace,
                   stmDimP1, stmDimP2, stmDimOffset, stmGeomTol, stmFinish] then
  begin
    ScreenToSheet(X, Y, FToolCurX, FToolCurY);
    if FToolMode in [stmSectionStart, stmSectionEnd, stmDetailCenter] then
      FSnapped := SnapToCenter(FToolCurX, FToolCurY)
    else if FToolMode in [stmDimP1, stmDimP2, stmGeomTol, stmFinish] then
      FSnapped := SnapToViewPoint(FToolCurX, FToolCurY)
    else
      FSnapped := False;
    Invalidate;
    Exit;
  end;
  if FPanning then
  begin
    FOffsetX := FOffsetX + (X - FLastMX);
    FOffsetY := FOffsetY + (Y - FLastMY);
    FLastMX := X;
    FLastMY := Y;
    Invalidate;
    Exit;
  end;
  if FDraggingDim and (FSheet <> nil) and (FSelectedDimId > 0) then
  begin
    ScreenToSheet(X, Y, SX, SY);
    if (Abs(SX - FDragStartSheetX) > 0.3) or (Abs(SY - FDragStartSheetY) > 0.3) then
    begin
      if not FDragUndoPushed then
      begin
        FDragUndoPushed := True;
        if Assigned(FOnBeforeChange) then FOnBeforeChange(Self);
      end;
      if FSheet.FindDimById(FSelectedDimId) <> nil then
      begin
        FSheet.FindDimById(FSelectedDimId).TextX := FDragStartViewX + (SX - FDragStartSheetX);
        FSheet.FindDimById(FSelectedDimId).TextY := FDragStartViewY + (SY - FDragStartSheetY);
      end;
      if Assigned(FOnDragMove) then FOnDragMove(Self);
    end;
    Exit;
  end;
  if FDraggingView and (FSheet <> nil) and (FSelectedViewId > 0) then
  begin
    ScreenToSheet(X, Y, SX, SY);
    if (Abs(SX - FDragStartSheetX) > 0.5) or (Abs(SY - FDragStartSheetY) > 0.5) then
    begin
      if not FDragUndoPushed then
      begin
        FDragUndoPushed := True;
        if Assigned(FOnBeforeChange) then FOnBeforeChange(Self);
      end;
      NX := FDragStartViewX + (SX - FDragStartSheetX);
      NY := FDragStartViewY + (SY - FDragStartSheetY);
      FSheet.MoveViewWithAlignment(FSelectedViewId, NX, NY);
      if Assigned(FOnDragMove) then FOnDragMove(Self);
    end;
  end;
end;

procedure TCadSheetCanvas.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FPanning and (Button = mbMiddle) then
  begin
    FPanning := False;
    Cursor := crDefault;
  end;
  if FDraggingView and (Button = mbLeft) then
  begin
    FDraggingView := False;
    Cursor := crDefault;
    if FDragUndoPushed then
    begin
      FDragUndoPushed := False;
      if Assigned(FOnChanged) then FOnChanged(Self);
    end;
  end;
  if FDraggingDim and (Button = mbLeft) then
  begin
    FDraggingDim := False;
    Cursor := crDefault;
    if FDragUndoPushed then
    begin
      FDragUndoPushed := False;
      if Assigned(FOnChanged) then FOnChanged(Self);
    end;
  end;
end;

function TCadSheetCanvas.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  Factor, OldZoom, SX, SY: Double;
begin
  Result := True;
  if WheelDelta = 0 then Exit;
  if WheelDelta > 0 then Factor := 1.15 else Factor := 1.0 / 1.15;
  OldZoom := FZoom;
  ScreenToSheet(MousePos.X, MousePos.Y, SX, SY);
  FZoom := Max(0.3, Min(25.0, OldZoom * Factor));
  if FDrawing <> nil then
  begin
    FOffsetX := MousePos.X - SX * FZoom;
    FOffsetY := MousePos.Y - (FDrawing.Height - SY) * FZoom;
  end;
  if Assigned(FOnZoomChanged) then FOnZoomChanged(Self);
  Invalidate;
end;

procedure TCadSheetCanvas.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_F) and (Shift = []) then
  begin
    FitToView;
    Key := 0;
  end
  else if (Key = VK_ESCAPE) and IsPlacing then
  begin
    CancelPlaceView;
    Key := 0;
  end;
end;

end.

