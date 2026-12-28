unit multiproject_known;

{ Painel "O que ja sabemos" (MA03): os assuntos do levantamento, com ponto de
  cor, nome e a resposta em uma linha. Clicar leva a conversa para o assunto.
  So le o projeto; quem muda e a conversa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Types, LCLType, LCLIntf, LazUTF8,
  aisurvey, multisuite_controls, multisuite_icons, multiproject_types, multiproject_document, multiproject_survey,
  multiproject_analyst, multiproject_dpi, multiproject_lang;

type
  TPJKnownEvent = procedure(Sender: TObject; const AItem: string) of object;

  { a lista desenhada: mouse, setas e Enter }
  TPJKnownList = class(TCustomControl)
  private type
    TRow = record
      Item: Integer;               // -1 = titulo de grupo
      Title, Detail: string;
      State: TAISurveyState;
      Top, Height: Integer;
    end;
  private
    FDoc: TPJProject;
    FRows: array of TRow;
    FBar: TScrollBar;
    FScroll, FTotal, FHot, FFocus: Integer;
    FSetting: Boolean;
    FSeen: TStringList;            // assunto=resposta da ultima vez: acende o que mudou
    FLit: TStringList;
    FTimer: TTimer;
    procedure BarChange(Sender: TObject);
    procedure LightsOff(Sender: TObject);
    procedure SetScroll(AValue: Integer);
    function RowAt(Y: Integer): Integer;
    procedure MoveFocus(ADelta: Integer);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    OnItem: TPJKnownEvent;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Rebuild(AQuiet: Boolean);
    function RowCount: Integer;
    { titulo e linha de baixo, como aparecem }
    function RowText(I: Integer): string;
    function Lit(const AItem: string): Boolean;
  end;

  TPJKnownPanel = class(TPanel)
  private
    FDoc: TPJProject;
    FTitle, FCount, FHelp: TLabel;
    FBottom, FTop: TPanel;
    procedure SeeClick(Sender: TObject);
    procedure Place;
  protected
    procedure Resize; override;
  public
    List: TPJKnownList;
    SeeButton: TSuiteButton;
    OnUnderstanding: TNotifyEvent;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject);
    procedure Rebuild;
    procedure ProjectOpened;
    function CountText: string;
    function HelpText: string;
  end;

implementation

function AnswerLine(const X: TAISurveyItem): string;
begin
  case X.State of
    assAsking: Result := PJT('Perguntando agora');
    assAnswered: Result := X.Value;
    assEstimated: Result := Format(PJT('%s (estimativa: %s)'), [X.Value, X.Basis]);
    assNotApplicable: if PJNotAsked(X) then Result := PJT('não perguntei') else Result := Format(PJT('não se aplica (%s)'), [X.Basis]);
    else Result := '';
  end;
end;

{ ---------------- lista ---------------- }

constructor TPJKnownList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True; FHot := -1; FFocus := -1; Color := clSuiteCard;
  FBar := TScrollBar.Create(Self); FBar.Parent := Self; FBar.Kind := sbVertical; FBar.Align := alRight;
  FBar.TabStop := False; FBar.Visible := False; FBar.OnChange := @BarChange;
  FSeen := TStringList.Create; FLit := TStringList.Create;
  FTimer := TTimer.Create(Self); FTimer.Enabled := False; FTimer.Interval := 2000; FTimer.OnTimer := @LightsOff;
end;

destructor TPJKnownList.Destroy;
begin
  FSeen.Free; FLit.Free;
  inherited Destroy;
end;

procedure TPJKnownList.LightsOff(Sender: TObject);
begin
  FTimer.Enabled := False; FLit.Clear; Invalidate;
end;

function TPJKnownList.Lit(const AItem: string): Boolean;
begin
  Result := FLit.IndexOf(AItem) >= 0;
end;

procedure TPJKnownList.Rebuild(AQuiet: Boolean);
var G: TPJTopic; I, Y: Integer; First: Boolean; X: TAISurveyItem; V: string;

  procedure Add(AItem: Integer; const ATitle, ADetail: string; AState: TAISurveyState; AHeight: Integer);
  begin
    SetLength(FRows, Length(FRows) + 1);
    with FRows[High(FRows)] do
    begin Item := AItem; Title := ATitle; Detail := ADetail; State := AState; Top := Y; Height := AHeight; end;
    Inc(Y, AHeight);
  end;

