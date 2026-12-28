unit multiproject_revpanel;

{ A revisao na tela (MA10), tela 4 da ficha.

  - TPJReviewPanel, no centro: em cima, a duvida e a resposta, sempre a vista;
    embaixo, uma linha por atividade. As decididas em uma linha, a da vez aberta
    com a proposta, as proximas apagadas. Valor antigo riscado, novo em negrito.
  - TPJReviewSide, a direita: antes e depois do projeto, e o que fazer.
  - Aceitar passa para a proxima. Seta para cima volta. Nada aceita tudo de uma
    vez: so as que nao mudam, e seguidas, podem ser conferidas juntas, com o
    motivo de cada uma na tela.
  - O analista propoe (multiproject_review_ai); sem IA a pessoa escreve.
  - O projeto so muda em Aprovar, que e um passo de desfazer. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, StdCtrls, ExtCtrls, Forms, Graphics, LCLType, LCLIntf,
  aireviewcycle, aidecisionlog, aicostmodel, aiapprovallog, aichatview,
  multisuite_controls, multisuite_icons, multiproject_types, multiproject_document, multiproject_dpi, multiproject_lang,
  multiproject_review, multiproject_ask, multiproject_sheet, multiproject_sheetpanel;

type
  TPJRunStyle = (rsPlain, rsMuted, rsOld, rsNew);
  TPJRun = record Text: string; Style: TPJRunStyle; end;
  TPJRuns = array of TPJRun;

  TPJRowKind = (rkDone, rkNow, rkNext);
  TPJReviewRow = record
    Id, Name, Status, Hint: string;
    Kind: TPJRowKind;
    HasImpact, Refused: Boolean;
    Impact: TAIReviewImpact;
    What, Time, Cost: TPJRuns;
  end;

  TPJReviewPanel = class;
  TPJReviewSide = class;

  { a tabela: desenha as linhas e guarda o lugar dos botoes da atividade da vez }
  TPJReviewTable = class(TCustomControl)
  private
    FPanel: TPJReviewPanel;
    FNarrow: Boolean;
    function Cell(AX, AY, AWidth: Integer; const R: TPJRuns; ADraw, AFaint: Boolean): Integer;
    function Layout(ADraw: Boolean): Integer;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    Rows: array of TPJReviewRow;
    NowTop, NowBottom: Integer;
    constructor Create(AOwner: TComponent); override;
    procedure Place;
    { seta para cima volta uma; Enter aceita }
    procedure Press(var Key: Word; Shift: TShiftState);
  end;

  TPJReviewAct = (raAccept, raProject, raOther, raChange, raDisagree, raSame, raSplit, raNone, raRedo, raKeep);

  TPJReviewEdit = function(var AItem: TAIReviewItem; const AError: string): Boolean of object;

  TPJReviewPanel = class(TPanel)
  private
    FDoc: TPJProject;
    FAsker: TPJAsker;
    FTop: TPanel;
    FQuestion, FAnswer, FTitle, FCount: TLabel;
    FBox: TScrollBox;
    FTable: TPJReviewTable;
    FButtons: array[TPJReviewAct] of TSuiteButton;
    FSum: TPJReviewSum;
    FSame: TPJStrings;              // as da vez, juntas
    FSplit, FRunning, FReadOnly, FBuilding: Boolean;
    FCycle, FDispute, FDisputed, FOnly, FAskTask: string;
    FAskKind: (akDispute, akNone);
    procedure ButtonClick(Sender: TObject);
    procedure Changed;
    procedure Say(const S: string);
    procedure Answered(Sender: TObject; const AText: string);
    procedure AskText(const ALabel: string);
    procedure ProposeEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure Cancelled(Sender: TObject);
    function EditDialog(var AItem: TAIReviewItem; const AError: string): Boolean;
    procedure SetReadOnly(AValue: Boolean);
    procedure PlaceTop;
    procedure After(AOk: Boolean; const AErr: string);
    function Decide(const AItem: TAIReviewItem): Boolean;
  protected
    procedure Resize; override;
    procedure VisibleChanged; override;
  public
    AsIs: Boolean;                // aprovada sem mudar nada: OnApproved pergunta por aqui
    Side: TPJReviewSide;
    OnChanged, OnShow, OnApproved: TNotifyEvent;
    OnTalk, OnStatus: TPJSheetEvent;
    OnConsent: TPJSheetConsent;
    OnAsk: TPJSheetAsk;
    OnEdit: TPJReviewEdit;          // para teste
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
    procedure ProjectOpened;
    procedure Rebuild;
    procedure Relabel;
    procedure Open;
    { em revisao, sem duvida aberta }
    function Active: Boolean;
    function CanAct: Boolean;
    function HasAI: Boolean;
    { a atividade da vez; '' = todas conferidas }
    function Current: string;
    { ha proposta para a da vez }
    function HasProposal: Boolean;
    { a IA prepara todas as que faltam, ou refaz a de uma com o que a pessoa disse }
    procedure Propose(const AOnly: string = ''; const AWish: string = '');
    procedure Accept(const APayer: string = '');
    procedure ConfirmSame;
    procedure Change;
    procedure Disagree;
    procedure Refuse(const AReason: string);
    procedure Back;
    procedure Approve;
    procedure KeepAsIs;
    procedure Talk;
    procedure Retry(Sender: TObject);
    function Running: Boolean;
    { a aprovacao de outra pessoa vem depois desta }
    function GoesToApprover: Boolean;
    function ApproveCaption: string;
    function Who: string;
    function Card(out M: TAIChatItem): Boolean;
    procedure CardPress(const ACaption: string);
    function Button(A: TPJReviewAct): TSuiteButton;
    function Row(I: Integer): TPJReviewRow;
    function RowCount: Integer;
    function QuestionText: string;
    { o texto da linha, como a pessoa le }
    function RowText(I: Integer): string;
    property Sum: TPJReviewSum read FSum;
    property Table: TPJReviewTable read FTable;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly;
  end;

  TPJReviewSideAct = (sdPropose, sdApprove, sdBack, sdTalk);

  TPJReviewSide = class(TPanel)
  private
    FPanel: TPJReviewPanel;
    FBox: TScrollBox;
    FCells: array[0..4, 0..2] of TLabel;
    FTitle, FText, FNote: TLabel;
    FButtons: array[TPJReviewSideAct] of TSuiteButton;
    FLaying: Boolean;
    procedure Click(Sender: TObject);
    procedure AskChanged(Sender: TObject);
    procedure Place;
  protected
    procedure Resize; override;
  public
    Ask: TPJAskPanel;
    constructor CreateFor(AOwner: TComponent; APanel: TPJReviewPanel);
    procedure Rebuild;
    function Button(A: TPJReviewSideAct): TSuiteButton;
    function CellText(ARow, ACol: Integer): string;
    function BodyText: string;
    function NoteText: string;
  end;

{ "15/01/2029 16:00", ou so o dia quando a hora e a mesma }
function PJFinishText(D: TDateTime): string;

implementation

uses multiproject_repactdlg, multiproject_review_ai, multiproject_sheet_ai;

const
  KEPT = 'O que você já decidiu está guardado.';
  { fundo e texto da etiqueta: o nome vem junto, nunca so a cor }
  PILL_BACK: array[TAIReviewImpact] of TColor = ($00E7FCDC, $00C7F3FE, $00E2E2FE);
  PILL_TEXT: array[TAIReviewImpact] of TColor = ($00346516, $000E4092, $001B1B99);

function PJFinishText(D: TDateTime): string;
begin
  Result := FormatDateTime('dd"/"mm"/"yyyy hh":"nn', D);
end;

procedure Run(var R: TPJRuns; const AText: string; AStyle: TPJRunStyle);
begin
  if AText = '' then Exit;
  SetLength(R, Length(R) + 1); R[High(R)].Text := AText; R[High(R)].Style := AStyle;
end;

{ ---------------- a tabela ---------------- }

constructor TPJReviewTable.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True; DoubleBuffered := True; Color := clSuiteCard;
  FPanel := AOwner as TPJReviewPanel;
end;

{ texto corrido com partes riscadas e em negrito; quebra por palavra. Devolve a altura }
function TPJReviewTable.Cell(AX, AY, AWidth: Integer; const R: TPJRuns; ADraw, AFaint: Boolean): Integer;
var I, X, Y, LH, W: Integer; S, Word_: string; P: Integer; Space: Boolean;
begin
  X := 0; Y := 0; Canvas.Font.Assign(Font); LH := Canvas.TextHeight('Ág') + PJPx(3);
  for I := 0 to High(R) do
  begin
    Canvas.Font.Assign(Font); Canvas.Font.Color := clSuiteText;
    case R[I].Style of
      rsMuted: Canvas.Font.Color := clSuiteMuted;
      rsOld: begin Canvas.Font.Color := clSuiteMuted; Canvas.Font.Style := [fsStrikeOut]; end;
      rsNew: Canvas.Font.Style := [fsBold];
    end;
    if AFaint then Canvas.Font.Color := clSuiteMuted;
    S := R[I].Text; Space := (I > 0) and (X > 0);
    while S <> '' do
    begin
      if S[1] = #10 then begin X := 0; Inc(Y, LH); Delete(S, 1, 1); Space := False; Continue; end;
      if S[1] = ' ' then begin Space := X > 0; Delete(S, 1, 1); Continue; end;
      P := 1; while (P <= Length(S)) and not (S[P] in [' ', #10]) do Inc(P);
      Word_ := Copy(S, 1, P - 1); Delete(S, 1, P - 1);
      if Space then Word_ := ' ' + Word_;
      W := Canvas.TextWidth(Word_);
      if (X > 0) and (X + W > AWidth) then begin X := 0; Inc(Y, LH); Word_ := TrimLeft(Word_); W := Canvas.TextWidth(Word_); end;
      if ADraw then
      begin
        Canvas.Brush.Style := bsClear;
        { o espaco antes da palavra nao e riscado }
        if (Word_[1] = ' ') and (R[I].Style = rsOld) and (X > 0) then
        begin Canvas.TextOut(AX + X + W - Canvas.TextWidth(TrimLeft(Word_)), AY + Y, TrimLeft(Word_)); end
        else Canvas.TextOut(AX + X, AY + Y, Word_);
      end;
      Inc(X, W); Space := False;
    end;
  end;
  Result := Y; if Length(R) > 0 then Inc(Result, LH);
end;

function TPJReviewTable.Layout(ADraw: Boolean): Integer;
var C: array[0..5] of Integer; I, Y, H, P, W, BH: Integer; F: TPJRuns; A: TPJReviewAct; X, L: Integer; Any: Boolean;

  procedure Head(ACol: Integer; const S: string);
  begin
    if ADraw then begin Canvas.Font.Assign(Font); Canvas.Font.Size := Max(7, Font.Size - 1); Canvas.Font.Style := [fsBold]; Canvas.Font.Color := clSuiteMuted; Canvas.Brush.Style := bsClear; Canvas.TextOut(C[ACol], PJPx(8), S); end;
  end;

begin
  P := PJPx(10); W := Max(PJPx(300), ClientWidth);
  FNarrow := W < PJPx(620);
  C[0] := P; C[1] := P + Max(PJPx(104), W * 17 div 100); C[2] := C[1] + PJPx(92);
  C[5] := W - PJPx(84);
  if FNarrow then begin C[3] := C[5]; C[4] := C[5]; end
  else begin C[4] := C[5] - PJPx(96); C[3] := C[4] - PJPx(84); end;
  Head(0, PJT('Atividade')); Head(1, PJT('Impacto')); Head(2, PJT('O que muda'));
  if not FNarrow then begin Head(3, PJT('Prazo')); Head(4, PJT('Custo')); end;
  Y := PJPx(32);
  if ADraw then begin Canvas.Pen.Color := clSuiteBorder; Canvas.Line(0, Y - 1, W, Y - 1); end;
  for I := 0 to High(Rows) do
  begin
    H := PJPx(20); F := nil;
    if Rows[I].Kind = rkNow then Run(F, Trim(Rows[I].Id + ' ' + Rows[I].Name), rsNew) else Run(F, Trim(Rows[I].Id + ' ' + Rows[I].Name), rsPlain);
    { mede primeiro; o fundo da linha da vez vem antes do texto }
    H := Max(H, Cell(C[0], Y, C[1] - C[0] - P, F, False, False));
    H := Max(H, Cell(C[2], Y, C[3] - C[2] - P, Rows[I].What, False, False));
    if not FNarrow then begin H := Max(H, Cell(C[3], Y, C[4] - C[3] - P, Rows[I].Time, False, False)); H := Max(H, Cell(C[4], Y, C[5] - C[4] - P, Rows[I].Cost, False, False)); end;
    BH := 0;
    if Rows[I].Kind = rkNow then
    begin
      { os botoes embaixo do que muda, em quantas linhas precisar }
      X := C[2]; L := 0; Any := False;
      for A := Low(A) to High(A) do
        if (FPanel.FButtons[A] <> nil) and FPanel.FButtons[A].Visible then
        begin
          Any := True;
          BH := PJButtonNeeds(FPanel.FButtons[A], False) + PJPx(28);
          if (X > C[2]) and (X + BH > W - P) then begin X := C[2]; Inc(L); end;
          if not ADraw then FPanel.FButtons[A].SetBounds(X, Y + H + PJPx(14) + L * PJPx(40), Min(BH, W - P - X), PJPx(34));
          Inc(X, BH + PJPx(8));
        end;
      if Any then BH := (L + 1) * PJPx(40) + PJPx(8) else BH := 0;
    end;
    if Rows[I].Kind = rkNow then begin NowTop := Y; NowBottom := Y + H + BH + PJPx(16); end;
    if ADraw then
    begin
      if Rows[I].Kind = rkNow then
      begin
        Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := $00FFF6EF; Canvas.FillRect(0, Y, W, Y + H + BH + PJPx(16));
        if Focused then begin Canvas.Pen.Color := clSuitePrimary; Canvas.Brush.Style := bsClear; Canvas.Rectangle(0, Y, W, Y + H + BH + PJPx(16)); end;
      end;
      Cell(C[0], Y + PJPx(8), C[1] - C[0] - P, F, True, Rows[I].Kind = rkNext);
      Cell(C[2], Y + PJPx(8), C[3] - C[2] - P, Rows[I].What, True, Rows[I].Kind = rkNext);
      if not FNarrow then
      begin
        Cell(C[3], Y + PJPx(8), C[4] - C[3] - P, Rows[I].Time, True, Rows[I].Kind = rkNext);
        Cell(C[4], Y + PJPx(8), C[5] - C[4] - P, Rows[I].Cost, True, Rows[I].Kind = rkNext);
      end;
      if Rows[I].HasImpact then
      begin
        Canvas.Font.Assign(Font); Canvas.Font.Size := Max(7, Font.Size - 1); Canvas.Font.Style := [fsBold]; Canvas.Font.Color := PILL_TEXT[Rows[I].Impact];
        Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := PILL_BACK[Rows[I].Impact]; Canvas.Pen.Color := PILL_BACK[Rows[I].Impact];
        X := Min(C[2] - C[1] - PJPx(4), Canvas.TextWidth(ReviewImpactCaption(Rows[I].Impact)) + PJPx(16));
        Canvas.RoundRect(C[1], Y + PJPx(7), C[1] + X, Y + PJPx(27), PJPx(18), PJPx(18));
        Canvas.Brush.Style := bsClear; Canvas.TextOut(C[1] + PJPx(8), Y + PJPx(17) - Canvas.TextHeight('A') div 2, ReviewImpactCaption(Rows[I].Impact));
      end;
      F := nil; Run(F, Rows[I].Status, rsPlain); Cell(C[5], Y + PJPx(8), W - C[5] - PJPx(4), F, True, Rows[I].Kind = rkNext);
      Canvas.Pen.Color := clSuiteBorder; Canvas.Line(0, Y + H + BH + PJPx(16), W, Y + H + BH + PJPx(16));
    end;
    Inc(Y, H + BH + PJPx(17));
  end;
  Result := Y + PJPx(8);
end;

procedure TPJReviewTable.Place;
var H: Integer;
begin
  if not HandleAllocated then Exit;
  H := Layout(False);
  if Height <> H then Height := H;
  Invalidate;
end;

procedure TPJReviewTable.Paint;
begin
  Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := clSuiteCard; Canvas.FillRect(ClientRect);
  Layout(True);
end;

procedure TPJReviewTable.Resize;
begin
  inherited Resize;
  Place;
end;

procedure TPJReviewTable.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then SetFocus;
end;

procedure TPJReviewTable.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  Press(Key, Shift);
end;

procedure TPJReviewTable.Press(var Key: Word; Shift: TShiftState);
begin
  if Shift <> [] then Exit;
  case Key of
    VK_UP: begin Key := 0; FPanel.Back; end;
    VK_RETURN:
      { so quando ha uma saida principal; quem paga e uma escolha }
      if FPanel.FButtons[raAccept].Visible then begin Key := 0; FPanel.Accept; end
      else if FPanel.FButtons[raSame].Visible then begin Key := 0; FPanel.ConfirmSame; end;
  end;
end;

procedure TPJReviewTable.DoEnter;
begin
  inherited DoEnter; Invalidate;
end;

procedure TPJReviewTable.DoExit;
begin
  inherited DoExit; Invalidate;
end;

{ ---------------- o centro ---------------- }

const
  CAPTIONS: array[TPJReviewAct] of string = ('Aceitar', 'Aceitar, o projeto paga', 'Aceitar, outra pessoa paga', 'Mudar…', 'Não concordo', '', 'Uma por uma', 'Não muda, porque…', 'Refazer a proposta', 'Deixar como está hoje');

constructor TPJReviewPanel.CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
var A: TPJReviewAct;

  function Text(AParent: TWinControl; ABold: Boolean): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := AParent; Result.AutoSize := False; Result.ShowAccelChar := False; Result.WordWrap := True;
    Result.Font.Color := clSuiteText; if ABold then Result.Font.Style := [fsBold];
  end;

begin
  inherited Create(AOwner);
  FDoc := ADoc; FAsker := AAsker;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteSurface;
  FTop := TPanel.Create(Self); FTop.Parent := Self; FTop.Align := alTop; FTop.BevelOuter := bvNone; FTop.Color := clSuiteCard; FTop.Height := PJPx(110);
  FTop.BorderSpacing.Around := PJPx(14); FTop.BorderSpacing.Bottom := 0;
  FQuestion := Text(FTop, True); FAnswer := Text(FTop, False); FTitle := Text(FTop, True); FCount := Text(FTop, False); FCount.Font.Color := clSuiteMuted; FCount.Alignment := taRightJustify;
  FBox := TScrollBox.Create(Self); FBox.Parent := Self; FBox.Align := alClient; FBox.BorderStyle := bsNone; FBox.Color := clSuiteCard;
  FBox.BorderSpacing.Around := PJPx(14); FBox.BorderSpacing.Top := 0;
  FBox.HorzScrollBar.Visible := False; FBox.VertScrollBar.Tracking := True;
  FTable := TPJReviewTable.Create(Self); FTable.Parent := FBox; FTable.Align := alTop;
  for A := Low(A) to High(A) do
  begin
    FButtons[A] := TSuiteButton.Create(Self); FButtons[A].Parent := FTable; FButtons[A].Tag := Ord(A); FButtons[A].TabStop := True; FButtons[A].Visible := False; FButtons[A].OnClick := @ButtonClick;
    if A in [raAccept, raSame, raProject, raRedo] then FButtons[A].SetLook(sbsSolid, clSuitePrimary) else FButtons[A].SetLook(sbsOutline, clSuitePrimary);
  end;
  Side := TPJReviewSide.CreateFor(AOwner, Self);
end;

procedure TPJReviewPanel.VisibleChanged;
begin
  inherited VisibleChanged;
  if Visible and (Side <> nil) then Rebuild;
end;

procedure TPJReviewPanel.Resize;
begin
  inherited Resize;
  if Side <> nil then begin PlaceTop; FTable.Place; end;
end;

procedure TPJReviewPanel.PlaceTop;
var Y, W, H: Integer; Bmp: TBitmap;

  procedure Put(L: TLabel);
  begin
    if L.Caption = '' then begin L.SetBounds(PJPx(10), Y, W, 0); Exit; end;
    Bmp.Canvas.Font.Assign(L.Font); H := PJTextRect(Bmp.Canvas, L.Caption, W).Bottom + PJPx(3);
    L.SetBounds(PJPx(10), Y, W, H); Inc(Y, H + PJPx(3));
  end;

begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4); W := Max(PJPx(200), ClientWidth - PJPx(50)); Y := PJPx(8);
    Put(FQuestion); Put(FAnswer); Inc(Y, PJPx(10));
    FTitle.SetBounds(PJPx(10), Y, W * 2 div 3, PJPx(22)); FCount.SetBounds(PJPx(10) + W * 2 div 3, Y, W - W * 2 div 3, PJPx(22));
    H := Y + PJPx(26); if FTop.Height <> H then FTop.Height := H;
  finally Bmp.Free; end;
end;

function TPJReviewPanel.Who: string;
begin
  Result := Trim(FDoc.Author); if Result = '' then Result := PJT('Você');
end;

function TPJReviewPanel.HasAI: Boolean;
var S: TPJAskSpec; Why: string;
begin
  Result := PJLoadAskSpec(S, Why);
end;

function TPJReviewPanel.Active: Boolean;
begin
  Result := (FDoc.Mode = pmAssisted) and (FDoc.Reviews.ActiveIndex >= 0) and (FDoc.Decisions.OpenCount = 0);
end;

function TPJReviewPanel.CanAct: Boolean;
begin
  Result := Active and not FReadOnly and not FRunning;
end;

function TPJReviewPanel.Running: Boolean;
begin
  Result := FRunning;
end;

function TPJReviewPanel.Current: string;
var L: TPJStrings;
begin
  Result := '';
  if FDoc.Reviews.ActiveIndex < 0 then Exit;
  L := PJReviewPending(FDoc); if L <> nil then Result := L[0];
end;

function TPJReviewPanel.HasProposal: Boolean;
var It: TAIReviewItem;
begin
  Result := (Current <> '') and FDoc.Reviews.FindProposal(Current, It);
end;

function TPJReviewPanel.GoesToApprover: Boolean;
begin
  Result := (FDoc.Docs.Count > 0) and (FDoc.Approval.Rules.Need = aanNeeded) and (FDoc.Approval.Rules.Change <> aacNever);
end;

function TPJReviewPanel.ApproveCaption: string;
begin
  if GoesToApprover then Result := PJT('Enviar para aprovação') else Result := Format(PJT('Aprovar a revisão %s'), [FDoc.Revision]);
end;

procedure TPJReviewPanel.Say(const S: string);
begin
  if (S <> '') and Assigned(OnStatus) then OnStatus(Self, S);
end;

procedure TPJReviewPanel.Changed;
begin
  Rebuild;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJReviewPanel.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue; Rebuild;
end;

procedure TPJReviewPanel.ProjectOpened;
begin
  FRunning := False; FDispute := ''; FDisputed := ''; FSplit := False; FCycle := '';
  Side.Ask.Clear; Rebuild;
end;

procedure TPJReviewPanel.Relabel;
begin
  Rebuild;
end;

procedure TPJReviewPanel.Open;
begin
  if Assigned(OnShow) then OnShow(Self);
  Rebuild;
  if FTable.CanFocus then FTable.SetFocus;
end;

{ ---------------- as linhas ---------------- }

procedure TPJReviewPanel.Rebuild;
var C: TAIReviewCycle; Draft, Preview: TPJProject; L: TPJStrings; It: TAIReviewItem; X: TAIReviewItems; I, K, D: Integer; Err, S, Why: string; A: TPJReviewAct; On_: set of TPJReviewAct; Free_: Boolean;

  { R$ e o valor na mesma linha }
  function Money(V: Double): string;
  begin
    Result := StringReplace(AIFormatMoney(V), ' ', #$C2#$A0, [rfReplaceAll]);
  end;

  { o que muda, menos o que tem coluna propria }
  procedure Fill(var R: TPJReviewRow; const J: TAIReviewItem; AAfter: TPJProject);
  var N: Integer; B: TPJTask; Before, Then_: Double; O, W: string;
  begin
    R.HasImpact := True; R.Impact := J.Impact; R.Refused := J.Decision = ardRefused;
    B := FDoc.FindTask(J.Ref);
    for N := 0 to High(J.Changes) do
      if (FTable.FNarrow or not ((J.Changes[N].Field = 'duration') or (J.Changes[N].Field = 'cost'))) and (J.Changes[N].Field <> 'payer') then
      begin
        if R.What <> nil then Run(R.What, #10, rsPlain);
        Run(R.What, PJChangeCaption(J.Changes[N]), rsPlain);
        O := PJChangeValue(FDoc, J.Changes[N], False); W := PJChangeValue(FDoc, J.Changes[N], True);
        if R.Refused then begin Run(R.What, O, rsPlain); if W <> '' then Run(R.What, '(' + Format(PJT('proposto: %s'), [W]) + ')', rsMuted); end
        else begin Run(R.What, O, rsOld); if (W = '') and (O <> '') then W := PJT('sai'); Run(R.What, W, rsNew); end;
      end;
    if (J.Answer <> '') and (J.Decision in [ardRefused, ardEdited]) then O := J.Answer else O := J.Note;
    if O <> '' then begin if R.What <> nil then Run(R.What, #10, rsPlain); Run(R.What, O, rsMuted); end;
    for N := 0 to High(J.Changes) do
      if J.Changes[N].Field = 'payer' then Run(R.What, #10 + PJChangeCaption(J.Changes[N]) + ': ' + PJChangeValue(FDoc, J.Changes[N], True), rsMuted);
    if B = nil then Exit;
    if not FDoc.HasChildren(FDoc.IndexOfId(B.Id)) and (B.Kind <> tkMilestone) then
    begin
      O := FDoc.FormatDur(B.Duration); W := O;
      if (AAfter <> nil) and (AAfter.FindTask(B.Id) <> nil) then W := AAfter.FormatDur(AAfter.FindTask(B.Id).Duration);
      if W = O then Run(R.Time, O, rsPlain) else begin Run(R.Time, O, rsOld); Run(R.Time, W, rsNew); end;
    end;
    Before := AICostTotal(FDoc.TaskCost(B.Id)); Then_ := Before;
    if AAfter <> nil then Then_ := AICostTotal(AAfter.TaskCost(B.Id));
    if Abs(Before - Then_) < 0.005 then begin if Before > 0.004 then Run(R.Cost, Money(Before), rsPlain); end
    else begin Run(R.Cost, Money(Before), rsOld); Run(R.Cost, Money(Then_), rsNew); end;
  end;

  function Blank(const AId: string; AKind: TPJRowKind): TPJReviewRow;
  begin
    Result := Default(TPJReviewRow); Result.Id := AId; Result.Kind := AKind;
    if FDoc.FindTask(AId) <> nil then Result.Name := FDoc.FindTask(AId).Name;
  end;

  procedure Put(const R: TPJReviewRow);
  begin
    SetLength(FTable.Rows, Length(FTable.Rows) + 1); FTable.Rows[High(FTable.Rows)] := R;
  end;

var R: TPJReviewRow;
begin
  if FBuilding or (Side = nil) then Exit;
  FBuilding := True; Draft := nil; Preview := nil; On_ := []; FSame := nil;
  try
    SetLength(FTable.Rows, 0); FSum := Default(TPJReviewSum);
    I := FDoc.Reviews.ActiveIndex;
    if (FDoc.Mode <> pmAssisted) or (I < 0) then
    begin
      FQuestion.Caption := PJT('Nenhuma revisão em andamento.'); FAnswer.Caption := PJT('Ela começa quando uma dúvida é respondida com tarefas já em produção.'); FTitle.Caption := ''; FCount.Caption := '';
    end
    else if Visible or Side.Visible then
    begin
      C := FDoc.Reviews[I]; if C.Id <> FCycle then begin FCycle := C.Id; FSplit := False; FDispute := ''; FDisputed := ''; end;
      D := FDoc.Decisions.IndexOf(C.Reason); FQuestion.Caption := C.Reason; FAnswer.Caption := '';
      if D >= 0 then
      begin
        FQuestion.Caption := C.Reason + ': ' + FDoc.Decisions[D].Question;
        S := ''; if FDoc.Decisions[D].Origin <> '' then S := Format(PJT('Origem: %s'), [FDoc.Decisions[D].Origin]);
        if FDoc.Decisions[D].Ref <> '' then S := Trim(S + ', ' + FDoc.Decisions[D].Ref);
        if S <> '' then S := S + '. ';
        FAnswer.Caption := S + Format(PJT('Resposta: %s'), [FDoc.Decisions[D].Answer]);
      end;
      FTitle.Caption := PJT('Impacto, atividade por atividade');
      L := PJReviewPending(FDoc);
      FCount.Caption := Format(PJT('%d de %d conferidas'), [Length(C.Items), Length(C.Items) + Length(L)]);
      Draft := PJReviewDraft(FDoc, Err); FSum := PJReviewSum(FDoc, Draft);
      Free_ := CanAct;
      for I := 0 to High(C.Items) do
      begin
        R := Blank(C.Items[I].Ref, rkDone); Fill(R, C.Items[I], Draft);
        case C.Items[I].Decision of
          ardRefused: R.Status := PJT('recusada');
          ardEdited: R.Status := '✓ ' + PJT('mudada');
          ardAccepted: if C.Items[I].Impact = ariNone then R.Status := '✓' else R.Status := '✓ ' + PJT('aceita');
          else R.Status := '✓';
        end;
        Put(R);
      end;
      if not FSplit then FSame := PJReviewSame(FDoc);
      if Length(FSame) < 2 then FSame := nil;
      if FSame <> nil then
      begin
        R := Default(TPJReviewRow); R.Kind := rkNow; R.HasImpact := True; R.Name := Format(PJT('%d atividades'), [Length(FSame)]); R.Status := PJT('agora');
        Run(R.What, Format(PJT('Estas %d atividades não mudam:'), [Length(FSame)]), rsPlain);
        for S in FSame do begin FDoc.Reviews.FindProposal(S, It); Run(R.What, #10 + S + ' ' + FDoc.FindTask(S).Name + ':', rsNew); Run(R.What, It.Note, rsMuted); end;
        Put(R);
        if Free_ then On_ := [raSame, raSplit];
      end
      else if L <> nil then
      begin
        R := Blank(L[0], rkNow); R.Status := PJT('agora');
        if FDoc.Reviews.FindProposal(L[0], It) then
        begin
          S := '';
          case It.Decision of
            ardAccepted: S := PJT('Antes da dúvida nova, você tinha aceitado.');
            ardEdited: S := PJT('Antes da dúvida nova, você tinha mudado assim.');
            ardRefused: S := Format(PJT('Antes da dúvida nova, você tinha recusado: %s'), [It.Answer]);
          end;
          { quem paga e perguntado de novo }
          K := High(It.Changes); if (K >= 0) and (It.Changes[K].Field = 'payer') then SetLength(It.Changes, K);
          SetLength(X, 1); X[0] := It; X[0].Decision := ardAccepted; Preview := PJReviewDraft(FDoc, Why, X);
          It.Decision := ardNone; Fill(R, It, Preview);
          if Preview = nil then Run(R.What, #10 + PJTMsg(Why), rsNew);
          if S <> '' then Run(R.What, #10 + S, rsMuted);
          if (FDisputed <> L[0]) and PJReviewNeedsPayer(FDoc, It) then
          begin
            Run(R.What, #10 + Format(PJT('Já estava pronta e custou %s. Quem paga para refazer?'), [AIFormatMoney(AICostTotal(FDoc.TaskCost(L[0])))]), rsNew);
            On_ := [raProject, raOther, raChange, raDisagree];
          end
          else On_ := [raAccept, raChange, raDisagree];
          if (It.Impact = ariNone) and (It.Changes = nil) then FButtons[raAccept].Caption := PJT('Conferi') else FButtons[raAccept].Caption := PJT(CAPTIONS[raAccept]);
          if (FDisputed = L[0]) and (FDispute <> '') then
          begin
            Run(R.What, #10 + Format(PJT('Você disse: %s'), [FDispute]), rsNew);
            On_ := [raKeep, raChange]; if HasAI then Include(On_, raRedo);
          end;
        end
        else
        begin
          if FRunning then Run(R.What, PJT('Preparando as propostas'), rsMuted)
          else Run(R.What, PJT('Ainda sem proposta. Diga o que muda, ou por que não muda.'), rsMuted);
          On_ := [raNone, raChange];
        end;
        if not Free_ then On_ := [];
        Put(R);
      end;
      K := Max(1, Length(FSame));
      for I := K to High(L) do begin R := Blank(L[I], rkNext); Run(R.What, PJT('Ainda não conferida'), rsMuted); Put(R); end;
      if FDoc.Decisions.OpenCount > 0 then FCount.Caption := PJT('Parada por dúvida nova');
    end;
    for A := Low(A) to High(A) do
    begin
      if A = raSame then FButtons[A].Caption := Format(PJT('Conferi as %d'), [Length(FSame)])
      else if A <> raAccept then FButtons[A].Caption := PJT(CAPTIONS[A])
      else if not (A in On_) then FButtons[A].Caption := PJT(CAPTIONS[A]);
      FButtons[A].Visible := A in On_;
    end;
    PlaceTop; FTable.Place; Side.Rebuild;
  finally
    Draft.Free; Preview.Free; FBuilding := False;
  end;
  { a da vez sempre a vista }
  if FTable.HandleAllocated and Visible then
    if (FTable.NowBottom - FBox.VertScrollBar.Position > FBox.ClientHeight) or (FTable.NowTop < FBox.VertScrollBar.Position) then
      FBox.VertScrollBar.Position := Max(0, Min(FTable.NowTop - PJPx(80), FTable.Height - FBox.ClientHeight));
end;

{ ---------------- decidir ---------------- }

procedure TPJReviewPanel.ButtonClick(Sender: TObject);
begin
  if FTable.CanFocus then FTable.SetFocus;
  case TPJReviewAct(TSuiteButton(Sender).Tag) of
    raAccept: Accept;
    raProject: Accept('project');
    raOther: Accept('other');
    raChange: Change;
    raDisagree: Disagree;
    raSame: ConfirmSame;
    raSplit: begin FSplit := True; Rebuild; end;
    raNone: begin FAskKind := akNone; AskText(Format(PJT('Por que a %s não muda?'), [Current])); end;
    raRedo: Propose(FDisputed, FDispute);
    raKeep: Refuse(FDispute);
  end;
end;

procedure TPJReviewPanel.After(AOk: Boolean; const AErr: string);
var S: string;
begin
  if AOk then begin FDispute := ''; FDisputed := ''; end;
  Changed;
  if not AOk then begin Say(AErr); Exit; end;
  S := Current;
  if S = '' then Say(PJT('Tudo conferido. Falta aprovar a revisão.'))
  else Say(Format(PJT('Conferida. Faltam %d; a próxima é %s.'), [Length(PJReviewPending(FDoc)), S]));
end;

function TPJReviewPanel.Decide(const AItem: TAIReviewItem): Boolean;
var Err: string;
begin
  Result := PJReviewDecide(FDoc, AItem, Err);
  After(Result, Err);
end;

procedure TPJReviewPanel.Accept(const APayer: string);
var It: TAIReviewItem; K: Integer;
begin
  if not CanAct or not FDoc.Reviews.FindProposal(Current, It) then Exit;
  It.Decision := ardAccepted; It.Answer := '';
  { mudada pela pessoa, so faltava quem paga }
  if (APayer <> '') and SameText(It.By, Who) then begin It.Decision := ardEdited; It.Answer := It.Note; end;
  K := High(It.Changes); if (K >= 0) and (It.Changes[K].Field = 'payer') then SetLength(It.Changes, K);
  if APayer <> '' then begin SetLength(It.Changes, Length(It.Changes) + 1); It.Changes[High(It.Changes)] := AIReviewChange('payer', '', '', APayer); end;
  Decide(It);
end;

procedure TPJReviewPanel.ConfirmSame;
var S, Err: string; It: TAIReviewItem; Ok: Boolean;
begin
  if not CanAct or (FSame = nil) then Exit;
  { cada uma com o proprio registro e o proprio motivo }
  Ok := True; Err := '';
  FDoc.BeginChange('Conferir na revisão');
  try
    for S in FSame do
      if Ok and FDoc.Reviews.FindProposal(S, It) then begin It.Decision := ardAccepted; It.Answer := ''; Ok := PJReviewDecide(FDoc, It, Err); end;
  finally FDoc.EndChange; end;
  After(Ok, Err);
end;

function TPJReviewPanel.EditDialog(var AItem: TAIReviewItem; const AError: string): Boolean;
var D: TPJRepactDialog;
begin
  if Assigned(OnEdit) then Exit(OnEdit(AItem, AError));
  D := TPJRepactDialog.CreateFor(Self, FDoc, AItem, AError);
  try Result := D.ShowModal = mrOK; if Result then AItem := D.Collect; finally D.Free; end;
end;

procedure TPJReviewPanel.Change;
var It: TAIReviewItem; Err, Id: string; I: Integer; Old: TAIReviewChange; Had: Boolean;
begin
  if not CanAct or (Current = '') then Exit;
  Id := Current;
  if not FDoc.Reviews.FindProposal(Id, It) then begin It := Default(TAIReviewItem); It.Ref := Id; It.By := Who; end;
  It.Answer := ''; if FDisputed = Id then It.Answer := FDispute;
  Had := False; Old := Default(TAIReviewChange); Err := '';
  repeat
    if not EditDialog(It, PJTMsg(Err)) then begin Rebuild; Exit; end;
    It.Decision := ardEdited;
    for I := 0 to High(It.Changes) do if It.Changes[I].Field = 'payer' then begin Had := True; Old := It.Changes[I]; end;
    { quem paga e perguntado na tabela: a proposta mudada fica la, esperando }
    if PJReviewNeedsPayer(FDoc, It) and not Had then
    begin
      It.Note := It.Answer; It.By := Who; It.Decision := ardNone;
      FDoc.BeginChange('Mudar a proposta');
      try FDoc.Reviews.Propose(It); finally FDoc.EndChange; end;
      FDispute := ''; FDisputed := ''; Changed; Say(PJT('Falta dizer quem paga para refazer.'));
      Exit;
    end;
    if PJReviewDecide(FDoc, It, Err) then begin After(True, ''); Exit; end;
  until Assigned(OnEdit);
  After(False, Err);
end;

procedure TPJReviewPanel.AskText(const ALabel: string);
begin
  FAskTask := Current;
  if Assigned(OnAsk) then OnAsk(ALabel, '', @Answered);
end;

procedure TPJReviewPanel.Disagree;
begin
  if not CanAct or (Current = '') then Exit;
  FAskKind := akDispute; AskText(Format(PJT('Por que você não concorda com a proposta da %s?'), [Current + ' ' + FDoc.FindTask(Current).Name]));
end;

procedure TPJReviewPanel.Answered(Sender: TObject; const AText: string);
var It: TAIReviewItem;
begin
  if not CanAct or (Current <> FAskTask) or (Trim(AText) = '') then Exit;
  if FAskKind = akNone then
  begin
    It := Default(TAIReviewItem); It.Ref := Current; It.Note := Trim(AText); It.By := Who; It.Decision := ardAccepted;
    Decide(It);
    Exit;
  end;
  { recusar, ou pedir outra proposta: a pessoa escolhe na linha }
  FDisputed := Current; FDispute := Trim(AText);
  Open;
end;

procedure TPJReviewPanel.Refuse(const AReason: string);
var It: TAIReviewItem;
begin
  if not CanAct or not FDoc.Reviews.FindProposal(Current, It) then Exit;
  It.Decision := ardRefused; It.Answer := AReason;
  Decide(It);
end;

procedure TPJReviewPanel.Back;
var S: string;
begin
  if not CanAct then Exit;
  S := PJReviewBack(FDoc);
  if S = '' then Exit;
  FSplit := True; FDispute := ''; FDisputed := '';
  Changed; Say(Format(PJT('Voltei para a %s.'), [S]));
end;

procedure TPJReviewPanel.Talk;
var S: string; D: Integer;
begin
  S := Current; if S <> '' then S := S + ' ' + FDoc.FindTask(S).Name;
  D := FDoc.Decisions.IndexOf(FCycle); if (S = '') and (D >= 0) then S := FDoc.Decisions[D].Id;
  if Assigned(OnTalk) then OnTalk(Self, S);
end;

procedure TPJReviewPanel.Approve;
var Err, Rev: string;
begin
  if not CanAct then Exit;
  Rev := FDoc.Revision;
  if not PJReviewApprove(FDoc, Who, Err) then begin Rebuild; Say(Err); Exit; end;
  Err := Format(PJT('Revisão %s aprovada. O projeto já está com o novo combinado (Ctrl+Z desfaz).'), [Rev]);
  if Assigned(OnApproved) then OnApproved(Self);
  Changed; Say(Err);
end;

{ a pessoa nao quer refazer: a resposta fica, e a producao continua }
procedure TPJReviewPanel.KeepAsIs;
var Err: string;
begin
  if not CanAct then Exit;
  if not PJReviewKeep(FDoc, Who, Err) then begin Changed; Say(Err); Exit; end;
  PJKeepSheets(FDoc, Who, True);
  AsIs := True;
  try if Assigned(OnApproved) then OnApproved(Self); finally AsIs := False; end;
  Changed; Say(PJT('Nada muda nas atividades. O trabalho continua de onde parou.'));
end;

{ ---------------- a IA ---------------- }

procedure TPJReviewPanel.Propose(const AOnly, AWish: string);
var Spec: TPJAskSpec;
begin
  if not CanAct or FAsker.Busy or (Current = '') then Exit;
  if not FAsker.Configured(Spec, Side.Ask, KEPT) then begin Changed; Exit; end;
  if (AOnly = '') and Assigned(OnConsent) then
    if not OnConsent(PJT('Preparar a revisão'), Format(PJT('A dúvida, a resposta e as fichas das atividades vão para %s, para ela propor o que muda em cada uma. Nenhum arquivo é enviado, e nada muda no projeto até você aprovar.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)])) then Exit;
  FRunning := True; FOnly := AOnly;
  Spec.MaxTokens := 8000; Spec.Temperature := 0.1;
  Spec.System := 'Você revisa projetos de engenharia com cuidado. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJRepactPrompt(FDoc, AOnly, AWish); Spec.Context := PJSheetContext(FDoc, AOnly); Spec.Check := @PJCheckRepact;
  FAsker.OnCancelled := @Cancelled;
  if not FAsker.Start(Spec, Side.Ask, 'Preparando as propostas', KEPT, @ProposeEnd) then FRunning := False;
  Changed;
  if FRunning then Say(PJT('Preparando as propostas'));
end;

procedure TPJReviewPanel.Cancelled(Sender: TObject);
begin
  FRunning := False; Side.Ask.Clear; Changed;
end;

procedure TPJReviewPanel.ProposeEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var Why, S: string; It: TAIReviewItem; N, K: Integer; L: TPJStrings;
begin
  if not FRunning then Exit;
  FRunning := False;
  if not AOk then begin Changed; Exit; end;
  Side.Ask.Clear;
  if not PJImportRepact(FDoc, AAnswer, FOnly, AModel, Why) then begin Changed; Say(Format(PJT('Proposta recusada: %s'), [Why])); Exit; end;
  FDispute := ''; FDisputed := ''; Changed;
  L := PJReviewPending(FDoc); N := 0;
  for S in L do if FDoc.Reviews.FindProposal(S, It) and (It.Impact <> ariNone) then Inc(N);
  K := Length(L);
  if FOnly <> '' then Say(Format(PJT('Proposta nova para a %s.'), [FOnly]))
  else if N = 0 then Say(Format(PJT('Nenhuma das %d atividades muda. Mesmo assim, confira cada uma.'), [K]))
  else Say(Format(PJT('Isso atinge %d de %d atividades. Confira uma por uma.'), [N, K]));
end;

procedure TPJReviewPanel.Retry(Sender: TObject);
begin
  Side.Ask.Clear;
  if FDisputed <> '' then Propose(FDisputed, FDispute) else Propose;
end;

{ ---------------- o cartao da conversa ---------------- }

function TPJReviewPanel.Card(out M: TAIChatItem): Boolean;
var L: TPJStrings; S: string; It: TAIReviewItem; N, P, I, D: Integer; Spec: TPJAskSpec; C: TAIReviewCycle; Draft: TPJProject; Sm: TPJReviewSum; Err: string; AI: Boolean;

  procedure Put(const X: string);
  begin
    if FReadOnly then Exit;
    SetLength(M.Buttons, Length(M.Buttons) + 1); M.Buttons[High(M.Buttons)] := X;
  end;

begin
  Result := False; M := AIChatItem(cikCard, 'revisao', '');
  if (FDoc.Mode <> pmAssisted) or (FDoc.Decisions.OpenCount > 0) then Exit;
  if FDoc.Reviews.ActiveIndex < 0 then
  begin
    { a ultima aprovada, enquanto a atividade que parou nao fica pronta }
    I := FDoc.Reviews.Count - 1; if (I < 0) or (FDoc.Reviews[I].State <> arsApproved) then Exit;
    { duvida nova no meio substitui a revisao: quem parou primeiro foi a primeira }
    C := FDoc.Reviews[I]; while (I > 0) and (FDoc.Reviews[I - 1].State = arsReplaced) do Dec(I);
    S := ''; D := FDoc.Decisions.IndexOf(FDoc.Reviews[I].Reason);
    if D >= 0 then S := FDoc.Decisions[D].Ref;
    if (S <> '') and (FDoc.FindTask(S) <> nil) and not (FDoc.FindTask(S).State in [tsDone, tsCancelled]) then S := ' ' + Format(PJT('Continuo de onde parei: %s.'), [S + ' ' + FDoc.FindTask(S).Name]) else S := '';
    M := AIChatItem(cikNote, 'revisao', '✓ ' + Format(PJT('Revisão %s aprovada por %s.'), [C.ToRevision, C.ApprovedBy]) + S);
    Exit(S <> '');
  end;
  C := FDoc.Reviews[FDoc.Reviews.ActiveIndex]; L := PJReviewPending(FDoc);
  M.Accent := clSuiteWarning; M.MainButton := True; M.Badge := Format(PJT('Revisão %s para %s'), [C.FromRevision, C.ToRevision]);
  if FRunning then
  begin
    M.Title := PJT('Preparando as propostas'); M.Text := PJT('Olho atividade por atividade. Nada muda no projeto até você aprovar.'); M.MainButton := False; Put(PJT('Cancelar'));
    Exit(True);
  end;
  if Side.Ask.Mode = pmFailed then
  begin
    M.Kind := cikFail; M.Text := Side.Ask.Text;
    for I := 0 to 1 do if Side.Ask.Button(I).Visible then Put(Side.Ask.Button(I).Caption);
    Put(PJT('Conferir sem a IA'));
    Exit(True);
  end;
  if L = nil then
  begin
    M.Accent := clSuiteSuccess; M.Title := PJT('Tudo conferido.');
    Draft := PJReviewDraft(FDoc, Err);
    try
      Sm := PJReviewSum(FDoc, Draft);
      if Sm.Valid then
        M.Text := Format(PJT('Término: de %s para %s.'), [PJFinishText(Sm.FinishBefore), PJFinishText(Sm.FinishAfter)]) + LineEnding +
          Format(PJT('Custo: de %s para %s.'), [AIFormatMoney(Sm.CostBefore), AIFormatMoney(Sm.CostAfter)]) + LineEnding +
          Format(PJT('Refazer: %d. Ajustar: %d.'), [Sm.Redo, Sm.Adjust])
      else M.Text := PJTMsg(Err + Sm.Error);
    finally Draft.Free; end;
    Put(ApproveCaption); Put(PJT('Ver a revisão'));
    Exit(True);
  end;
  N := 0; P := 0;
  for S in L do if FDoc.Reviews.FindProposal(S, It) then begin Inc(P); if It.Impact <> ariNone then Inc(N); end;
  AI := PJLoadAskSpec(Spec, S);
  if (Length(C.Items) = 0) and (P < Length(L)) then
  begin
    M.Title := PJT('Resposta guardada. Quer rever as atividades numa segunda revisão, ou continuar como está?');
    M.Text := Format(PJT('São %d atividades, desde a primeira. O projeto só muda quando você aprovar.'), [Length(L)]);
    if AI then
    begin
      M.Detail := Format(PJT('Um pedido à IA. A dúvida, a resposta e as fichas vão para %s; nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
      Put(PJT('Preparar a revisão'));
    end;
    Put(PJT('Continuar como está')); Put(PJT('Conferir sem a IA'));
    Exit(True);
  end;
  if Length(C.Items) > 0 then M.Title := Format(PJT('Revisão pela metade: %d de %d conferidas.'), [Length(C.Items), Length(C.Items) + Length(L)])
  else if N = 0 then M.Title := Format(PJT('Nenhuma das %d atividades muda. Mesmo assim, confira cada uma.'), [Length(L)])
  else M.Title := Format(PJT('Isso atinge %d de %d atividades. Vamos conferir?'), [N, Length(L)]);
  M.Text := Format(PJT('A próxima é %s.'), [L[0] + ' ' + FDoc.FindTask(L[0]).Name]);
  if Length(C.Items) > 0 then Put(PJT('Continuar a revisão')) else Put(PJT('Conferir'));
  if AI and (P < Length(L)) then Put(PJT('Preparar as que faltam'));
  Result := True;
end;

procedure TPJReviewPanel.CardPress(const ACaption: string);
var I: Integer;
begin
  if (ACaption = PJT('Preparar a revisão')) or (ACaption = PJT('Preparar as que faltam')) then begin Open; Propose; end
  else if ACaption = ApproveCaption then Approve
  else if ACaption = PJT('Continuar como está') then KeepAsIs
  else if ACaption = PJT('Cancelar') then begin FAsker.Cancel; Cancelled(Self); end
  else if (Side.Ask.Mode = pmFailed) and (ACaption <> PJT('Conferir sem a IA')) then
  begin
    for I := 0 to 1 do if Side.Ask.Button(I).Visible and (Side.Ask.Button(I).Caption = ACaption) then begin Side.Ask.Button(I).Click; Exit; end;
  end
  else begin Side.Ask.Clear; Open; end;
end;

function TPJReviewPanel.Button(A: TPJReviewAct): TSuiteButton;
begin
  Result := FButtons[A];
end;

function TPJReviewPanel.Row(I: Integer): TPJReviewRow;
begin
  Result := FTable.Rows[I];
end;

function TPJReviewPanel.RowCount: Integer;
begin
  Result := Length(FTable.Rows);
end;

function TPJReviewPanel.QuestionText: string;
begin
  Result := FQuestion.Caption;
end;

function TPJReviewPanel.RowText(I: Integer): string;

  procedure Add(const R: TPJRuns);
  var X: TPJRun;
  begin
    for X in R do
      case X.Style of
        rsOld: Result := Result + ' ~' + X.Text + '~';
        rsNew: Result := Result + ' *' + X.Text + '*';
        else Result := Result + ' ' + X.Text;
      end;
  end;

begin
  Result := FTable.Rows[I].Id + ' ' + FTable.Rows[I].Name;
  if FTable.Rows[I].HasImpact then Result := Result + ' [' + ReviewImpactCaption(FTable.Rows[I].Impact) + ']';
  Add(FTable.Rows[I].What); Add(FTable.Rows[I].Time); Add(FTable.Rows[I].Cost);
  Result := Result + ' ' + FTable.Rows[I].Status;
end;

{ ---------------- a coluna ---------------- }

constructor TPJReviewSide.CreateFor(AOwner: TComponent; APanel: TPJReviewPanel);
var A: TPJReviewSideAct; I, K: Integer;

  function Text(ABold, AMuted: Boolean): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := FBox; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
    if AMuted then Result.Font.Color := clSuiteMuted else Result.Font.Color := clSuiteText;
    if ABold then Result.Font.Style := [fsBold];
  end;

begin
  inherited Create(AOwner);
  FPanel := APanel; BevelOuter := bvNone; Caption := ''; Color := clSuiteCard;
  FBox := TScrollBox.Create(Self); FBox.Parent := Self; FBox.Align := alClient; FBox.BorderStyle := bsNone; FBox.Color := clSuiteCard;
  FBox.HorzScrollBar.Visible := False; FBox.VertScrollBar.Tracking := True;
  FTitle := Text(True, False); FText := Text(False, False); FNote := Text(False, True);
  for I := 0 to 4 do for K := 0 to 2 do FCells[I, K] := Text((I = 0) or (K = 2), I = 0);
  Ask := TPJAskPanel.Create(Self); Ask.Parent := FBox; Ask.OnChange := @AskChanged;
  for A := Low(A) to High(A) do
  begin
    FButtons[A] := TSuiteButton.Create(Self); FButtons[A].Parent := FBox; FButtons[A].Tag := Ord(A); FButtons[A].TabStop := True; FButtons[A].OnClick := @Click;
    if A in [sdPropose, sdApprove] then FButtons[A].SetLook(sbsSolid, clSuitePrimary) else FButtons[A].SetLook(sbsOutline, clSuitePrimary);
  end;
end;

procedure TPJReviewSide.AskChanged(Sender: TObject);
begin
  if FButtons[High(TPJReviewSideAct)] <> nil then Place;
end;

procedure TPJReviewSide.Click(Sender: TObject);
begin
  case TPJReviewSideAct(TSuiteButton(Sender).Tag) of
    sdPropose: FPanel.Propose;
    sdApprove: FPanel.Approve;
    sdBack: FPanel.Back;
    sdTalk: FPanel.Talk;
  end;
end;

procedure TPJReviewSide.Rebuild;
var P: TPJProject; S: TPJReviewSum; C: TAIReviewCycle; Left_, I, K: Integer; Id: string;

  procedure Line(ARow: Integer; const AName, AOld, ANew: string);
  begin
    FCells[ARow, 0].Caption := AName; FCells[ARow, 1].Caption := AOld; FCells[ARow, 2].Caption := ANew;
  end;

begin
  P := FPanel.FDoc; S := FPanel.Sum;
  FTitle.Caption := PJT('Antes e depois'); FText.Caption := ''; FNote.Caption := '';
  for I := 0 to 4 do for K := 0 to 2 do FCells[I, K].Caption := '';
  FButtons[sdPropose].Caption := PJT('Propor com a IA'); FButtons[sdBack].Caption := PJT('Voltar uma'); FButtons[sdTalk].Caption := PJT('Conversar sobre isto');
  FButtons[sdApprove].Caption := FPanel.ApproveCaption;
  for K := 0 to Ord(High(TPJReviewSideAct)) do FButtons[TPJReviewSideAct(K)].Visible := False;
  if P.Reviews.ActiveIndex >= 0 then
  begin
    C := P.Reviews[P.Reviews.ActiveIndex]; Left_ := S.Total - S.Checked;
    Line(0, '', Format(PJT('Revisão %s'), [C.FromRevision]), Format(PJT('Revisão %s'), [C.ToRevision]));
    if S.Valid then
    begin
      Line(1, PJT('Término'), PJFinishText(S.FinishBefore), PJFinishText(S.FinishAfter));
      Line(2, PJT('Custo'), AIFormatMoney(S.CostBefore), AIFormatMoney(S.CostAfter));
      Line(3, PJT('Refazer'), '', IntToStr(S.Redo)); Line(4, PJT('Ajustar'), '', IntToStr(S.Adjust));
    end
    else FText.Caption := Format(PJT('Cronograma não calculado: %s'), [PJTMsg(S.Error)]) + LineEnding;
    if P.Decisions.OpenCount > 0 then FText.Caption := PJT('Interrompida por dúvida nova. Ao resolver, recomeça da primeira, com o que você já decidiu.')
    else if Left_ > 0 then FText.Caption := Trim(FText.Caption + Format(PJT('Parcial: faltam %d atividades.'), [Left_]))
    else FText.Caption := Trim(FText.Caption + PJT('Tudo conferido. Falta aprovar.'));
    if S.AlsoOutdated <> nil then
    begin
      FText.Caption := FText.Caption + LineEnding + PJT('Voltam a conferir, por dependerem do que será refeito:');
      for Id in S.AlsoOutdated do FText.Caption := FText.Caption + ' ' + Id;
    end;
    if FPanel.GoesToApprover then FNote.Caption := Format(PJT('A versão %s fica guardada. Depois daqui a documentação ganha uma versão nova, que vai para %s. A produção espera a resposta.'), [C.FromRevision, AIApproverNames(P.Approval.Rules.Approvers)])
    else FNote.Caption := Format(PJT('A versão %s fica guardada. Depois de aprovada, a produção continua de onde parou.'), [C.FromRevision]);
    if FPanel.ReadOnly then FNote.Caption := PJT('Este arquivo é só para leitura.');
    if P.Decisions.OpenCount = 0 then
    begin
      FButtons[sdApprove].Visible := True; FButtons[sdApprove].Enabled := FPanel.CanAct and (Left_ = 0) and S.Valid;
      FButtons[sdBack].Visible := FPanel.CanAct and (S.Checked > 0);
      FButtons[sdPropose].Visible := FPanel.CanAct and (Left_ > 0) and not FPanel.HasProposal and FPanel.HasAI;
    end;
    FButtons[sdTalk].Visible := not FPanel.ReadOnly;
  end;
  Place;
end;

procedure TPJReviewSide.Resize;
begin
  inherited Resize;
  if FButtons[High(TPJReviewSideAct)] <> nil then Place;
end;

procedure TPJReviewSide.Place;
var Y, W, X, H, I, K, N: Integer; Bmp: TBitmap; A: TPJReviewSideAct;

  function Tall(L: TLabel; AWidth: Integer): Integer;
  begin
    Result := 0; if L.Caption = '' then Exit;
    Bmp.Canvas.Font.Assign(L.Font); Result := PJTextRect(Bmp.Canvas, L.Caption, AWidth).Bottom + PJPx(2);
  end;

begin
  if FLaying then Exit;
  FLaying := True; Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    X := PJPx(16); W := Max(PJPx(120), Width - PJPx(36)); Y := PJPx(14) - FBox.VertScrollBar.Position;
    FTitle.SetBounds(X, Y, W, PJPx(20)); Inc(Y, PJPx(28));
    for I := 0 to 4 do
    begin
      H := 0; N := W * 28 div 100;
      for K := 0 to 2 do begin if K = 0 then N := W * 28 div 100 else N := W * 36 div 100; H := Max(H, Tall(FCells[I, K], N - PJPx(4))); end;
      if H = 0 then for K := 0 to 2 do FCells[I, K].SetBounds(X, Y, 0, 0)
      else
      begin
        FCells[I, 0].SetBounds(X, Y, W * 28 div 100 - PJPx(4), H); FCells[I, 1].SetBounds(X + W * 28 div 100, Y, W * 36 div 100 - PJPx(4), H); FCells[I, 2].SetBounds(X + W * 64 div 100, Y, W * 36 div 100, H);
        Inc(Y, H + PJPx(10));
      end;
    end;
    H := Tall(FText, W); FText.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(12));
    if Ask.Visible then begin Ask.Width := W; H := Ask.WantedHeight; Ask.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(10)); end;
    for A := Low(A) to High(A) do if FButtons[A].Visible then begin FButtons[A].SetBounds(X, Y, W, PJPx(34)); Inc(Y, PJPx(42)); end;
    Inc(Y, PJPx(4)); H := Tall(FNote, W); FNote.SetBounds(X, Y, W, H + PJPx(8));
  finally Bmp.Free; FLaying := False; end;
end;

function TPJReviewSide.Button(A: TPJReviewSideAct): TSuiteButton;
begin
  Result := FButtons[A];
end;

function TPJReviewSide.CellText(ARow, ACol: Integer): string;
begin
  Result := FCells[ARow, ACol].Caption;
end;

function TPJReviewSide.BodyText: string;
begin
  Result := FText.Caption;
end;

function TPJReviewSide.NoteText: string;
begin
  Result := FNote.Caption;
end;

end.
