unit multicad_scaleedit;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics,
  multicad_types, multicad_units, multicad_scale, multicad_rebuild,
  multicad_camera, multicad_view3d, multicad_propman, multicad_depthdrag,
  multisuite_controls;

type
  TCadScaleEditor = class
  private
    FView: TCadView3D;
    FRB: TCadRebuilder;
    FPM: TCadPropManager;
    FS: TCadScale;
    FDragging: Boolean;
    FAxis, FHover: Integer; { 1=X, 2=Y, 3=Z }
    FStartSX, FStartSY, FStartSZ, FStartMouse, FStartHalf: Double;
    FOrigHalf: Double;
    FHandle: TCadDepthHandle;
    FCamera: TCadCamera;
    function AxisDir(A: Integer): TCadVec3;
    function AxisColor(A: Integer): TColor;
    function AxisName(A: Integer): string;
    function ScreenHandle(A: Integer; out H: TCadDepthHandle;
      out CurHalf, OrigHalf: Double): Boolean;
    function Hit(X, Y: Integer): Integer;
    procedure DrawBox(C: TCanvas; const B: TCadBox3);
    procedure Draw(Sender: TObject; C: TCanvas);
    procedure Down(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer; var Handled: Boolean);
    procedure Move(Sender: TObject; Shift: TShiftState; X, Y: Integer;
      var Handled: Boolean);
    procedure Up(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer; var Handled: Boolean);
  public
    constructor Create(View: TCadView3D; RB: TCadRebuilder; PM: TCadPropManager;
      Feature: TCadScale);
    destructor Destroy; override;
    function CancelDrag: Boolean;
    property Dragging: Boolean read FDragging;
  end;

implementation

uses multicad_log;

constructor TCadScaleEditor.Create(View: TCadView3D; RB: TCadRebuilder;
  PM: TCadPropManager; Feature: TCadScale);
begin
  inherited Create;
  FView := View;
  FRB := RB;
  FPM := PM;
  FS := Feature;
  FCamera := TCadCamera.Create;
  FView.OnOverlay := @Draw;
  FView.OnViewMouseDown := @Down;
  FView.OnViewMouseMove := @Move;
  FView.OnViewMouseUp := @Up;
  FView.Redraw;
end;

destructor TCadScaleEditor.Destroy;
begin
  if GetCaptureControl = FView then SetCaptureControl(nil);
  FView.Cursor := crDefault;
  FView.OnOverlay := nil;
  FView.OnViewMouseDown := nil;
  FView.OnViewMouseMove := nil;
  FView.OnViewMouseUp := nil;
  FCamera.Free;
  FView.Redraw;
  inherited Destroy;
end;

function TCadScaleEditor.AxisDir(A: Integer): TCadVec3;
begin
  case A of
    1: Result := V3(1, 0, 0);
    2: Result := V3(0, 1, 0);
  else
    Result := V3(0, 0, 1);
  end;
end;

function TCadScaleEditor.AxisColor(A: Integer): TColor;
begin
  case A of
    1: Result := RGBToColor(220, 48, 48);   { X: Vermelho }
    2: Result := RGBToColor(38, 166, 68);   { Y: Verde }
  else
    Result := RGBToColor(44, 114, 232);     { Z: Azul }
  end;
end;

function TCadScaleEditor.AxisName(A: Integer): string;
begin
  case A of
    1: Result := 'X';
    2: Result := 'Y';
  else
    Result := 'Z';
  end;
end;

function TCadScaleEditor.ScreenHandle(A: Integer; out H: TCadDepthHandle;
  out CurHalf, OrigHalf: Double): Boolean;
var
  OrigB, CurB: TCadBox3;
  Center: TCadVec3;
  Len: Double;
