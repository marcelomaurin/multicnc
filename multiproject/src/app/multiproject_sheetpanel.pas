unit multiproject_sheetpanel;

{ As fichas das tarefas na tela (MA09).

  - TPJSheetPanel, no centro: a lista das tarefas, ou a ficha de uma, na mesma
    folha de leitura da documentacao (TAIDocView). O que falta aparece no
    capitulo dele, com as saidas.
  - TPJSheetSide, a coluna da direita: as 14 partes com ponto de cor, ou o
    resumo da lista, e o que fazer.
  - A escrita: um pedido por vez, na ordem das dependencias. Escrever, corrigir
    o que o programa apontou (ate duas vezes) e a segunda leitura. Pausar guarda
    tudo; continuar comeca da primeira que falta, mesmo em outro dia.
  - Card: o cartao da conversa, com a vez das tarefas. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, StdCtrls, ExtCtrls, Forms, Graphics, LCLType,
  aitasksheet, aidocversions, aidocview, aichatview,
  multisuite_controls, multisuite_icons, multiproject_types, multiproject_document, multiproject_dpi, multiproject_lang, multiproject_log,
  multiproject_ask, multiproject_sheet, multiproject_sheet_ai;

type
  TPJSheetEvent = procedure(Sender: TObject; const AText: string) of object;
  TPJSheetSaveAs = function(var AFile: string): Boolean of object;
  TPJSheetConsent = function(const ATitle, AText: string): Boolean of object;
  { pede um texto no campo da conversa e devolve por AEnd }
  TPJSheetAsk = procedure(const ALabel, AText: string; AEnd: TPJSheetEvent) of object;

  TPJSheetSide = class;

  { as 14 partes: ponto, nome e o que falta. Mouse, setas e Enter }
  TPJPartList = class(TCustomControl)
  private
    FHot, FFocus: Integer;
    FOnPart: TPJSheetEvent;
    procedure Go(I: Integer);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    Missing: array[TAISheetPart] of string;   // '' = certa
    constructor Create(AOwner: TComponent); override;
    function RowHeight: Integer;
    function WantedHeight: Integer;
    property OnPart: TPJSheetEvent read FOnPart write FOnPart;
  end;

  TPJSheetWork = (swNone, swList, swWrite, swFix, swRead);

  TPJSheetPanel = class(TPanel)
  private
    FDoc: TPJProject;
    FAsker: TPJAsker;
    FTop: TPanel;
    FTitle, FLine, FBadge: TLabel;
    FAdjust, FRelease: TSuiteButton;
    FTask, FShown: string;
    FWork: TPJSheetWork;
    FNow, FWish, FBefore, FContext: string;
    FOnly: string;                 // so esta; '' = todas
    FRounds: TStringList;          // correcoes que cada uma ja teve
    FFailed: TStringList;          // recusadas nesta vez
    FBad: Integer;                 // seguidas que nao deram certo
    FWeak, FRunning, FRedo, FReadOnly: Boolean;
    FAskKind: (akWish, akListWish, akAnswer, akPart, akReplace, akAccept);
    FAskIssue: TAISheetIssue;
    FAskTask: string;
    procedure Next;
    procedure StepEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure ListEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure Cancelled(Sender: TObject);
    procedure Stop;
    procedure Changed;
    procedure Say(const S: string);
    procedure NoteClick(Sender: TObject; const AChapter: string);
    procedure NoteClick2(Sender: TObject; const AChapter: string);
    procedure TalkClick(Sender: TObject; APiece: Integer);
    procedure OriginClick(Sender: TObject; APiece: Integer);
    procedure AdjustClick(Sender: TObject);
    procedure ReleaseClick(Sender: TObject);
    procedure PartClick(Sender: TObject; const APart: string);
    procedure AskText(const ALabel, AText: string);
    procedure Answered(Sender: TObject; const AText: string);
    function Task: TPJTask;
    function FirstIssue(const AChapter: string; out X: TAISheetIssue): Boolean;
    function HasAI: Boolean;
    function CanAct: Boolean;
    procedure SetReadOnly(AValue: Boolean);
    procedure PlaceTop;
    function ListChapters: TAIDocChapters;
    function CanComplete(const X: TAISheetIssue): Boolean;
    function CanReplace(const X: TAISheetIssue): Boolean;
  protected
    procedure Resize; override;
    procedure VisibleChanged; override;
  public
    View: TAIDocView;
    Side: TPJSheetSide;
    OnChanged, OnShow: TNotifyEvent;
    OnTalk, OnOrigin, OnStatus: TPJSheetEvent;
    OnSaveAs: TPJSheetSaveAs;
    OnConsent: TPJSheetConsent;
    OnAsk: TPJSheetAsk;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
    destructor Destroy; override;
    procedure ProjectOpened;
    procedure Rebuild;
    procedure Relabel;
    { '' = a lista }
    procedure Open(const ATask: string);
    { a IA propoe a lista; AWish = ajuste pedido }
    procedure AskList(const AWish: string = '');
    procedure AcceptList;
    { escreve as que faltam, ou so ATask }
    procedure Write(const ATask: string = ''; ARedo: Boolean = False);
    procedure KeepAsIs;
    procedure WriteByHand;
    procedure Pause;
    procedure Retry(Sender: TObject);
    procedure ReleaseReady;
    procedure MarkRead;
    procedure SaveWord;
    function Running: Boolean;
    { "Escrevendo a ficha de T-0003 Antebraco, 3 de 9" }
    function Progress: string;
    { o cartao da conversa; False = as tarefas ainda nao estao na vez }
    function Card(out M: TAIChatItem): Boolean;
    procedure CardPress(const ACaption: string);
    function Who: string;
    function HeaderText: string;
    function BadgeText: string;
    property AdjustButton: TSuiteButton read FAdjust;
    property ReleaseButton: TSuiteButton read FRelease;
    property OpenTask: string read FTask;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly;
  end;

  TPJSheetAction = (saPause, saAccept, saWish, saWrite, saByHand, saRead, saRelease, saBack, saWord);

  TPJSheetSide = class(TPanel)
  private
    FPanel: TPJSheetPanel;
    FBox: TScrollBox;
    FTitle, FCount, FText, FNote: TLabel;
    FButtons: array[TPJSheetAction] of TSuiteButton;
    FLaying: Boolean;
    procedure Click(Sender: TObject);
    procedure AskChanged(Sender: TObject);
    procedure Place;
  protected
    procedure Resize; override;
  public
    Ask: TPJAskPanel;
    Parts: TPJPartList;
    constructor CreateFor(AOwner: TComponent; APanel: TPJSheetPanel);
    procedure Rebuild;
    function Button(A: TPJSheetAction): TSuiteButton;
    function CountText: string;
    function BodyText: string;
    function NoteText: string;
  end;

implementation

uses aisurvey, multiproject_kinds, multiproject_worddoc;

const
  KEPT = 'As fichas prontas estão guardadas.';
  WEAK = 2;                        // recusas seguidas para dizer que a IA nao esta dando conta

{ ---------------- as 14 partes ---------------- }

constructor TPJPartList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True; FHot := -1; FFocus := -1; Color := clSuiteCard; Cursor := crHandPoint;
end;

function TPJPartList.RowHeight: Integer;
begin
  Result := PJPx(28);
end;

function TPJPartList.WantedHeight: Integer;
var P: TAISheetPart;
begin
  Result := PJPx(4);
  for P := Low(P) to High(P) do begin Inc(Result, RowHeight); if Missing[P] <> '' then Inc(Result, PJPx(16)); end;
end;

procedure TPJPartList.Paint;
var P: TAISheetPart; Y, H, D: Integer; S: string;
begin
  Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := clSuiteCard; Canvas.FillRect(ClientRect);
  Y := 0; D := PJPx(10);
  for P := Low(P) to High(P) do
  begin
    H := RowHeight; if Missing[P] <> '' then Inc(H, PJPx(16));
    Canvas.Font.Assign(Font); Canvas.Pen.Style := psClear; Canvas.Brush.Style := bsSolid;
    if Ord(P) = FHot then begin Canvas.Brush.Color := clSuiteSurface; Canvas.RoundRect(0, Y, Width, Y + H, PJPx(8), PJPx(8)); end;
    if Missing[P] = '' then Canvas.Brush.Color := clSuiteSuccess else Canvas.Brush.Color := clSuiteWarning;
    Canvas.Ellipse(PJPx(4), Y + PJPx(9), PJPx(4) + D + 1, Y + PJPx(9) + D + 1);
    Canvas.Pen.Style := psSolid; Canvas.Brush.Style := bsClear; Canvas.Font.Color := clSuiteText;
    Canvas.TextOut(PJPx(22), Y + PJPx(5), PJPartTitle(P));
    if Missing[P] <> '' then
    begin
      Canvas.Font.Size := 9; Canvas.Font.Color := clSuiteMuted; S := Missing[P];
      if Canvas.TextWidth(S) > Width - PJPx(26) then
      begin
        while (S <> '') and (Canvas.TextWidth(S + '…') > Width - PJPx(26)) do
        begin
          Delete(S, Length(S), 1);
          { nao corta no meio de um caractere }
          while (S <> '') and (Ord(S[Length(S)]) and $C0 = $80) do Delete(S, Length(S), 1);
          if (S <> '') and (Ord(S[Length(S)]) >= $C0) then Delete(S, Length(S), 1);
        end;
        S := S + '…';
      end;
      Canvas.TextOut(PJPx(22), Y + PJPx(23), S);
    end;
    if Focused and (Ord(P) = FFocus) then
    begin Canvas.Pen.Color := clSuitePrimary; Canvas.RoundRect(0, Y, Width - 1, Y + H - 1, PJPx(8), PJPx(8)); end;
    Inc(Y, H);
  end;
end;

procedure TPJPartList.Go(I: Integer);
begin
  if (I < 0) or (I > Ord(High(TAISheetPart))) then Exit;
  FFocus := I; Invalidate;
  if Assigned(FOnPart) then FOnPart(Self, AI_SHEET_PARTS[TAISheetPart(I)]);
end;

procedure TPJPartList.MouseMove(Shift: TShiftState; X, Y: Integer);
var P: TAISheetPart; N, Top_: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  N := -1; Top_ := 0;
  for P := Low(P) to High(P) do
  begin
    if (N < 0) and (Y >= Top_) and (Y < Top_ + RowHeight + PJPx(16) * Ord(Missing[P] <> '')) then N := Ord(P);
    Inc(Top_, RowHeight + PJPx(16) * Ord(Missing[P] <> ''));
  end;
  if N = FHot then Exit;
  FHot := N; Hint := ''; if N >= 0 then Hint := Missing[TAISheetPart(N)];
  ShowHint := Hint <> ''; Invalidate;
end;

procedure TPJPartList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then SetFocus;
  MouseMove(Shift, X, Y);
  if Button = mbLeft then Go(FHot);
end;

procedure TPJPartList.MouseLeave;
begin
  inherited MouseLeave; FHot := -1; Invalidate;
end;

procedure TPJPartList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_DOWN: begin FFocus := Min(FFocus + 1, Ord(High(TAISheetPart))); Invalidate; Key := 0; end;
    VK_UP: begin FFocus := Max(FFocus - 1, 0); Invalidate; Key := 0; end;
    VK_RETURN, VK_SPACE: begin Go(FFocus); Key := 0; end;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TPJPartList.DoEnter;
begin
  inherited DoEnter; if FFocus < 0 then FFocus := 0; Invalidate;
end;

procedure TPJPartList.DoExit;
begin
  inherited DoExit; Invalidate;
end;

{ ---------------- o centro ---------------- }

constructor TPJSheetPanel.CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);

  function Btn(const ACaption: string; AClick: TNotifyEvent; ALook: TSuiteButtonStyle): TSuiteButton;
  begin
    Result := TSuiteButton.Create(Self); Result.Parent := FTop; Result.Caption := ACaption; Result.OnClick := AClick;
    Result.TabStop := True; Result.SetLook(ALook, clSuitePrimary);
  end;

  function Text(ABold: Boolean; ASize: Integer): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := FTop; Result.AutoSize := False; Result.ShowAccelChar := False;
    Result.Font.Size := ASize; Result.Font.Color := clSuiteText; if ABold then Result.Font.Style := [fsBold];
  end;

