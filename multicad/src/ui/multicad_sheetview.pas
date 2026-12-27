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
    stmDetailCenter, stmDetailRadius, stmDetailPlace);
  TCadSheetSectionEvent = procedure(Sender: TObject; ViewId: Integer;
    X1, Y1, X2, Y2, TargetX, TargetY: Double) of object;
  TCadSheetDetailEvent = procedure(Sender: TObject; ViewId: Integer;
    CX, CY, Radius, TargetX, TargetY: Double) of object;

  TCadSheetCanvas = class(TCustomControl)
  private
    FSheet: TCadSheet;
    FDrawing: TCadDrawing;
    FZoom: Double;              { pixels por mm }
    FOffsetX, FOffsetY: Double; { canto superior-esquerdo da folha na tela }
    FSelectedViewId: Integer;
    FToolMode: TCadSheetToolMode;
    FPlacingKind: TCadDrawViewKind;
    FToolViewId: Integer;
    FToolX1, FToolY1, FToolX2, FToolY2, FToolCurX, FToolCurY: Double;
    FSnapped: Boolean;
    FPanning: Boolean;
    FDraggingView: Boolean;
    FDragUndoPushed: Boolean;
    FLastMX, FLastMY: Integer;
    FDragStartViewX, FDragStartViewY: Double;
    FDragStartSheetX, FDragStartSheetY: Double;
    FOnSelectView: TCadSheetSelectEvent;
    FOnBeforeChange: TNotifyEvent;
    FOnDragMove: TNotifyEvent;
    FOnChanged: TNotifyEvent;
    FOnPlaceView: TCadSheetPlaceEvent;
    FOnSectionCreate: TCadSheetSectionEvent;
    FOnDetailCreate: TCadSheetDetailEvent;
    FOnToolStatus: TNotifyEvent;
    FOnZoomChanged: TNotifyEvent;
    procedure SheetToScreen(SX, SY: Double; out PX, PY: Integer);
    procedure ScreenToSheet(PX, PY: Integer; out SX, SY: Double);
    function SnapToCenter(var SX, SY: Double): Boolean;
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
    procedure BeginPlaceView(AKind: TCadDrawViewKind);
    procedure BeginSectionTool;
    procedure BeginDetailTool;
    procedure CancelPlaceView;
    function IsPlacing: Boolean;
    function ZoomPercent: Integer;
    property ToolMode: TCadSheetToolMode read FToolMode;
    property SelectedViewId: Integer read FSelectedViewId write SetSelectedViewId;
    property PlacingKind: TCadDrawViewKind read FPlacingKind;
    property OnSelectView: TCadSheetSelectEvent read FOnSelectView write FOnSelectView;
    property OnBeforeChange: TNotifyEvent read FOnBeforeChange write FOnBeforeChange;
    property OnDragMove: TNotifyEvent read FOnDragMove write FOnDragMove;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    property OnPlaceView: TCadSheetPlaceEvent read FOnPlaceView write FOnPlaceView;
    property OnSectionCreate: TCadSheetSectionEvent read FOnSectionCreate write FOnSectionCreate;
    property OnDetailCreate: TCadSheetDetailEvent read FOnDetailCreate write FOnDetailCreate;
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
        else if L.Layer = 'COTA' then
        begin
          Pen.Color := $00705030;
          Pen.Width := 1;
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
          SheetToScreen(FToolX2, FToolY2, X2, Y2);
        Pen.Color := $00A04F1F;
        Pen.Style := psDashDot;
        Pen.Width := 2;
        MoveTo(X1, Y1);
        LineTo(X2, Y2);
      end
      else if FToolMode = stmDetailRadius then
      begin
        SheetToScreen(FToolX1, FToolY1, X1, Y1);
        PX := Round(Hypot(FToolCurX - FToolX1, FToolCurY - FToolY1) * FZoom);
        Pen.Color := $00A04F1F;
        Pen.Style := psDash;
        Pen.Width := 1;
        Brush.Style := bsClear;
        Ellipse(X1 - PX, Y1 - PX, X1 + PX, Y1 + PX);
        Brush.Style := bsSolid;
      end;
      if FSnapped and (FToolMode in [stmSectionStart, stmSectionEnd, stmDetailCenter]) then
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
        if T.Layer = 'COTA' then Font.Color := $00705030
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
  SX, SY: Double;
  HitId: Integer;
  V: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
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
  if FToolMode in [stmSectionStart, stmSectionEnd, stmDetailCenter, stmDetailRadius] then
  begin
    ScreenToSheet(X, Y, FToolCurX, FToolCurY);
    if FToolMode in [stmSectionStart, stmSectionEnd, stmDetailCenter] then
      FSnapped := SnapToCenter(FToolCurX, FToolCurY)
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