begin
  Result := False;
  CurHalf := 0;
  OrigHalf := 0;
  if not FRB.ScaleSourceBounds(FS, OrigB, CurB, Center) then Exit;
  case A of
    1:
      begin
        OrigHalf := Max(0.5, (OrigB.Max.X - OrigB.Min.X) * 0.5);
        CurHalf := (CurB.Max.X - CurB.Min.X) * 0.5;
      end;
    2:
      begin
        OrigHalf := Max(0.5, (OrigB.Max.Y - OrigB.Min.Y) * 0.5);
        CurHalf := (CurB.Max.Y - CurB.Min.Y) * 0.5;
      end;
  else
    OrigHalf := Max(0.5, (OrigB.Max.Z - OrigB.Min.Z) * 0.5);
    CurHalf := (CurB.Max.Z - CurB.Min.Z) * 0.5;
  end;
  Len := Max(12.0, CurHalf + 10.0);
  Result := CadDepthHandle(FView.Camera, Center, AxisDir(A), 1.0, Len, A, H);
end;

function TCadScaleEditor.Hit(X, Y: Integer): Integer;
var
  I: Integer;
  H: TCadDepthHandle;
  CH, OH: Double;
begin
  Result := 0;
  if not FPM.IsScaleAxesMode then Exit;
  for I := 1 to 3 do
    if ScreenHandle(I, H, CH, OH) and
       (Sqr(X - H.Tip.X) + Sqr(Y - H.Tip.Y) <= Sqr(13)) then
      Exit(I);
end;

procedure TCadScaleEditor.DrawBox(C: TCanvas; const B: TCadBox3);
const
  Edges: array[0..11, 0..1] of Integer = (
    (0,1), (1,3), (3,2), (2,0),
    (4,5), (5,7), (7,6), (6,4),
    (0,4), (1,5), (2,6), (3,7)
  );
var
  Pts: array[0..7] of TPoint;
  I: Integer;
  V: TCadVec3;
  P2: TCadScreenPt;
begin
  for I := 0 to 7 do
  begin
    if (I and 1) <> 0 then V.X := B.Max.X else V.X := B.Min.X;
    if (I and 2) <> 0 then V.Y := B.Max.Y else V.Y := B.Min.Y;
    if (I and 4) <> 0 then V.Z := B.Max.Z else V.Z := B.Min.Z;
    P2 := FView.Camera.Project(V);
    Pts[I] := Point(Round(P2.X), Round(P2.Y));
  end;
  C.Pen.Color := RGBToColor(44, 114, 232);
  C.Pen.Width := 1;
  C.Pen.Style := psSolid;
  for I := 0 to 11 do
    C.Line(Pts[Edges[I, 0]], Pts[Edges[I, 1]]);
end;

procedure TCadScaleEditor.Draw(Sender: TObject; C: TCanvas);
var
  OrigB, CurB: TCadBox3;
  Center: TCadVec3;
  I, PX, PY: Integer;
  H: TCadDepthHandle;
  CH, OH, DX, DY: Double;
  Col: TColor;
  S: string;
  R: TRect;