begin
  FRows := nil; Y := 0;
  for G in PJ_GROUPS do
  begin
    First := True;
    for I := 0 to FDoc.Survey.Count - 1 do
    begin
      X := FDoc.Survey[I];
      if X.Group <> G.Id then Continue;
      if First then begin Add(-1, UTF8UpperCase(PJGroupText(G.Id)), '', assOpen, PJPx(28)); First := False; end;
      V := AnswerLine(X);
      Add(I, PJTopicText(X), V, X.State, PJPx(IfThen(V = '', 27, 42)));
      if FDoc.Survey.Resolved(I) and (FSeen.Values[X.Id] <> V) then
      begin
        FSeen.Values[X.Id] := V;
        if not AQuiet then begin FLit.Add(X.Id); FTimer.Enabled := False; FTimer.Enabled := True; end;
      end;
    end;
  end;
  FTotal := Y + PJPx(8);
  if FFocus > High(FRows) then FFocus := -1;
  SetScroll(FScroll);
  Invalidate;
end;

procedure TPJKnownList.SetScroll(AValue: Integer);
var M: Integer;
begin
  M := Max(0, FTotal - ClientHeight);
  FScroll := EnsureRange(AValue, 0, M);
  FSetting := True;
  try
    FBar.Visible := M > 0;
    if M > 0 then FBar.SetParams(FScroll, 0, FTotal, Max(1, ClientHeight));
  finally
    FSetting := False;
  end;
  Invalidate;
end;

procedure TPJKnownList.BarChange(Sender: TObject);
begin
  if not FSetting then begin FScroll := EnsureRange(FBar.Position, 0, Max(0, FTotal - ClientHeight)); Invalidate; end;
end;

procedure TPJKnownList.Resize;
begin
  inherited Resize;
  if FBar <> nil then SetScroll(FScroll);
end;

{ corta com reticencias o que passa da largura }
function Fit(C: TCanvas; const S: string; W: Integer): string;
var N: Integer;
begin
  Result := S;
  if C.TextWidth(S) <= W then Exit;
  N := UTF8Length(S);
  while (N > 1) and (C.TextWidth(UTF8Copy(S, 1, N) + '…') > W) do Dec(N);
  Result := UTF8Copy(S, 1, N) + '…';
end;

function DotColor(S: TAISurveyState): TColor;
begin
  case S of
    assAsking: Result := clSuiteWarning;
    assAnswered: Result := clSuiteSuccess;
    assEstimated: Result := clSuitePrimary;
    assNotApplicable: Result := clSuiteMuted;
    else Result := clSuiteBorder;
  end;
end;

procedure TPJKnownList.Paint;
var I, Y, W, D: Integer;
begin
  Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := clSuiteCard; Canvas.FillRect(ClientRect);
  W := ClientWidth - PJPx(16);
  if FBar.Visible then Dec(W, FBar.Width);
  for I := 0 to High(FRows) do
  begin
    Y := FRows[I].Top - FScroll;
    if (Y > ClientHeight) or (Y + FRows[I].Height < 0) then Continue;
    Canvas.Font.Assign(Font);
    if FRows[I].Item < 0 then
    begin
      Canvas.Font.Size := 9; Canvas.Font.Style := [fsBold]; Canvas.Font.Color := clSuiteMuted;
      Canvas.Brush.Style := bsClear;
      Canvas.TextOut(PJPx(16), Y + PJPx(8), Fit(Canvas, FRows[I].Title, W - PJPx(16)));
      Continue;
    end;
    Canvas.Pen.Style := psClear; Canvas.Brush.Style := bsSolid;
    if Lit(FDoc.Survey[FRows[I].Item].Id) then Canvas.Brush.Color := $00FEEADB
    else if I = FHot then Canvas.Brush.Color := clSuiteSurface
    else Canvas.Brush.Color := clSuiteCard;
    Canvas.RoundRect(PJPx(8), Y, W + PJPx(8), Y + FRows[I].Height - PJPx(1), PJPx(8), PJPx(8));
    D := PJPx(10);
    Canvas.Brush.Color := DotColor(FRows[I].State);
    Canvas.Ellipse(PJPx(16), Y + PJPx(8), PJPx(16) + D + 1, Y + PJPx(8) + D + 1);
    Canvas.Pen.Style := psSolid;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := clSuiteText;
    Canvas.TextOut(PJPx(35), Y + PJPx(4), Fit(Canvas, FRows[I].Title, W - PJPx(35)));
    if FRows[I].Detail <> '' then
    begin
      Canvas.Font.Size := 9; Canvas.Font.Color := clSuiteMuted;
      if FRows[I].State = assAsking then Canvas.Font.Color := clSuiteWarning;
      Canvas.TextOut(PJPx(35), Y + PJPx(22), Fit(Canvas, FRows[I].Detail, W - PJPx(35)));
    end;
    if Focused and (I = FFocus) then
    begin
      Canvas.Pen.Color := clSuitePrimary; Canvas.Pen.Width := Max(1, PJPx(2)); Canvas.Brush.Style := bsClear;
      Canvas.RoundRect(PJPx(8), Y, W + PJPx(8), Y + FRows[I].Height - PJPx(1), PJPx(8), PJPx(8));
      Canvas.Pen.Width := 1;
    end;
  end;