begin
  inherited Create(AOwner);
  FDoc := ADoc; FAsker := AAsker;
  FRounds := TStringList.Create; FFailed := TStringList.Create;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteSurface;
  FTop := TPanel.Create(Self); FTop.Parent := Self; FTop.Align := alTop; FTop.BevelOuter := bvNone; FTop.Color := clSuiteSurface; FTop.Height := PJPx(64);
  FTitle := Text(True, 13); FLine := Text(False, 9); FLine.Font.Color := clSuiteMuted; FLine.WordWrap := True;
  FBadge := Text(True, 9); FBadge.Alignment := taRightJustify;
  FAdjust := Btn('', @AdjustClick, sbsOutline); FRelease := Btn('', @ReleaseClick, sbsSolid);
  View := TAIDocView.Create(Self);
  View.Parent := Self; View.Align := alClient; View.Font.Size := 11; View.ScalePct := PJPx(100);
  View.ColorBackground := clSuiteSurface; View.ColorPage := clSuiteCard; View.ColorBorder := clSuiteBorder;
  View.ColorText := clSuiteText; View.ColorMuted := clSuiteMuted; View.ColorLink := clSuitePrimary;
  View.OnNote := @NoteClick; View.OnNote2 := @NoteClick2; View.OnTalk := @TalkClick; View.OnOrigin := @OriginClick;
  Side := TPJSheetSide.CreateFor(AOwner, Self);
end;

destructor TPJSheetPanel.Destroy;
begin
  FRounds.Free; FFailed.Free;
  inherited Destroy;
end;

procedure TPJSheetPanel.VisibleChanged;
begin
  inherited VisibleChanged;
  if Visible and (Side <> nil) then Rebuild;
end;

procedure TPJSheetPanel.Resize;
begin
  inherited Resize;
  if FRelease <> nil then PlaceTop;
end;

procedure TPJSheetPanel.PlaceTop;
var X, W: Integer;

  procedure Put(B: TSuiteButton);
  begin
    if not B.Visible then Exit;
    B.Width := PJButtonNeeds(B, False) + PJPx(24); Dec(X, B.Width);
    B.SetBounds(X, PJPx(15), B.Width, PJPx(34)); Dec(X, PJPx(8));
  end;

begin
  X := FTop.ClientWidth - PJPx(16);
  Put(FRelease); Put(FAdjust);
  W := 0;
  if FBadge.Caption <> '' then
  begin
    View.Canvas.Font.Assign(FBadge.Font); W := Min(PJPx(190), View.Canvas.TextWidth(FBadge.Caption) + PJPx(8));
    FBadge.SetBounds(X - W, PJPx(23), W, PJPx(20)); Dec(X, W + PJPx(8));
  end;
  { em janela estreita o nome da tarefa vem antes: a situacao tambem esta ao lado }
  if (W > 0) and (X < PJPx(240)) then begin Inc(X, W + PJPx(8)); W := 0; end;
  FBadge.Visible := W > 0;
  W := Max(PJPx(80), X - PJPx(16));
  FTitle.SetBounds(PJPx(16), PJPx(8), W, PJPx(24)); FLine.SetBounds(PJPx(16), PJPx(32), W, PJPx(30));
  FTitle.Hint := FTitle.Caption; FTitle.ShowHint := True; FLine.Hint := FLine.Caption; FLine.ShowHint := True;
end;

function TPJSheetPanel.Who: string;
begin
  Result := Trim(FDoc.Author); if Result = '' then Result := PJT('Você');