begin
  if FRB.ScaleSourceBounds(FS, OrigB, CurB, Center) then
    DrawBox(C, CurB);
  if not FPM.IsScaleAxesMode then Exit;

  for I := 1 to 3 do
    if ScreenHandle(I, H, CH, OH) then
    begin
      Col := AxisColor(I);
      C.Pen.Color := Col;
      C.Pen.Width := 2;
      if H.Fallback then C.Pen.Style := psDash else C.Pen.Style := psSolid;
      C.Line(Round(H.Base.X), Round(H.Base.Y), Round(H.Tip.X), Round(H.Tip.Y));
      C.Pen.Style := psSolid;

      PX := Round(H.Tip.X);
      PY := Round(H.Tip.Y);
      DX := H.ScreenDir.X;
      DY := H.ScreenDir.Y;
      C.Brush.Color := Col;
      C.Polygon([
        Point(PX, PY),
        Point(Round(PX - DX * 14 - DY * 6), Round(PY - DY * 14 + DX * 6)),
        Point(Round(PX - DX * 14 + DY * 6), Round(PY - DY * 14 - DX * 6))
      ]);

      if (FHover = I) or (FDragging and (FAxis = I)) then
        C.Brush.Color := Col
      else
        C.Brush.Color := clSuiteCard;
      C.Ellipse(PX - 6, PY - 6, PX + 7, PY + 7);

      if (FHover = I) or (FDragging and (FAxis = I)) then
      begin
        S := AxisName(I) + ': ' + CadFmt(CH * 2.0, 2) + ' mm';
        C.Font.Color := Col;
        C.Font.Style := [fsBold];
        C.Brush.Color := clSuiteCard;
        R := Rect(PX + 12, PY - 12, PX + 20 + C.TextWidth(S), PY + 12);
        OffsetRect(R, Min(0, FView.ClientWidth - 4 - R.Right), 0);
        C.FillRect(R);
        C.TextOut(R.Left + 4, R.Top + 3, S);
      end;
    end;
  C.Pen.Width := 1;
  C.Font.Style := [];
end;

procedure TCadScaleEditor.Down(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer; var Handled: Boolean);
var
  CH, OH: Double;
begin
  if FDragging and (Button = mbRight) then
  begin
    CancelDrag;
    Handled := True;
    Exit;
  end;
  if Button <> mbLeft then Exit;
  FAxis := Hit(X, Y);
  if FAxis = 0 then Exit;
  if not ScreenHandle(FAxis, FHandle, CH, OH) then Exit;
  FCamera.Assign(FView.Camera);
  FStartSX := FS.ScaleX;
  FStartSY := FS.ScaleY;
  FStartSZ := FS.ScaleZ;
  FStartHalf := CH;
  FOrigHalf := OH;
  FStartMouse := CadDepthAtMouse(FCamera, FHandle, X, Y);
  FDragging := True;
  CadLog('SCALE.DRAG.START', Format('id=%d axis=%d', [FS.Id, FAxis]));
  SetCaptureControl(FView);
  FView.Cursor := crSizeAll;
  Handled := True;
end;

procedure TCadScaleEditor.Move(Sender: TObject; Shift: TShiftState;
  X, Y: Integer; var Handled: Boolean);
var
  Delta, NewHalf, NewScale: Double;
  NH: Integer;
begin
  if not FDragging then
  begin
    NH := Hit(X, Y);
    if NH <> FHover then
    begin
      FHover := NH;
      if FHover <> 0 then FView.Cursor := crSizeAll else FView.Cursor := crDefault;
      FView.Redraw;
    end;
    Exit;
  end;
  Delta := CadDepthAtMouse(FCamera, FHandle, X, Y) - FStartMouse;
  NewHalf := Max(0.5, FStartHalf + Delta);
  NewScale := Max(0.05, NewHalf / Max(0.5, FOrigHalf));
  if ssShift in Shift then
    NewScale := Round(NewScale * 20.0) / 20.0;
  case FAxis of
    1: FPM.SetScaleAxes(NewScale, FStartSY, FStartSZ);
    2: FPM.SetScaleAxes(FStartSX, NewScale, FStartSZ);
    3: FPM.SetScaleAxes(FStartSX, FStartSY, NewScale);
  end;
  Handled := True;
end;

procedure TCadScaleEditor.Up(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer; var Handled: Boolean);
begin
  if not FDragging or (Button <> mbLeft) then Exit;
  FDragging := False;
  if GetCaptureControl = FView then SetCaptureControl(nil);
  FView.Cursor := crDefault;
  Handled := True;
end;

function TCadScaleEditor.CancelDrag: Boolean;
begin
  Result := FDragging;
  if not FDragging then Exit;
  FDragging := False;
  if GetCaptureControl = FView then SetCaptureControl(nil);
  FView.Cursor := crDefault;
  FPM.SetScaleAxes(FStartSX, FStartSY, FStartSZ);
end;

end.