end;

function TPJKnownList.RowAt(Y: Integer): Integer;
begin
  for Result := 0 to High(FRows) do
    if (FRows[Result].Item >= 0) and (Y + FScroll >= FRows[Result].Top) and (Y + FScroll < FRows[Result].Top + FRows[Result].Height) then Exit;
  Result := -1;
end;

procedure TPJKnownList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var I: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then SetFocus;
  I := RowAt(Y);
  if (I < 0) or (Button <> mbLeft) then Exit;
  FFocus := I; Invalidate;
  if Assigned(OnItem) then OnItem(Self, FDoc.Survey[FRows[I].Item].Id);
end;

procedure TPJKnownList.MouseMove(Shift: TShiftState; X, Y: Integer);
var I: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  I := RowAt(Y);
  if I = FHot then Exit;
  FHot := I;
  if I >= 0 then begin Cursor := crHandPoint; Hint := RowText(I); end else begin Cursor := crDefault; Hint := ''; end;
  ShowHint := Hint <> '';
  Invalidate;
end;

procedure TPJKnownList.MouseLeave;
begin
  inherited MouseLeave;
  FHot := -1; Invalidate;
end;

function TPJKnownList.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  SetScroll(FScroll - Sign(WheelDelta) * PJPx(60));
  Result := True;
end;

procedure TPJKnownList.MoveFocus(ADelta: Integer);
var I: Integer;
begin
  I := FFocus;
  repeat Inc(I, ADelta); until (I < 0) or (I > High(FRows)) or (FRows[I].Item >= 0);
  if (I < 0) or (I > High(FRows)) then Exit;
  FFocus := I;
  if FRows[I].Top < FScroll then SetScroll(FRows[I].Top)
  else if FRows[I].Top + FRows[I].Height > FScroll + ClientHeight then SetScroll(FRows[I].Top + FRows[I].Height - ClientHeight);
  Invalidate;
end;

procedure TPJKnownList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_DOWN: begin MoveFocus(1); Key := 0; end;
    VK_UP: begin MoveFocus(-1); Key := 0; end;
    VK_RETURN, VK_SPACE:
      if (FFocus >= 0) and (FRows[FFocus].Item >= 0) then
      begin
        Key := 0;
        if Assigned(OnItem) then OnItem(Self, FDoc.Survey[FRows[FFocus].Item].Id);
      end;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TPJKnownList.DoEnter;
begin
  inherited DoEnter;
  if FFocus < 0 then MoveFocus(1);
  Invalidate;
end;

procedure TPJKnownList.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

function TPJKnownList.RowCount: Integer;
begin
  Result := Length(FRows);
end;

function TPJKnownList.RowText(I: Integer): string;
begin
  Result := FRows[I].Title;
  if FRows[I].Detail <> '' then Result := Result + LineEnding + FRows[I].Detail;
end;

{ ---------------- painel ---------------- }