end;

function TPJSheetPanel.Task: TPJTask;
begin
  if FTask = '' then Result := nil else Result := FDoc.FindTask(FTask);
end;

function TPJSheetPanel.HasAI: Boolean;
var S: TPJAskSpec; Why: string;
begin
  Result := PJLoadAskSpec(S, Why);
end;

function TPJSheetPanel.CanAct: Boolean;
begin
  Result := not FReadOnly and not Running and (FDoc.DecisionLock = '');
end;

procedure TPJSheetPanel.Say(const S: string);
begin
  if (S <> '') and Assigned(OnStatus) then OnStatus(Self, S);
end;

procedure TPJSheetPanel.Changed;
begin
  Rebuild;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJSheetPanel.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue; Rebuild;
end;

procedure TPJSheetPanel.ProjectOpened;
begin
  FRunning := False; FWork := swNone; FNow := ''; FTask := ''; FOnly := ''; FWish := ''; FShown := ''; FBad := 0; FWeak := False;
  FRounds.Clear; FFailed.Clear; View.SetDoc(nil, '', ''); Side.Ask.Clear;
  Rebuild;
end;

procedure TPJSheetPanel.Relabel;
begin
  FShown := ''; Rebuild;
end;

procedure TPJSheetPanel.Open(const ATask: string);
var Q: TAISheetPart;
begin
  FTask := ATask;
  if (FTask <> '') and (FDoc.FindTask(FTask) = nil) then FTask := '';
  FShown := '';
  if Assigned(OnShow) then OnShow(Self);
  Rebuild;
  { a ficha abre no que falta; sem falta, no comeco }
  View.ScrollToTop;
  for Q := Low(Q) to High(Q) do if (FTask <> '') and (View.NoteText(AI_SHEET_PARTS[Q]) <> '') then begin View.ScrollToChapter(AI_SHEET_PARTS[Q]); Break; end;
end;

function TPJSheetPanel.ListChapters: TAIDocChapters;
var C: TAIDocChapter; B: TAIDocBlock; I: Integer; T: TPJTask; S, V, Id: string; X: TAISheetItem;

  procedure Close;
  begin
    SetLength(Result, Length(Result) + 1); Result[High(Result)] := C;
  end;