constructor TPJKnownPanel.CreateFor(AOwner: TComponent; ADoc: TPJProject);

  function Bar(AAlign: TAlign): TPanel;
  begin
    Result := TPanel.Create(Self); Result.Parent := Self; Result.Align := AAlign;
    Result.BevelOuter := bvNone; Result.Color := clSuiteCard;
  end;

  function Lbl(AParent: TWinControl; AColor: TColor): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := AParent; Result.AutoSize := False; Result.WordWrap := True; Result.Font.Color := AColor;
  end;

begin
  inherited Create(AOwner);
  FDoc := ADoc;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteCard;
  FTop := Bar(alTop); FBottom := Bar(alBottom);
  FTitle := Lbl(FTop, clSuiteText); FTitle.Font.Style := [fsBold];
  FCount := Lbl(FTop, clSuitePrimary); FCount.Font.Style := [fsBold]; FCount.Alignment := taRightJustify;
  List := TPJKnownList.Create(Self); List.FDoc := ADoc; List.Parent := Self; List.Align := alClient;
  SeeButton := TSuiteButton.Create(Self); SeeButton.Parent := FBottom; SeeButton.TabStop := True;
  SeeButton.SetLook(sbsSolid, clSuitePrimary, sikEye); SeeButton.OnClick := @SeeClick;
  FHelp := Lbl(FBottom, clSuiteMuted);
  Rebuild;
end;

procedure TPJKnownPanel.SeeClick(Sender: TObject);
begin
  if Assigned(OnUnderstanding) then OnUnderstanding(Self);
end;

procedure TPJKnownPanel.Resize;
begin
  inherited Resize;
  if FHelp <> nil then Place;
end;

procedure TPJKnownPanel.Place;
var W, H, N: Integer; Bmp: TBitmap;

  function Tall(L: TLabel; AWidth: Integer): Integer;
  begin
    Bmp.Canvas.Font.Assign(L.Font);
    if Bmp.Canvas.Font.Size = 0 then Bmp.Canvas.Font.Size := 10;
    Result := PJTextRect(Bmp.Canvas, L.Caption, AWidth).Bottom + PJPx(4);
  end;

begin
  if ClientWidth < PJPx(100) then Exit;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    W := ClientWidth - PJPx(32); N := PJPx(84);
    H := Tall(FTitle, W - N);
    FTitle.SetBounds(PJPx(16), PJPx(12), W - N, H);
    FCount.SetBounds(PJPx(16) + W - N, PJPx(12), N, H);
    FTop.Height := H + PJPx(18);
    SeeButton.SetBounds(PJPx(16), PJPx(8), W, PJPx(36));
    H := Tall(FHelp, W);
    FHelp.SetBounds(PJPx(16), PJPx(52), W, H);
    FBottom.Height := PJPx(62) + H;
  finally
    Bmp.Free;
  end;
end;

procedure TPJKnownPanel.ProjectOpened;
begin
  List.FSeen.Clear; List.FLit.Clear; List.FScroll := 0; List.FFocus := -1;
  List.Rebuild(True);
  Rebuild;
end;

procedure TPJKnownPanel.Rebuild;
var N: Integer; S: string;
begin
  FTitle.Caption := PJT('O que já sabemos');
  N := FDoc.Survey.Count - FDoc.Survey.ResolvedCount;
  FCount.Caption := Format(PJT('%d de %d'), [FDoc.Survey.ResolvedCount, FDoc.Survey.Count]);
  SeeButton.Caption := PJT('Ver o entendimento');
  SeeButton.Enabled := N = 0;
  if N > 1 then S := Format(PJT('Faltam %d itens. Clique num item para falar dele.'), [N])
  else if N = 1 then S := PJT('Falta 1 item. Clique nele para falar dele.')
  else if FDoc.Survey.Confirmed then S := PJT('Entendimento confirmado.')
  else S := PJT('Tudo respondido. Confira e confirme.');
  FHelp.Caption := S;
  SeeButton.Hint := S; SeeButton.ShowHint := True;
  List.Rebuild(False);
  Place;
end;

function TPJKnownPanel.CountText: string;
begin
  Result := FCount.Caption;
end;

function TPJKnownPanel.HelpText: string;
begin
  Result := FHelp.Caption;
end;

end.