begin
  Result := nil;
  C := Default(TAIDocChapter); C.Id := 'tasks'; C.Title := PJT('Tarefas');
  B := AIDocTable('ID' + #9 + PJT('Tarefa') + #9 + PJT('Tipo e ferramenta') + #9 + PJT('Requisitos') + #9 + PJT('Ficha'));
  for I := 0 to FDoc.Count - 1 do
  begin
    T := FDoc[I];
    if (T.State = tsCancelled) or (T.Kind in [tkSummary, tkMilestone]) then Continue;
    S := ''; for X in T.Sheet.Parts[aspRequirements].Items do begin if S <> '' then S := S + ', '; S := S + X.Ref; end;
    V := KindCaption(T.Kind); if PJKindInfo(T.Kind).ToolName <> '' then V := V + ', ' + PJKindInfo(T.Kind).ToolName;
    if T.State = tsSuggested then Id := PJT('Proposta') else Id := PJSheetStateText(PJSheetState(FDoc, T));
    if (T.Id = FNow) and Running then Id := PJT('Escrevendo agora');
    AIDocRow(B, [T.Id, T.Name, V, S, Id], T.Id);
  end;
  if Length(B.Rows) > 1 then AIDocAdd(C, B) else AIDocAdd(C, AIDocText(PJT('Ainda não há tarefas.')));
  Close;
  C := Default(TAIDocChapter); C.Id := 'choices'; C.Title := PJT('Escolhas do analista, para você conferir');
  for S in PJAnalystChoices(FDoc) do AIDocAdd(C, AIDocText('• ' + S, Copy(S, 1, Pos(':', S) - 1)));
  if C.Blocks <> nil then Close;
  C := Default(TAIDocChapter); C.Id := 'loose'; C.Title := PJT('Requisitos sem tarefa');
  for S in PJLooseRequirements(FDoc) do
    for I := 0 to FDoc.Survey.RequirementCount - 1 do
      if FDoc.Survey.Requirements[I].Id = S then AIDocAdd(C, AIDocText(S + ': ' + FDoc.Survey.Requirements[I].Text));
  if (C.Blocks <> nil) and (FDoc.Count > 0) then Close;
end;

function TPJSheetPanel.CanComplete(const X: TAISheetIssue): Boolean;
begin
  Result := (X.Code = 'empty') or (X.Code = 'topic') or (X.Code = 'no_requirement') or (X.Code = 'question');
end;

function TPJSheetPanel.CanReplace(const X: TAISheetIssue): Boolean;
begin
  Result := ((X.Code = 'vague') or (X.Code = 'bad_ref')) and (Trim(X.Sentence) <> '');
end;

procedure TPJSheetPanel.Rebuild;
var T: TPJTask; S, Sub, Txt, B1, B2: string; C: TAIDocChapters; L: TAISheetIssues; X: TAISheetIssue; Q: TAISheetPart; N: Integer; AI: Boolean;
begin
  if (FDoc = nil) or (Side = nil) then Exit;
  if (FTask <> '') and (Task = nil) then FTask := '';
  Side.Rebuild;
  if not Visible then Exit;
  T := Task; AI := HasAI;
  FAdjust.Caption := PJT('Pedir ajuste…');
  if T = nil then
  begin
    FTitle.Caption := PJT('Tarefas e fichas'); FLine.Caption := FDoc.Name; FBadge.Caption := '';
    FAdjust.Visible := False; FRelease.Caption := PJT('Liberar todas as prontas');
    N := 0; for S in PJSheetOrder(FDoc) do if PJSheetState(FDoc, FDoc.FindTask(S)) = shReady then Inc(N);
    FRelease.Visible := FDoc.Count > 0; FRelease.Enabled := CanAct and (N > 0);
    if N = 0 then FRelease.Hint := PJT('Nenhuma ficha pronta esperando.') else FRelease.Hint := FDoc.DecisionLock;
    View.TalkText := PJT('Falar sobre isto'); View.OriginText := PJT('Abrir a ficha');
    C := ListChapters; S := '|';
    for N := 0 to High(C) do S := S + AIDocPlain(C, False);
    if S <> FShown then begin FShown := S; View.ClearNotes; View.SetDoc(C, PJT('Tarefas e fichas'), FDoc.Name); end;
    FRelease.ShowHint := FRelease.Hint <> ''; PlaceTop;
    Exit;
  end;
  FTitle.Caption := T.Id + ' ' + T.Name; FLine.Caption := PJSheetLine(FDoc, T);
  L := PJSheetIssues(FDoc, T); if T.Sheet.WrittenAt = 0 then L := nil;
  FBadge.Font.Color := clSuiteWarning;
  if (T.Sheet.WrittenAt > 0) and (Length(L) = 1) then FBadge.Caption := PJT('Falta 1 ponto')
  else if Length(L) > 1 then FBadge.Caption := Format(PJT('Faltam %d pontos'), [Length(L)])
  else begin FBadge.Caption := PJSheetStateText(PJSheetState(FDoc, T)); if PJSheetState(FDoc, T) in [shReady, shReleased] then FBadge.Font.Color := clSuiteSuccess; end;
  if T.State = tsSuggested then FBadge.Caption := PJT('Proposta');
  FAdjust.Visible := AI and (T.Sheet.WrittenAt > 0); FAdjust.Enabled := CanAct;
  FRelease.Visible := PJNeedsSheet(T); FRelease.Caption := PJT('Liberar para o agente');
  FRelease.Enabled := CanAct and (PJSheetState(FDoc, T) = shReady);
  if FDoc.DecisionLock <> '' then FRelease.Hint := FDoc.DecisionLock
  else if L <> nil then FRelease.Hint := PJPartTitle(PJTopIssues(L, 1)[0].Part) + ': ' + PJSheetIssueText(PJTopIssues(L, 1)[0])
  else FRelease.Hint := PJSheetStateText(PJSheetState(FDoc, T));
  FRelease.ShowHint := True;
  PlaceTop;
  View.TalkText := PJT('Falar sobre isto'); View.OriginText := PJT('Ver na conversa');
  Sub := PJSheetLine(FDoc, T);
  if T.Sheet.WrittenAt = 0 then
  begin
    if (FNow = T.Id) and Running then Sub := PJT('Escrevendo esta ficha agora.') else Sub := PJT('Esta tarefa ainda não tem ficha.');
    S := '0' + T.Id + Sub;
    if S <> FShown then begin FShown := S; View.ClearNotes; View.SetDoc(nil, T.Id + ' ' + T.Name, Sub); end;
    Exit;
  end;
  S := T.Id + PJSheetPrint(T) + Sub + T.Name;
  if S <> FShown then begin FShown := S; View.SetDoc(PJSheetChapters(FDoc, T), T.Id + ' ' + T.Name, Sub); end;
  View.ClearNotes;
  if (FNow = T.Id) and Running then Exit;
  L := PJTopIssues(L);
  for Q := Low(Q) to High(Q) do
  begin
    Txt := ''; B1 := ''; B2 := '';
    for X in L do
      if X.Part = Q then
      begin
        if Txt = '' then
          if X.Code = 'question' then
          begin
            if X.Sentence <> '' then begin B1 := PJT('Usar a sugestão'); B2 := PJT('Responder na conversa'); end else B1 := PJT('Responder na conversa');
          end
          else
          begin
            if AI then B1 := PJT('Corrigir com a IA') else if CanComplete(X) then B1 := PJT('Completar…') else if CanReplace(X) then B1 := PJT('Trocar a frase…');
            if (X.Code <> 'clash') and (X.Code <> 'bad_ref') then if B1 = '' then B1 := PJT('Aceitar como está…') else B2 := PJT('Aceitar como está…');
          end;
        if Txt <> '' then Txt := Txt + LineEnding;
        Txt := Txt + PJSheetIssueText(X);
        if (X.Code = 'question') and (X.Sentence <> '') then Txt := Txt + ' ' + Format(PJT('Sugestão: %s'), [X.Sentence]);
      end;
    if not CanAct then begin B1 := ''; B2 := ''; end;
    if Txt <> '' then View.SetNote(AI_SHEET_PARTS[Q], Txt, B1, B2);
  end;
end;

{ ---------------- a IA ---------------- }

function TPJSheetPanel.Running: Boolean;
begin
  Result := FRunning;
end;

function TPJSheetPanel.Progress: string;
var L: TPJStrings; I: Integer; T: TPJTask;
begin
  Result := '';
  if not FRunning then Exit;
  if FWork = swList then Exit(PJT('Montando a lista de tarefas'));
  T := FDoc.FindTask(FNow); if T = nil then Exit;
  L := PJSheetOrder(FDoc); I := 0;
  while (I < High(L)) and (L[I] <> FNow) do Inc(I);
  if FWork = swRead then Result := Format(PJT('Relendo a ficha de %s, %d de %d'), [T.Name, I + 1, Length(L)])
  else Result := Format(PJT('Escrevendo a ficha de %s, %d de %d'), [T.Name, I + 1, Length(L)]);
end;

procedure TPJSheetPanel.Stop;
begin
  FRunning := False; FWork := swNone; FNow := ''; FWish := ''; FOnly := ''; FRedo := False;
end;

procedure TPJSheetPanel.Cancelled(Sender: TObject);
begin
  Stop; Side.Ask.Clear; Changed;
end;

procedure TPJSheetPanel.Pause;
begin
  if not Running then Exit;
  FAsker.Cancel; Cancelled(Self);
  Say(PJT('Pausado. Continuo da primeira ficha que falta quando você quiser.'));
end;

procedure TPJSheetPanel.AskList(const AWish: string);
var Spec: TPJAskSpec;
begin
  PJLogEvent('SheetPanel', 'AskList', Format('wish="%s" readOnly=%s running=%s busy=%s lock="%s"',
    [AWish, BoolToStr(FReadOnly, True), BoolToStr(Running, True), BoolToStr(FAsker.Busy, True), FDoc.DecisionLock]));
  if FReadOnly or Running or FAsker.Busy then Exit;
  if FDoc.DecisionLock <> '' then begin Say(FDoc.DecisionLock); Exit; end;
  if not FAsker.Configured(Spec, Side.Ask, 'Nada mudou no projeto.') then begin Changed; Exit; end;
  if (AWish = '') and Assigned(OnConsent) then
    if not OnConsent(PJT('Montar a lista de tarefas'), Format(PJT('O que está registrado no projeto (documentação, requisitos, respostas e tarefas) vai para %s, para ela propor a lista e depois escrever as fichas. Nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)])) then Exit;
  FRunning := True; FWork := swList; FNow := ''; FWish := AWish;
  PJLongAnswer(Spec); Spec.Temperature := 0.2;
  Spec.System := 'Você planeja projetos de engenharia. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJTaskListPrompt(FDoc, AWish); Spec.Context := PJSheetContext(FDoc, ''); Spec.Check := @PJCheckTaskList;
  FAsker.OnCancelled := @Cancelled;
  if not FAsker.Start(Spec, Side.Ask, 'Montando a lista de tarefas', 'Nada mudou no projeto.', @ListEnd) then Stop;
  Changed;
end;

procedure TPJSheetPanel.ListEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var N: Integer; Why, W: string;
begin
  W := FWish; Stop;
  if not AOk then
  begin
    PJLogEvent('SheetPanel', 'ListEnd.FAIL', Format('tries=%d', [ATries]));
    FWish := W; Changed; Exit;
  end;
  Side.Ask.Clear;
  N := PJImportTaskList(FDoc, AAnswer, AModel, Why);
  PJLogEvent('SheetPanel', 'ListEnd.OK', Format('tasks=%d why="%s"', [N, Why]));
  Changed;
  if N < 0 then Say(Format(PJT('Plano recusado: %s'), [Why])) else Say(Format(PJT('Lista proposta: %d tarefas. Confira antes de aceitar.'), [N]));
end;

procedure TPJSheetPanel.AcceptList;
var Why: string;
begin
  if not CanAct then Exit;
  if PJAcceptList(FDoc, Why) then Say(PJT('Lista aceita.')) else Say(Why);
  Changed;
end;

procedure TPJSheetPanel.Write(const ATask: string; ARedo: Boolean);
begin
  PJLogEvent('SheetPanel', 'Write', Format('task="%s" readOnly=%s running=%s busy=%s lock="%s"',
    [ATask, BoolToStr(FReadOnly, True), BoolToStr(Running, True), BoolToStr(FAsker.Busy, True), FDoc.DecisionLock]));
  if FReadOnly or Running or FAsker.Busy then Exit;
  if FDoc.DecisionLock <> '' then begin Say(FDoc.DecisionLock); Exit; end;
  { refazer o que ja esta escrito e escolha da pessoa: aqui ela ja escolheu }
  FRedo := ARedo or (ATask <> ''); FOnly := ATask; FBad := 0; FWeak := False;
  if ATask = '' then begin FFailed.Clear; FRounds.Clear; end
  else
  begin
    if FFailed.IndexOf(ATask) >= 0 then FFailed.Delete(FFailed.IndexOf(ATask));
    FRounds.Values[ATask] := '0';
  end;
  FRunning := True;
  Next;
end;

procedure TPJSheetPanel.Next;
const WORK: array[TPJSheetStep] of TPJSheetWork = (swNone, swWrite, swFix, swRead);
var Spec: TPJAskSpec; L: TPJStrings; Id: string; T: TPJTask; Step: TPJSheetStep; K, R, D: Integer; One: Boolean;
begin
  if not FRunning then Exit;
  Step := ssDone; T := nil; One := FOnly <> '';
  if FDoc.DecisionLock = '' then
  begin
    if One then begin SetLength(L, 1); L[0] := FOnly; end else L := PJSheetOrder(FDoc);
    for Id in L do
    begin
      if FFailed.IndexOf(Id) >= 0 then Continue;
      T := FDoc.FindTask(Id); if T = nil then Continue;
      K := StrToIntDef(FRounds.Values[Id], 0); if not FRedo then K := PJ_SHEET_ROUNDS;
      Step := PJSheetStep(FDoc, T, K);
      if (PJSheetState(FDoc, T) = shOutdated) and not FRedo then Step := ssDone;
      if FWish <> '' then Step := ssWrite;
      if Step <> ssDone then Break;
    end;
  end;
  if Step = ssDone then
  begin
    Id := FOnly; Stop; Side.Ask.Clear; Changed;
    if FDoc.DecisionLock <> '' then begin Say(FDoc.DecisionLock); Exit; end;
    PJSheetCount(FDoc, K, R, D);
    if One then begin T := FDoc.FindTask(Id); if T <> nil then Say(T.Id + ': ' + PJSheetStateText(PJSheetState(FDoc, T))); end
    else Say(Format(PJT('Fichas prontas: %d de %d.'), [R, K]));
    Exit;
  end;
  if not FAsker.Configured(Spec, Side.Ask, KEPT) then begin Stop; Changed; Exit; end;
  FNow := T.Id; FWork := WORK[Step]; FBefore := PJSheetPrint(T); FContext := PJSheetContext(FDoc, T.Id);
  Spec.Context := FContext;
  if Step = ssRead then
  begin
    Spec.Temperature := 0.1; Spec.MaxTokens := 6000;
    Spec.System := 'Você executa tarefas técnicas e lê a ficha com desconfiança. Gere somente o contrato JSON solicitado.';
    Spec.Prompt := PJReviewPrompt(FDoc, T); Spec.Check := @PJCheckReview;
  end
  else
  begin
    Spec.Temperature := 0.2; PJLongAnswer(Spec);
    Spec.System := 'Você escreve fichas técnicas completas e exatas. Gere somente o contrato JSON solicitado.';
    Spec.Prompt := PJSheetPrompt(FDoc, T, FWish); Spec.Check := @PJCheckSheet;
  end;
  FAsker.OnCancelled := @Cancelled;
  if not FAsker.Start(Spec, Side.Ask, 'Escrevendo as fichas', KEPT, @StepEnd) then begin Stop; Side.Ask.Note('Aguardando a resposta'); end;
  Say(Progress);
  Changed;
end;

procedure TPJSheetPanel.StepEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var T: TPJTask; Q: TAISheetQuestions; Why: string; N: Integer; Good: Boolean;
begin
  if not FRunning then Exit;
  T := FDoc.FindTask(FNow);
  PJLogEvent('SheetPanel', 'StepEnd', Format('task="%s" work=%d ok=%s tries=%d',
    [FNow, Ord(FWork), BoolToStr(AOk, True), ATries]));
  { a pessoa mexeu na tarefa enquanto a IA escrevia: a resposta e de outra coisa }
  if (T = nil) or not PJNeedsSheet(T) or (PJSheetPrint(T) <> FBefore) then
  begin
    PJLogEvent('SheetPanel', 'StepEnd.SKIP', 'tarefa alterada ou nao precisa mais de ficha');
    Next; Exit;
  end;
  if AOk then
  begin
    if FWork = swRead then
    begin
      Good := PJParseReview(AAnswer, FNow, Q, Why);
      if Good then PJSheetRead(FDoc, T, Q, AModel);
    end
    else
    begin
      Good := PJImportSheet(FDoc, FNow, AAnswer, AModel, N, Why);
      if Good and ((FWork = swFix) or (FWish <> '')) then FRounds.Values[FNow] := IntToStr(StrToIntDef(FRounds.Values[FNow], 0) + 1);
      FWish := '';
      { corrigiu tudo o que podia e ainda falta quase tudo }
      if Good and (PJSheetState(FDoc, T) = shMissing) and (not FRedo or (StrToIntDef(FRounds.Values[FNow], 0) >= PJ_SHEET_ROUNDS)) and (PJGoodParts(PJSheetIssues(FDoc, T)) < 8) then Good := False;
    end;
    if Good then begin FBad := 0; Next; Exit; end;
  end
  else if not (Side.Ask.Fault in [afContract, afCut]) then begin Stop; Changed; Say(Side.Ask.Text); Exit; end;
  { recusada: as outras seguem; duas seguidas, a IA nao esta dando conta }
  FFailed.Add(FNow); FWish := ''; Inc(FBad);
  if FBad < WEAK then begin Next; Exit; end;
  FWeak := True; Stop; Side.Ask.Clear; Changed;
  Say(PJT('Esta IA não está conseguindo detalhar. Experimente um modelo maior.'));
end;

procedure TPJSheetPanel.Retry(Sender: TObject);
begin
  Side.Ask.Clear;
  if (PJListWaiting(FDoc) <> nil) or (PJSheetOrder(FDoc) = nil) then AskList(FWish) else Write;
end;

{ ---------------- o que a pessoa faz ---------------- }

procedure TPJSheetPanel.WriteByHand;
var Err: string; T: TPJTask;
begin
  T := Task; if (T = nil) or not CanAct then Exit;
  if not PJStartSheet(FDoc, T, Who, Err) then Say(Err);
  Changed;
end;

procedure TPJSheetPanel.MarkRead;
begin
  if (Task = nil) or not CanAct then Exit;
  if PJReadByPerson(FDoc, Task, Who) then Say(FTask + ': ' + PJSheetStateText(PJSheetState(FDoc, Task)));
  Changed;
end;

procedure TPJSheetPanel.ReleaseReady;
var N: Integer;
begin
  { as prontas podem ir para a execucao enquanto as outras sao escritas }
  if FReadOnly or (FDoc.DecisionLock <> '') then Exit;
  N := PJReleaseReady(FDoc, Who);
  Say(Format(PJT('Fichas liberadas: %d.'), [N]));
  Changed;
end;

{ o que falta fica aceito e o que esta escrito vai para a execucao }
procedure TPJSheetPanel.KeepAsIs;
begin
  if not CanAct then Exit;
  PJKeepSheets(FDoc, Who);
  FFailed.Clear; FWeak := False;
  ReleaseReady;
end;

procedure TPJSheetPanel.ReleaseClick(Sender: TObject);
var Err: string;
begin
  if FTask = '' then begin ReleaseReady; Exit; end;
  if not CanAct then Exit;
  if PJReleaseSheet(FDoc, Task, Who, Err) then Say(FTask + ': ' + PJSheetStateText(shReleased)) else Say(Err);
  Changed;
end;

procedure TPJSheetPanel.AskText(const ALabel, AText: string);
begin
  FAskTask := FTask;
  if Assigned(OnAsk) then OnAsk(ALabel, AText, @Answered);
end;

procedure TPJSheetPanel.AdjustClick(Sender: TObject);
begin
  if (Task = nil) or not CanAct then Exit;
  FAskKind := akWish; AskText(Format(PJT('O que muda na ficha da %s?'), [FTask]), '');
end;

function TPJSheetPanel.FirstIssue(const AChapter: string; out X: TAISheetIssue): Boolean;
var L: TAISheetIssues;
begin
  Result := False; X := Default(TAISheetIssue);
  if Task = nil then Exit;
  L := PJTopIssues(PJSheetIssues(FDoc, Task));
  for X in L do if AI_SHEET_PARTS[X.Part] = AChapter then Exit(True);
end;

procedure TPJSheetPanel.NoteClick(Sender: TObject; const AChapter: string);
var X: TAISheetIssue;
begin
  if not CanAct or not FirstIssue(AChapter, X) then Exit;
  FAskIssue := X;
  if X.Code = 'question' then
  begin
    if X.Sentence = '' then begin NoteClick2(Sender, AChapter); Exit; end;
    PJAnswerQuestion(FDoc, Task, X.Item, X.Sentence, Who); Changed;
    Exit;
  end;
  if HasAI then begin Write(FTask); Exit; end;
  if CanReplace(X) then begin FAskKind := akReplace; AskText(PJSheetIssueText(X), X.Sentence); Exit; end;
  if not CanComplete(X) then begin NoteClick2(Sender, AChapter); Exit; end;
  FAskKind := akPart;
  if X.Part = aspAcceptance then AskText(PJPartTitle(X.Part) + ': ' + PJT('escreva o critério | como medir'), '')
  else AskText(PJPartTitle(X.Part) + ': ' + PJSheetIssueText(X), '');
end;

procedure TPJSheetPanel.NoteClick2(Sender: TObject; const AChapter: string);
var X: TAISheetIssue;
begin
  if not CanAct or not FirstIssue(AChapter, X) then Exit;
  FAskIssue := X;
  if X.Code = 'question' then begin FAskKind := akAnswer; AskText(X.Quote, X.Sentence); end
  else begin FAskKind := akAccept; AskText(PJSheetIssueText(X) + ' ' + PJT('Por que aceita assim?'), ''); end;
end;

procedure TPJSheetPanel.Answered(Sender: TObject; const AText: string);
var T: TPJTask; Err: string;
begin
  Err := '';
  if FAskKind = akListWish then begin AskList(AText); Exit; end;
  T := FDoc.FindTask(FAskTask);
  if (T = nil) or not CanAct then Exit;
  case FAskKind of
    akWish: begin FWish := AText; Write(T.Id); Exit; end;
    akAnswer: PJAnswerQuestion(FDoc, T, FAskIssue.Item, AText, Who);
    akPart: PJAddToPart(FDoc, T, FAskIssue.Part, AText, Who, Err);
    akReplace: PJReplaceSentence(FDoc, T, FAskIssue, AText, Who, Err);
    akAccept: PJAcceptIssue(FDoc, T, FAskIssue, AText, Who);
  end;
  Say(Err);
  Changed;
end;

procedure TPJSheetPanel.PartClick(Sender: TObject; const APart: string);
begin
  View.ScrollToChapter(APart);
end;

procedure TPJSheetPanel.TalkClick(Sender: TObject; APiece: Integer);
begin
  { a IA atende um pedido por vez, e a pessoa vem primeiro }
  Pause;
  if Assigned(OnTalk) then OnTalk(Self, Trim(FTask + ' ' + Trim(StringReplace(View.PieceText(APiece), #9, ', ', [rfReplaceAll]))));
end;

procedure TPJSheetPanel.OriginClick(Sender: TObject; APiece: Integer);
var S: string;
begin
  S := View.PieceRef(APiece);
  if FDoc.FindTask(S) <> nil then Open(S)
  else if Assigned(OnOrigin) then OnOrigin(Self, S);
end;

procedure TPJSheetPanel.SaveWord;
var F, Err, S: string; L: TPJStrings;
begin
  if not Assigned(OnSaveAs) then Exit;
  if FTask <> '' then begin SetLength(L, 1); L[0] := FTask; F := Task.Id + ' ' + Task.Name; end
  else begin L := PJSheetOrder(FDoc); F := FDoc.Name + ', ' + PJT('fichas das tarefas'); end;
  for Err in ['\', '/', ':', '*', '?', '"', '<', '>', '|'] do F := StringReplace(F, Err, '-', [rfReplaceAll]);
  F := F + '.docx';
  if not OnSaveAs(F) then Exit;
  if PJSaveSheetsWord(FDoc, L, F, Err) then S := Format(PJT('Documento salvo: %s'), [F]) else S := Format(PJT('Não consegui salvar o documento: %s'), [Err]);
  Say(S);
end;

{ ---------------- o cartao ---------------- }

function TPJSheetPanel.Card(out M: TAIChatItem): Boolean;
var K, R, D, N, U, Miss, Old: Integer; X: TAISheetIssue; Go: Boolean; L: TPJStrings; S, Id: string; Spec: TPJAskSpec; AI: Boolean; I: Integer;

  procedure Put(const S: string);
  begin
    if FReadOnly then Exit;
    SetLength(M.Buttons, Length(M.Buttons) + 1); M.Buttons[High(M.Buttons)] := S;
  end;

begin
  Result := False; M := AIChatItem(cikCard, 'fichas', '');
  if (FDoc.Mode <> pmAssisted) or (FDoc.DecisionLock <> '') and not Running then Exit;
  M.Accent := clSuitePrimary; M.MainButton := True;
  if Running then
  begin
    M.Title := Progress; M.Text := PJT('Pode ir lendo as que já estão prontas.');
    if FWork = swList then M.Text := '';
    PJSheetCount(FDoc, K, R, D);
    if R > D then Put(PJT('Liberar todas as prontas'));
    Put(PJT('Pausar')); if FWork <> swList then Put(PJT('Ver as fichas'));
    M.MainButton := False;
    Exit(True);
  end;
  if Side.Ask.Mode = pmFailed then
  begin
    M.Kind := cikFail; M.Text := Side.Ask.Text;
    for I := 0 to 1 do if Side.Ask.Button(I).Visible then Put(Side.Ask.Button(I).Caption);
    Exit(True);
  end;
  AI := PJLoadAskSpec(Spec, S);
  L := PJListWaiting(FDoc);
  if L <> nil then
  begin
    M.Title := Format(PJT('Proponho %d tarefas.'), [Length(L)]);
    for I := 0 to High(L) do if I < 12 then M.Text := M.Text + LineEnding + '• ' + FDoc.FindTask(L[I]).Name + ' (' + KindCaption(FDoc.FindTask(L[I]).Kind) + ')';
    if Length(L) > 12 then M.Text := M.Text + LineEnding + Format(PJT('E mais %d.'), [Length(L) - 12]);
    M.Text := Trim(M.Text);
    M.Detail := PJT('Todo requisito tem tarefa. Peça para juntar, dividir ou tirar antes de aceitar.');
    if AI then
    begin
      Put(PJT('Aceitar e escrever as fichas'));
      M.Detail := M.Detail + LineEnding + Format(PJT('A ficha diz tudo o que quem vai fazer precisa saber. Vão para %s os dados registrados no projeto; nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
    end
    else Put(PJT('Aceitar a lista'));
    Put(PJT('Ver a lista')); if AI then Put(PJT('Mudar a lista…'));
    Exit(True);
  end;
  PJSheetCount(FDoc, K, R, D);
  if K = 0 then Exit;
  Go := R > D; N := 0; U := 0; Miss := 0; Old := 0;
  for Id in PJSheetOrder(FDoc) do
    case PJSheetState(FDoc, FDoc.FindTask(Id)) of
      shNone: Inc(N);
      shOutdated: Inc(Old);
      shUnread: Inc(U);
      shMissing: Inc(Miss);
    end;
  if FWeak then
  begin
    M.Accent := clSuiteWarning; M.Title := PJT('Esta IA não está conseguindo detalhar.');
    M.Text := PJT('Duas fichas seguidas voltaram incompletas. O que ficou pronto está guardado. Um modelo maior costuma resolver.');
    Put(PJT('Trocar a IA')); Put(PJT('Tentar de novo')); Put(PJT('Ver as fichas'));
    Exit(True);
  end;
  if N > 0 then
  begin
    { projeto que ja produzia sem fichas nao e cobrado por elas }
    if R + U + Miss = 0 then
    begin
      M.Title := Format(PJT('Faltam as fichas de %d tarefas.'), [N]);
      M.Text := PJT('Cada ficha diz tudo o que quem vai fazer precisa saber: medidas, passos, riscos e como conferir. Escrevo uma por vez e releio cada uma.');
    end
    else M.Title := Format(PJT('Fichas prontas: %d de %d.'), [R, K]);
    { diz qual ficou para tras, em vez de so um erro }
    S := '';
    for Id in PJSheetOrder(FDoc) do if FFailed.IndexOf(Id) >= 0 then S := S + LineEnding + '• ' + Id + ' ' + FDoc.FindTask(Id).Name;
    if S <> '' then begin M.Accent := clSuiteWarning; M.Text := PJT('Não consegui terminar estas. Posso tentar de novo:') + S; end;
    if AI then
    begin
      M.Detail := Format(PJT('São de %d a %d pedidos à IA. O que está registrado no projeto vai para %s; nenhum arquivo é enviado.'), [N * 2 + U, (N * 2 + U) * 3, PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
      if R + U + Miss = 0 then Put(PJT('Escrever as fichas')) else Put(PJT('Continuar as fichas'));
    end;
    if Go then Put(PJT('Liberar todas as prontas'));
    Put(PJT('Ver as fichas'));
    Exit(True);
  end;
  if U > 0 then
  begin
    M.Title := Format(PJT('Fichas esperando a segunda leitura: %d.'), [U]);
    if AI then
    begin
      M.Text := PJT('Releio cada uma como se fosse executar, ou você lê e confirma.');
      M.Detail := Format(PJT('São de %d a %d pedidos à IA. O que está registrado no projeto vai para %s; nenhum arquivo é enviado.'), [U, U * 3, PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
      Put(PJT('Reler com a IA'));
    end
    else M.Text := PJT('Leia cada uma como se fosse executar e confirme.');
    Put(PJT('Ver as fichas'));
    Exit(True);
  end;
  { nada se refaz sozinho: o que faltou aparece todo de uma vez, e a pessoa
    escolhe entre refazer e seguir com o que esta escrito }
  if Miss + Old > 0 then
  begin
    M.Accent := clSuiteWarning;
    if AI then M.Title := PJT('Quer refazer numa segunda revisão, ou continuar como está?') else M.Title := PJT('Quer completar as fichas, ou continuar como está?');
    if Old > 0 then M.Text := Format(PJT('O projeto mudou depois de %d fichas escritas.'), [Old]);
    if Miss > 0 then
    begin
      S := ''; I := 0;
      for Id in PJSheetOrder(FDoc) do
        if PJSheetState(FDoc, FDoc.FindTask(Id)) = shMissing then
        begin
          Inc(I); if I > 6 then Continue;
          X := PJTopIssues(PJSheetIssues(FDoc, FDoc.FindTask(Id)), 1)[0];
          S := S + LineEnding + '• ' + Id + ' ' + FDoc.FindTask(Id).Name + ': ' + PJSheetIssueText(X);
          if (X.Code = 'question') and (X.Sentence <> '') then S := S + ' ' + Format(PJT('Sugestão: %s'), [X.Sentence]);
        end;
      if M.Text <> '' then M.Text := M.Text + LineEnding + LineEnding;
      M.Text := M.Text + PJT('O que faltou:') + S;
      if I > 6 then M.Text := M.Text + LineEnding + Format(PJT('E mais %d.'), [I - 6]);
    end;
    M.Detail := PJT('Continuar libera as fichas para a execução, e não pergunto de novo sobre estes pontos.');
    Put(PJT('Continuar como está'));
    if AI then Put(PJT('Refazer numa segunda revisão')) else Put(PJT('Abrir a primeira'));
    Put(PJT('Ver as fichas'));
    Exit(True);
  end;
  L := PJAnalystChoices(FDoc);
  if D < K then
  begin
    M.Accent := clSuiteSuccess;
    M.Title := Format(PJT('%d fichas prontas.'), [R]);
    if L <> nil then
    begin
      M.Text := Format(PJT('Decisões minhas para você conferir (%d):'), [Length(L)]);
      for I := 0 to Min(High(L), 7) do M.Text := M.Text + LineEnding + '• ' + L[I];
      if Length(L) > 8 then M.Text := M.Text + LineEnding + Format(PJT('E mais %d.'), [Length(L) - 8]);
    end;
    Put(PJT('Liberar todas as prontas')); Put(PJT('Ver as fichas'));
    Exit(True);
  end;
  M := AIChatItem(cikNote, 'fichas', '✓ ' + Format(PJT('Fichas liberadas: %d.'), [D])); M.Link := PJT('Ver as fichas');
  Result := True;
end;

procedure TPJSheetPanel.CardPress(const ACaption: string);
var Id: string; I: Integer;
begin
  if ACaption = PJT('Pausar') then Pause
  else if (ACaption = PJT('Ver a lista')) or (ACaption = PJT('Ver as fichas')) then Open('')
  else if ACaption = PJT('Aceitar a lista') then AcceptList
  else if ACaption = PJT('Aceitar e escrever as fichas') then begin AcceptList; if PJListWaiting(FDoc) = nil then Write; end
  else if ACaption = PJT('Mudar a lista…') then begin FAskKind := akListWish; AskText(PJT('O que muda na lista? Exemplo: junte as duas tampas.'), ''); end
  else if ACaption = PJT('Continuar como está') then KeepAsIs
  else if ACaption = PJT('Refazer numa segunda revisão') then Write('', True)
  else if (ACaption = PJT('Escrever as fichas')) or (ACaption = PJT('Continuar as fichas')) or (ACaption = PJT('Reler com a IA')) then Write
  else if ACaption = PJT('Liberar todas as prontas') then ReleaseReady
  else if ACaption = PJT('Abrir a primeira') then
  begin
    for Id in PJSheetOrder(FDoc) do if PJSheetState(FDoc, FDoc.FindTask(Id)) = shMissing then begin Open(Id); Exit; end;
    Open('');
  end
  else if ACaption = PJT('Trocar a IA') then begin FWeak := False; if Assigned(Side.Ask.OnConfigure) then Side.Ask.OnConfigure(Self); Changed; end
  else if Side.Ask.Mode = pmFailed then
  begin
    for I := 0 to 1 do if Side.Ask.Button(I).Visible and (Side.Ask.Button(I).Caption = ACaption) then begin Side.Ask.Button(I).Click; Exit; end;
  end
  else if ACaption = PJT('Tentar de novo') then Write;
end;

function TPJSheetPanel.HeaderText: string;
begin
  Result := FTitle.Caption + LineEnding + FLine.Caption;
end;

function TPJSheetPanel.BadgeText: string;
begin
  Result := FBadge.Caption;
end;

{ ---------------- a coluna ---------------- }

const
  CAPTIONS: array[TPJSheetAction] of string = ('Pausar', 'Aceitar a lista', 'Mudar a lista…', '', 'Escrever sem a IA', 'Li, dá para executar',
    'Liberar todas as prontas', 'Voltar à lista', 'Salvar em Word');

constructor TPJSheetSide.CreateFor(AOwner: TComponent; APanel: TPJSheetPanel);
var A: TPJSheetAction;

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
  FTitle := Text(True, False); FCount := Text(True, False); FCount.Alignment := taRightJustify; FText := Text(False, False); FNote := Text(False, True);
  Parts := TPJPartList.Create(Self); Parts.Parent := FBox; Parts.OnPart := @APanel.PartClick;
  Ask := TPJAskPanel.Create(Self); Ask.Parent := FBox; Ask.OnChange := @AskChanged;
  for A := Low(A) to High(A) do
  begin
    FButtons[A] := TSuiteButton.Create(Self); FButtons[A].Parent := FBox; FButtons[A].Tag := Ord(A); FButtons[A].TabStop := True; FButtons[A].OnClick := @Click;
    if A in [saAccept, saWrite, saRead, saRelease] then FButtons[A].SetLook(sbsSolid, clSuitePrimary) else FButtons[A].SetLook(sbsOutline, clSuitePrimary);
  end;
end;

procedure TPJSheetSide.AskChanged(Sender: TObject);
begin
  if FButtons[High(TPJSheetAction)] <> nil then Place;
end;

procedure TPJSheetSide.Click(Sender: TObject);
begin
  case TPJSheetAction(TSuiteButton(Sender).Tag) of
    saPause: FPanel.Pause;
    saAccept: FPanel.AcceptList;
    saWish: FPanel.CardPress(PJT('Mudar a lista…'));
    saWrite: FPanel.Write(FPanel.OpenTask);
    saByHand: FPanel.WriteByHand;
    saRead: FPanel.MarkRead;
    saRelease: FPanel.ReleaseReady;
    saBack: FPanel.Open('');
    saWord: FPanel.SaveWord;
  end;
end;

procedure TPJSheetSide.Rebuild;
var P: TPJProject; T: TPJTask; On_: set of TPJSheetAction; A: TPJSheetAction; L: TAISheetIssues; X: TAISheetIssue; Q: TAISheetPart; S: string; AI, Free_: Boolean;
  K, R, D, N: Integer; St: TPJSheetState;
begin
  P := FPanel.FDoc; T := FPanel.Task; On_ := []; AI := FPanel.HasAI; Free_ := FPanel.CanAct;
  FNote.Caption := ''; FCount.Caption := ''; FText.Caption := ''; Parts.Visible := False;
  for A := Low(A) to High(A) do FButtons[A].Caption := PJT(CAPTIONS[A]);
  if FPanel.Running then begin Include(On_, saPause); FText.Caption := FPanel.Progress; end;
  if T <> nil then
  begin
    FTitle.Caption := PJT('Ficha'); St := PJSheetState(P, T);
    Include(On_, saBack);
    if T.Sheet.WrittenAt = 0 then
    begin
      if not FPanel.Running then
        if T.State = tsSuggested then FText.Caption := PJT('Aceite a lista antes de escrever a ficha.')
        else FText.Caption := PJT('Esta tarefa ainda não tem ficha.');
      FButtons[saWrite].Caption := PJT('Escrever a ficha');
      if Free_ and PJNeedsSheet(T) then begin if AI then Include(On_, saWrite); Include(On_, saByHand); end;
    end
    else
    begin
      L := PJSheetIssues(P, T); FCount.Caption := Format(PJT('%d de 14'), [PJGoodParts(L)]);
      if L = nil then FCount.Font.Color := clSuiteSuccess else FCount.Font.Color := clSuiteWarning;
      for Q := Low(Q) to High(Q) do
      begin
        Parts.Missing[Q] := '';
        for X in L do if (X.Part = Q) and (Parts.Missing[Q] = '') then Parts.Missing[Q] := PJSheetIssueText(X);
      end;
      Parts.Visible := True; Parts.Invalidate;
      S := '';
      case St of
        shMissing: if Length(L) > 3 then S := Format(PJT('Mostro os três pontos mais importantes. Depois destes, mais %d.'), [Length(L) - 3]);
        shUnread: S := PJT('Está completa. Falta alguém ler como se fosse executar.');
        shReady: S := PJT('Pronta. Pode liberar.');
        shReleased: S := Format(PJT('Liberada por %s em %s.'), [T.Sheet.ReleasedBy, FormatDateTime('dd"/"mm"/"yyyy', T.Sheet.ReleasedAt)]);
        shOutdated: S := PJT('O projeto mudou depois desta ficha. Falta escrever de novo.');
      end;
      if not FPanel.Running then FText.Caption := S;
      FNote.Caption := Format(PJT('Escrita por %s.'), [T.Sheet.WrittenBy]);
      if T.Sheet.ReadBy <> '' then FNote.Caption := FNote.Caption + ' ' + Format(PJT('Relida por %s.'), [T.Sheet.ReadBy]);
      if Free_ then
      begin
        if St = shUnread then Include(On_, saRead);
        if AI and (St in [shOutdated, shMissing, shUnread]) then
        begin
          Include(On_, saWrite);
          if St = shOutdated then FButtons[saWrite].Caption := PJT('Escrever de novo') else if St = shMissing then FButtons[saWrite].Caption := PJT('Corrigir com a IA')
          else FButtons[saWrite].Caption := PJT('Reler com a IA');
        end;
      end;
      Include(On_, saWord);
    end;
  end
  else
  begin
    FTitle.Caption := PJT('Fichas'); PJSheetCount(P, K, R, D);
    if K > 0 then FCount.Caption := Format(PJT('%d de %d prontas'), [R, K]);
    FCount.Font.Color := clSuiteText;
    N := Length(PJListWaiting(P));
    if not FPanel.Running then
      if N > 0 then FText.Caption := Format(PJT('Proponho %d tarefas.'), [N]) + ' ' + PJT('Todo requisito tem tarefa. Peça para juntar, dividir ou tirar antes de aceitar.')
      else FText.Caption := PJT('Clique numa tarefa e em Abrir a ficha.');
    if D > 0 then FNote.Caption := Format(PJT('Fichas liberadas: %d.'), [D]);
    if Free_ then
    begin
      if N > 0 then begin Include(On_, saAccept); if AI then Include(On_, saWish); end
      else if AI and (R < K) then
      begin
        Include(On_, saWrite);
        if R = 0 then FButtons[saWrite].Caption := PJT('Escrever as fichas') else FButtons[saWrite].Caption := PJT('Continuar as fichas');
      end;
      if (N = 0) and (R > D) then Include(On_, saRelease);
    end;
    if R > 0 then Include(On_, saWord);
  end;
  if P.DecisionLock <> '' then FNote.Caption := Trim(P.DecisionLock + LineEnding + FNote.Caption);
  if FPanel.ReadOnly then FNote.Caption := PJT('Este arquivo é só para leitura.');
  for A := Low(A) to High(A) do FButtons[A].Visible := A in On_;
  Place;
end;

procedure TPJSheetSide.Resize;
begin
  inherited Resize;
  if FButtons[High(TPJSheetAction)] <> nil then Place;
end;

procedure TPJSheetSide.Place;
var Y, W, X, H: Integer; Bmp: TBitmap; A: TPJSheetAction;

  procedure Put(L: TLabel; AGap: Integer);
  begin
    if L.Caption = '' then begin L.SetBounds(X, Y, W, 0); Exit; end;
    Bmp.Canvas.Font.Assign(L.Font); H := PJTextRect(Bmp.Canvas, L.Caption, W).Bottom + PJPx(2);
    L.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(AGap));
  end;

begin
  if FLaying then Exit;
  FLaying := True; Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    X := PJPx(16); W := Max(PJPx(120), Width - PJPx(36)); Y := PJPx(14) - FBox.VertScrollBar.Position;
    FTitle.SetBounds(X, Y, W div 2, PJPx(20)); FCount.SetBounds(X + W div 3, Y, W - W div 3, PJPx(20)); Inc(Y, PJPx(28));
    if Parts.Visible then begin Parts.SetBounds(X - PJPx(4), Y, W + PJPx(8), Parts.WantedHeight); Inc(Y, Parts.Height + PJPx(10)); end;
    Put(FText, 10);
    if Ask.Visible then begin Ask.Width := W; H := Ask.WantedHeight; Ask.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(10)); end;
    for A := Low(A) to High(A) do if FButtons[A].Visible then begin FButtons[A].SetBounds(X, Y, W, PJPx(34)); Inc(Y, PJPx(42)); end;
    Inc(Y, PJPx(4)); Put(FNote, 14);
  finally Bmp.Free; FLaying := False; end;
end;

function TPJSheetSide.Button(A: TPJSheetAction): TSuiteButton;
begin
  Result := FButtons[A];
end;

function TPJSheetSide.CountText: string;
begin
  Result := FCount.Caption;
end;

function TPJSheetSide.BodyText: string;
begin
  Result := FText.Caption;
end;

function TPJSheetSide.NoteText: string;
begin
  Result := FNote.Caption;
end;

end.
