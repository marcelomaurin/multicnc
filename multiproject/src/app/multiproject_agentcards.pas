unit multiproject_agentcards;

{ O trabalho dos outros programas, na conversa (MA11), tela 5 da ficha.

  Um cartao por trabalho, que muda no lugar; varios ao mesmo tempo viram um quadro
  so. A pergunta para a pessoa e o cartao de duvida da conversa: daqui sai so de
  quem ela veio. Regras em multiproject_agents; aqui, texto, botoes e o relogio que
  olha a pasta enquanto ha trabalho. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, ExtCtrls, Graphics, Forms, Controls, StdCtrls, Dialogs, aichatview, multisuite_agentmsg, multisuite_controls,
  multiproject_types, multiproject_document, multiproject_lang, multiproject_sheet, multiproject_kinds, multiproject_execute, multiproject_states, multiproject_agents, multiproject_sheetpanel, multiproject_pics;

type
  { o executavel que faz esta tarefa; '' = nao instalado }
  TPJAgentProgram = function(T: TPJTask): string of object;

  TPJAgentCards = class(TComponent)
  private
    FDoc: TPJProject;
    FTimer: TTimer;
    FStopping, FAdjusting: string;       // tarefa esperando a confirmacao de Parar, ou o texto
    FAdjustKind: (akAdjust, akAccept);
    FStates: TStringList;                // tarefa=ultimo estado dito no rodape
    FOpenLogs: TStringList;              // registro inteiro, e nao so o fim
    FSkipped: TStringList;               // a pessoa disse que faz ela mesma
    FPics: TStringList;                  // imagens dos cartoes; a vista aponta para elas
    FLastClosed: string;                 // a ultima que fechou sozinha: ela ainda aparece inteira
    FExe: string;
    FExeAge: LongInt;
    FExeKnows, FReadOnly: Boolean;
    function Picture(const AFile: string): TBitmap;
    procedure SameFile;
    function JobCard(J: TPJAgentJob): TAIChatItem;
    procedure Told(Sender: TObject; const AText: string);
    procedure Tick(Sender: TObject);
    function Knows(const AExe: string): Boolean;
    function Label_(const AId: string): string;
    procedure Say(const S: string);
    procedure Changed;
    procedure SayStates;
    function NextPart(out AArtifact: string): TPJTask;
    procedure CloseAlone;
    function LastClosed: TPJAgentJob;
  public
    Desk: TPJAgentDesk;
    OnProgram: TPJAgentProgram;
    OnProjectFile: function: string of object;
    { onde a peca vai ser gravada }
    OnArtifact: function(T: TPJTask): string of object;
    { a pessoa abre o programa para fazer ou ver a tarefa }
    OnOpenTool: TPJSheetEvent;
    OnChanged, OnProgress: TNotifyEvent;   // o projeto mudou; so o andamento mudou
    OnTick: TNotifyEvent;                  // a cada segundo, enquanto ha trabalho
    OnStatus: TPJSheetEvent;
    OnAsk: TPJSheetAsk;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject);
    destructor Destroy; override;
    { antes de a conversa se refazer: as imagens velhas somem aqui }
    procedure ProjectOpened;
    { olha a pasta agora }
    procedure Look;
    function Cards(AReadOnly: Boolean): TAIChatItems;
    { so o desta tarefa, para a janela de andamento }
    function CardOf(const ATaskId: string): TAIChatItems;
    { a pessoa pediu pelo botao direito: gera a peca de novo com a IA }
    function Redo(T: TPJTask): Boolean;
    procedure ShowScriptFile(const AFile: string);
    { False = o cartao nao e daqui }
    function Press(const AId, ACaption: string): Boolean;
    function PressLink(const AId: string): Boolean;
    { o que o programa faz agora, e ha quanto tempo; '' = nenhum trabalhando neste cartao }
    function Live(const AId: string): string;
    { a imagem do cartao, em tamanho grande }
    function Shown(const AId: string): TPJShownList;
    { "MultiCAD, T-0003, parado"; '' = a duvida nao veio de um programa }
    function DoubtBadge(const AId: string; out AWhy: string): string;
    property ReadOnly: Boolean read FReadOnly write FReadOnly;
    property Timer: TTimer read FTimer;
  end;

implementation

const
  CARD = 'ag-';
  NOTE = 'agn-';
  OFFER = 'ago-';

constructor TPJAgentCards.CreateFor(AOwner: TComponent; ADoc: TPJProject);
begin
  inherited Create(AOwner);
  FDoc := ADoc; Desk := TPJAgentDesk.Create(ADoc);
  FStates := TStringList.Create; FSkipped := TStringList.Create; FOpenLogs := TStringList.Create; FPics := TStringList.Create; FPics.OwnsObjects := True;
  FTimer := TTimer.Create(Self); FTimer.Enabled := False; FTimer.Interval := 1000; FTimer.OnTimer := @Tick;
end;

destructor TPJAgentCards.Destroy;
begin
  FTimer.Enabled := False;
  Desk.Free; FStates.Free; FSkipped.Free; FOpenLogs.Free; FPics.Free;
  inherited Destroy;
end;

procedure TPJAgentCards.Say(const S: string);
begin
  if Assigned(OnStatus) then OnStatus(Self, S);
end;

procedure TPJAgentCards.Changed;
begin
  FTimer.Enabled := Desk.Watching;
  Desk.Touched := False;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJAgentCards.ProjectOpened;
begin
  FStopping := ''; FAdjusting := ''; FStates.Clear; FLastClosed := ''; FSkipped.Clear; FOpenLogs.Clear; FPics.Clear;
  if Assigned(OnProjectFile) then Desk.Open(OnProjectFile()) else Desk.Open('');
  FTimer.Enabled := Desk.Watching;
end;

{ salvo noutro lugar: as pastas dos trabalhos sao outras }
procedure TPJAgentCards.SameFile;
begin
  if Assigned(OnProjectFile) and (OnProjectFile() <> Desk.ProjectFile) then Desk.Open(OnProjectFile());
end;

{ refeita, a imagem tem outra hora e entra de novo; a velha espera o projeto fechar,
  porque a vista ainda pode estar com ela }
function TPJAgentCards.Picture(const AFile: string): TBitmap;
var K: Integer; Key, Err: string;
begin
  if (AFile = '') or not FileExists(AFile) then Exit(nil);
  Key := AFile + '|' + IntToStr(FileAge(AFile)); K := FPics.IndexOf(Key);
  if K < 0 then K := FPics.AddObject(Key, PJLoadPicture(AFile, 640, Err));
  Result := TBitmap(FPics.Objects[K]);
end;

procedure TPJAgentCards.Tick(Sender: TObject);
begin
  Look;
  if FTimer.Enabled and Assigned(OnTick) then OnTick(Self);
end;

{ o rodape diz so a mudanca, uma vez }
procedure TPJAgentCards.SayStates;
var I: Integer; S: string; J: TPJAgentJob;
begin
  for I := 0 to Desk.Count - 1 do
  begin
    J := Desk[I]; S := IntToStr(Ord(J.State) + 100 * Ord(J.Waits));
    if FStates.Values[J.TaskId] = S then Continue;
    FStates.Values[J.TaskId] := S;
    if J.State = jsAsking then Say(Format(PJT('Parado na %s: o %s tem uma pergunta para você.'), [J.TaskId, J.App]))
    else if J.State in [jsWorking, jsAnswered, jsFell, jsMute, jsDone, jsStopped] then Say(JobCard(J).Title);
  end;
end;

function TPJAgentCards.LastClosed: TPJAgentJob;
begin
  Result := Desk.Find(FLastClosed);
  if (Result <> nil) and ((Result.State <> jsAccepted) or not Result.Auto) then Result := nil;
end;

{ a proxima peca da lista, so no assistido: as fichas liberadas ja sao o pedido da
  pessoa. nil = nenhuma, ou ha um programa ocupado. Nunca por cima de um arquivo que ja existe }
function TPJAgentCards.NextPart(out AArtifact: string): TPJTask;
var I: Integer; Id, Exe: string; T: TPJTask;
begin
  Result := nil; AArtifact := '';
  if (FDoc.Mode <> pmAssisted) or not Assigned(OnArtifact) or not Assigned(OnProgram) then Exit;
  for I := 0 to Desk.Count - 1 do if Desk[I].State in [jsOpening, jsWorking, jsAsking, jsAnswered] then Exit;
  for Id in PJSheetOrder(FDoc) do
  begin
    T := FDoc.FindTask(Id);
    if (T.Kind <> tkPart) or (T.State <> tsPlanned) or (Desk.Find(Id) <> nil) or (FSkipped.IndexOf(Id) >= 0) or not PJNeedsFile(T) or (Desk.CannotStart(T) <> '') then Continue;
    Exe := OnProgram(T);
    if (Exe = '') or not Knows(Exe) then Continue;
    AArtifact := OnArtifact(T);
    if (AArtifact = '') or FileExists(AArtifact) then Continue;
    Exit(T);
  end;
end;

{ a IA fez e o programa terminou: a tarefa fecha, e a proxima comeca }
procedure TPJAgentCards.CloseAlone;
var I: Integer; J: TPJAgentJob; T: TPJTask; F, Err, S, Why: string; Now_, Ok: Boolean;
begin
  if FReadOnly then Exit;
  S := ''; Now_ := False;
  for I := 0 to Desk.Count - 1 do
  begin
    J := Desk[I]; Ok := Desk.CloseAlone(J, Err);
    if not Ok and (Err = '') then Continue;
    FLastClosed := J.TaskId; T := FDoc.FindTask(J.TaskId);
    if not Ok then S := PJTMsg(Err)
    else if T.State = tsDone then S := Format(PJT('%s pronta: a tarefa fechou sozinha.'), [Label_(J.TaskId)])
    else begin CanSetState(FDoc, J.TaskId, tsDone, Why); S := Format(PJT('%s pronta, mas a tarefa ainda não fecha: %s'), [Label_(J.TaskId), PJTMsg(Why)]); end;
    FStates.Values[J.TaskId] := IntToStr(Ord(J.State));
    { terminou agora, e nao com o MultiProject fechado: so entao abre outro programa }
    Now_ := Now_ or Ok and (J.Started <> 0);
  end;
  if S = '' then Exit;
  T := nil; if Now_ then T := NextPart(F);
  if T <> nil then
    if Desk.Start(T, F, Err) then S := S + ' ' + Format(PJT('Abrindo o %s para fazer a %s.'), [PJKindInfo(T.Kind).ToolName, Label_(T.Id)])
    else S := S + ' ' + PJTMsg(Err);
  Changed; Say(S);
  if Assigned(OnProgress) then OnProgress(Self);
end;

procedure TPJAgentCards.Look;
begin
  SameFile;
  if FReadOnly then Exit;
  if Desk.Poll then
  begin
    if Desk.Touched then Changed
    else if Assigned(OnProgress) then OnProgress(Self);
    SayStates;
  end;
  CloseAlone;
  FTimer.Enabled := Desk.Watching;
end;

{ o executavel so e lido de novo quando muda }
function TPJAgentCards.Knows(const AExe: string): Boolean;
begin
  if (AExe <> FExe) or (FileAge(AExe) <> FExeAge) then
  begin FExe := AExe; FExeAge := FileAge(AExe); FExeKnows := SuiteProgramHasAgent(AExe); end;
  Result := FExeKnows;
end;

function TPJAgentCards.Label_(const AId: string): string;
var T: TPJTask;
begin
  T := FDoc.FindTask(AId); Result := AId;
  if T <> nil then Result := AId + ' ' + T.Name;
end;

function TPJAgentCards.DoubtBadge(const AId: string; out AWhy: string): string;
var J: TPJAgentJob; K: Integer;
begin
  Result := ''; AWhy := ''; J := Desk.JobOfDoubt(AId);
  if J = nil then Exit;
  Result := Format(PJT('%s, %s, parado'), [J.App, J.TaskId]);
  K := FDoc.Decisions.IndexOf(AId);
  if J.Question.Text = FDoc.Decisions[K].Question then AWhy := J.Question.Why;
end;

function TPJAgentCards.Shown(const AId: string): TPJShownList;
var J: TPJAgentJob;
begin
  Result := nil;
  if Pos(CARD, AId) <> 1 then Exit;
  J := Desk.Find(Copy(AId, Length(CARD) + 1, MaxInt));
  if (J = nil) or (J.Result.Image = '') then Exit;
  SetLength(Result, 1);
  Result[0].FileName := J.Result.Image; Result[0].Title := Label_(J.TaskId);
  Result[0].Detail := Format(PJT('Desenho feito pelo %s'), [J.App]);
end;

function TPJAgentCards.Live(const AId: string): string;
var J: TPJAgentJob; N: Integer;
begin
  Result := '';
  if Pos(CARD, AId) <> 1 then Exit;
  J := Desk.Find(Copy(AId, Length(CARD) + 1, MaxInt));
  if (J = nil) or not J.Busy or J.Waits or (J.Log = nil) then Exit;
  N := (GetTickCount64 - J.Since) div 1000;
  Result := Format('%s: %s (%d:%.2d)', [J.App, J.Log[High(J.Log)].Text, N div 60, N mod 60]);
end;

procedure TPJAgentCards.ShowScriptFile(const AFile: string);
var W: TForm; M: TMemo; L: TStringList;
begin
  L := TStringList.Create; W := TForm.CreateNew(nil);
  try
    try L.LoadFromFile(AFile); except on E: Exception do begin Say(E.Message); Exit; end; end;
    W.Caption := ExtractFileName(AFile); W.Position := poScreenCenter; W.Width := 760; W.Height := 560;
    M := TMemo.Create(W); M.Parent := W; M.Align := alClient; M.ReadOnly := True; M.WordWrap := False; M.ScrollBars := ssAutoBoth;
    M.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'Monospace'{$ENDIF}; M.Lines.Assign(L);
    W.ShowModal;
  finally W.Free; L.Free; end;
end;

{ ---------------- os cartoes ---------------- }

function MeasureLine(const M: TPJMeasure): string;
begin
  case M.State of
    msOut: Result := Format(PJT('%s: pedido %s, medido %s. Está fora.'), [M.Name, M.Asked, M.Got]);
    msMissing: Result := Format(PJT('%s: pedido %s, e não foi medido.'), [M.Name, M.Asked]);
    msUnsure: Result := Format(PJT('%s: pedido %s, medido %s. Não consigo comparar: confira você.'), [M.Name, M.Asked, M.Got]);
    else Result := Format(PJT('%s: pedido %s, medido %s.'), [M.Name, M.Asked, M.Got]);
  end;
  if (M.State = msOut) and M.Exact then Result := Result + ' ' + PJT('A ficha não dá tolerância.');
end;

function TPJAgentCards.JobCard(J: TPJAgentJob): TAIChatItem;
const STATES: array[TPJMeasureState] of string = ('certo', 'FORA', 'não medido', 'conferir');
var M: TPJMeasure; S: string; Free_: Boolean; Pic: TBitmap; K: Integer;

  procedure Put(const S: string);
  begin
    if FReadOnly then Exit;
    SetLength(Result.Buttons, Length(Result.Buttons) + 1); Result.Buttons[High(Result.Buttons)] := S;
  end;

  procedure Line(const S: string);
  begin
    if Result.Text <> '' then Result.Text := Result.Text + LineEnding;
    Result.Text := Result.Text + S;
  end;

  { o que ja aconteceu, com a hora; o fim, ou tudo quando a pessoa pede }
  procedure Story(ALast: Integer);
  const DOT: array[Boolean] of string = ('', '✗ ');
  var I, First: Integer;
  begin
    if J.Log = nil then Exit;
    First := 0;
    if FOpenLogs.IndexOf(J.TaskId) >= 0 then begin if Length(J.Log) > ALast then Result.Link := PJT('Ver menos'); end
    else if Length(J.Log) > ALast then begin First := Length(J.Log) - ALast; Result.Link := PJT('Ver o registro inteiro'); end;
    if First > High(J.Log) then Exit;
    if Result.Text <> '' then Line('');
    for I := First to High(J.Log) do Line(FormatDateTime('hh":"nn":"ss', J.Log[I].When) + '  ' + DOT[J.Log[I].Bad] + J.Log[I].Text);
  end;

  procedure Row(const S: string);
  begin
    SetLength(Result.Rows, Length(Result.Rows) + 1); Result.Rows[High(Result.Rows)] := S;
  end;

begin
  Result := AIChatItem(cikCard, CARD + J.TaskId, ''); Result.Accent := clSuitePrimary; Result.Badge := J.App + ', ' + J.TaskId;
  Free_ := FDoc.DecisionLock = '';
  case J.State of
    jsOpening:
      begin
        if J.Seen then
        begin
          Result.Title := Format(PJT('O %s abriu e vai começar a %s.'), [J.App, Label_(J.TaskId)]);
          Line(Format(PJT('Se ele não andar, olhe a janela do %s: ele pode estar pedindo a sua permissão ou a configuração da IA.'), [J.App]));
        end
        else Result.Title := Format(PJT('Abrindo o %s para fazer a %s.'), [J.App, Label_(J.TaskId)]);
        Story(6); Put(PJT('Parar'));
      end;
    jsWorking:
      begin
        Result.Title := Format(PJT('O %s está fazendo a %s.'), [J.App, Label_(J.TaskId)]);
        if J.Waits then
        begin
          Result.Accent := clSuiteWarning; Result.Title := Format(PJT('O %s espera você na janela dele, na %s.'), [J.App, Label_(J.TaskId)]);
          Line(J.Doing);
        end;
        Story(8); Put(PJT('Parar'));
      end;
    jsAsking:
      begin
        Result.Accent := clSuiteWarning; Result.Title := J.Question.Text; Line(J.Question.Why);
        for K := 0 to Min(3, High(J.Question.Options)) do Put(J.Question.Options[K].Answer);
        Put(PJT('Responder…')); Put(PJT('Parar'));
      end;
    jsAnswered:
      begin
        Result.Title := Format(PJT('O %s espera na %s.'), [J.App, Label_(J.TaskId)]);
        Line(PJT('Sua resposta vai para ele assim que a revisão for aprovada e a ficha estiver liberada.')); Put(PJT('Parar'));
      end;
    jsStopped:
      begin
        Result.Accent := clSuiteWarning;
        if J.Step > 0 then Result.Title := Format(PJT('O %s parou no passo %d de %d da %s.'), [J.App, J.Step, J.Steps, Label_(J.TaskId)])
        else Result.Title := Format(PJT('O %s parou a %s.'), [J.App, Label_(J.TaskId)]);
        if J.Reason <> '' then Line(J.Reason);
        Line(PJT('O que ele fez até agora está guardado.')); Story(4);
        if Free_ then begin Put(PJT('Pedir de novo')); Put(PJT('Fazer eu mesmo')); end;
      end;
    jsFell:
      begin
        Result.Accent := clSuiteWarning;
        if J.Reason <> '' then begin Result.Title := Format(PJT('Não consegui abrir o %s.'), [J.App]); Line(PJTMsg(J.Reason)); end
        else if J.Silent then
        begin
          Result.Title := Format(PJT('O %s parou de dar sinal na %s.'), [J.App, Label_(J.TaskId)]);
          Line(PJT('Ele pode estar ocupado. Se a janela dele está aberta, espere: eu volto sozinho quando ele responder.'));
        end
        else if J.Step > 0 then Result.Title := Format(PJT('O %s fechou no passo %d de %d da %s.'), [J.App, J.Step, J.Steps, Label_(J.TaskId)])
        else Result.Title := Format(PJT('O %s está fechado, e a %s não terminou.'), [J.App, Label_(J.TaskId)]);
        if (J.Reason = '') and not J.Silent then Line(Format(PJT('Continuar abre o %s de novo, e ele segue de onde parou.'), [J.App]));
        Story(6);
        if Free_ then
        begin
          if J.Reason <> '' then Put(PJT('Tentar de novo')) else Put(PJT('Continuar'));
          if J.Step > 0 then Put(PJT('Recomeçar')); Put(PJT('Fazer eu mesmo'));
        end;
      end;
    jsMute:
      begin
        Result.Accent := clSuiteWarning; Result.Title := Format(PJT('O %s abriu, mas não respondeu ao pedido da %s.'), [J.App, Label_(J.TaskId)]);
        Line(PJT('Pode ser uma versão antiga, que ainda não trabalha sozinha, ou ele está esperando você numa janela.')); Story(4);
        Put(PJT('Tentar de novo')); Put(PJT('Fazer eu mesmo'));
      end;
    jsDone, jsAccepted:
      begin
        if J.Result.Problems <> nil then
        begin
          Result.Accent := clSuiteDanger; Result.Title := Format(PJT('O %s disse que terminou a %s, mas o arquivo não confere.'), [J.App, Label_(J.TaskId)]);
          for S in J.Result.Problems do Line('• ' + S);
        end
        else if Desk.Differs(J) then
        begin
          Result.Accent := clSuiteDanger; Result.Title := Format(PJT('O %s terminou a %s diferente do pedido.'), [J.App, Label_(J.TaskId)]);
          for M in J.Result.Measures do if M.State <> msOk then Line('✗ ' + MeasureLine(M));
          for S in J.Result.Differences do Line('✗ ' + S);
        end
        else
        begin
          Result.Accent := clSuiteSuccess; Result.Title := Format(PJT('O %s terminou a %s.'), [J.App, Label_(J.TaskId)]);
          if J.Auto then
            if FDoc.FindTask(J.TaskId).State = tsDone then Result.Title := Format(PJT('%s pronta: a tarefa fechou sozinha.'), [Label_(J.TaskId)])
            else begin CanSetState(FDoc, J.TaskId, tsDone, S); Result.Title := Format(PJT('%s pronta, mas a tarefa ainda não fecha: %s'), [Label_(J.TaskId), PJTMsg(S)]); end;
          if J.Result.Loose or (J.Result.Measures = nil) then Line(PJT('A tarefa não pede medidas em número: confira a peça.')) else Line(PJT('Todas as medidas da ficha conferem.'));
        end;
        if J.Result.Measures <> nil then
        begin
          Row(PJT('Medida') + #9 + PJT('Pedido') + #9 + PJT('Medido') + #9 + PJT('Situação'));
          for M in J.Result.Measures do Row(M.Name + #9 + M.Asked + #9 + M.Got + #9 + PJT(STATES[M.State]));
        end;
        Pic := Picture(J.Result.Image);
        if Pic <> nil then begin SetLength(Result.Images, 1); Result.Images[0].Picture := Pic; Result.Images[0].Caption := Label_(J.TaskId); end;
        Story(0);
        if Free_ then
          if J.State = jsAccepted then Put(PJT('Pedir ajuste…'))
          else if J.Result.Problems <> nil then Put(PJT('Pedir de novo'))
          else if Desk.Differs(J) then begin Put(PJT('Pedir ajuste…')); Put(PJT('Aceitar assim mesmo…')); end
          else begin Put(PJT('Aceitar')); Put(PJT('Pedir ajuste…')); end;
        Put(Format(PJT('Abrir no %s'), [J.App])); Result.MainButton := Free_ and (J.State = jsDone);
      end;
    else ;
  end;
  if (J.Script <> '') and FileExists(J.Script) then begin Result.Detail := Format(PJT('Peça feita por script: %s'), [ExtractFileName(J.Script)]); Put(PJT('Ver o script')); end;
  if J.State in [jsStopped, jsFell, jsMute] then Result.MainButton := Length(Result.Buttons) > 1;
  if (FStopping = J.TaskId) and (J.State in [jsOpening, jsWorking, jsAsking, jsAnswered]) then
  begin
    Result.Accent := clSuiteWarning; Result.Buttons := nil;
    Result.Text := ''; Result.Link := '';
    if J.Step > 0 then Line(Format(PJT('O %s está no passo %d. O que ele fez até agora fica guardado.'), [J.App, J.Step]))
    else Line(PJT('Ele ainda não começou a desenhar: nada se perde.'));
    Put(PJT('Parar mesmo')); Put(PJT('Deixar continuar'));
  end;
end;

function TPJAgentCards.CardOf(const ATaskId: string): TAIChatItems;
var J: TPJAgentJob; T: TPJTask;
begin
  Result := nil; J := Desk.Find(ATaskId); T := FDoc.FindTask(ATaskId);
  if (J = nil) or (T = nil) then Exit;
  SetLength(Result, 1);
  if (J.State = jsAccepted) and not J.Auto then
  begin
    Result[0] := AIChatItem(cikCard, CARD + ATaskId, ''); Result[0].Accent := clSuiteSuccess; Result[0].Badge := J.App + ', ' + ATaskId;
    Result[0].Title := Format(PJT('%s aceita.'), [Label_(ATaskId)]);
  end
  else Result[0] := JobCard(J);
end;

function TPJAgentCards.Redo(T: TPJTask): Boolean;
var F, Err: string; K: Integer;
begin
  Result := False;
  if (T = nil) or FReadOnly or not Assigned(OnArtifact) then Exit;
  Err := Desk.CannotRedo(T);
  if Err <> '' then begin Say(PJTMsg(Err)); Exit; end;
  { sem arquivo de projeto, OnArtifact pede para salvar }
  F := OnArtifact(T); if F = '' then Exit;
  SameFile;
  K := FSkipped.IndexOf(T.Id); if K >= 0 then FSkipped.Delete(K);
  Result := Desk.Redo(T, F, Err);
  Changed;
  if Result then Say(Format(PJT('Abrindo o %s para fazer a %s.'), [PJKindInfo(T.Kind).ToolName, Label_(T.Id)])) else Say(PJTMsg(Err));
end;

function TPJAgentCards.Cards(AReadOnly: Boolean): TAIChatItems;
var R: TAIChatItems; M: TAIChatItem; I, K, N, Hand: Integer; J: TPJAgentJob; T: TPJTask; Id, Exe, App, Why: string;

  procedure Add(const X: TAIChatItem);
  begin
    SetLength(R, Length(R) + 1); R[High(R)] := X;
  end;

begin
  R := nil; FReadOnly := AReadOnly; Hand := 0;
  if FDoc.Mode <> pmAssisted then Exit(nil);
  { o que foi respondido sozinho, enquanto a tarefa nao fica aceita }
  for I := 0 to Desk.Count - 1 do
  begin
    J := Desk[I];
    if J.State = jsAccepted then Continue;
    for K := 0 to High(J.Notes) do
      with J.Notes[K] do
      begin
        if Reopened then Continue;
        M := AIChatItem(cikCard, NOTE + J.TaskId + '-' + IntToStr(K), '');
        M.Badge := J.App + ', ' + J.TaskId; M.Accent := clNone;
        M.Text := Format(PJT('Perguntou: %s Já estava no projeto (%s): **%s**. Respondi e completei a ficha.'), [Question, Ref, Answer]);
        if Text <> '' then M.Detail := Ref + ': ' + Text;
        if not AReadOnly then M.Link := PJT('Corrigir');
        Add(M);
      end;
  end;
  N := 0; for I := 0 to Desk.Count - 1 do if Desk[I].Busy then Inc(N);
  if (N > 1) and (FStopping = '') then
  begin
    M := AIChatItem(cikCard, CARD + '*', ''); M.Title := PJT('Trabalhando agora'); M.Accent := clSuitePrimary;
    SetLength(M.Rows, 1); M.Rows[0] := PJT('Tarefa') + #9 + PJT('Programa') + #9 + PJT('Passo') + #9 + PJT('O que faz');
    for I := 0 to Desk.Count - 1 do
      if Desk[I].Busy then
      begin
        J := Desk[I]; SetLength(M.Rows, Length(M.Rows) + 1);
        if J.Step > 0 then Id := Format(PJT('%d de %d'), [J.Step, J.Steps]) else Id := PJT('abrindo');
        M.Rows[High(M.Rows)] := Label_(J.TaskId) + #9 + J.App + #9 + Id + #9 + J.Doing;
        if not AReadOnly and (Length(M.Buttons) < 6) then begin SetLength(M.Buttons, Length(M.Buttons) + 1); M.Buttons[High(M.Buttons)] := Format(PJT('Parar a %s'), [J.TaskId]); end;
      end;
    Add(M);
  end;
  for I := 0 to Desk.Count - 1 do
  begin
    J := Desk[I]; T := FDoc.FindTask(J.TaskId);
    if T = nil then Continue;
    if J.State = jsAccepted then
    begin
      if J.Auto and (J = LastClosed) then Add(JobCard(J))
      else if J.Auto then Add(AIChatItem(cikNote, CARD + J.TaskId, '✓ ' + Format(PJT('%s pronta: a tarefa fechou sozinha.'), [Label_(J.TaskId)])))
      else if T.State = tsReview then
        Add(AIChatItem(cikNote, CARD + J.TaskId, '✓ ' + Format(PJT('%s aceita. Falta conferir na peça pronta o que o desenho não mostra.'), [Label_(J.TaskId)])));
      Continue;
    end;
    if (J.State = jsAsking) or (J.Busy and (N > 1) and (FStopping = '')) then Continue;    { o cartao e o da duvida, ou o quadro }
    if FSkipped.IndexOf(J.TaskId) >= 0 then Continue;
    Add(JobCard(J));
  end;
  { a proxima que um programa pode fazer }
  if not AReadOnly then
    for Id in PJSheetOrder(FDoc) do
    begin
      T := FDoc.FindTask(Id);
      if (T.Kind <> tkPart) or (Desk.Find(Id) <> nil) or (FSkipped.IndexOf(Id) >= 0) or (T.State in [tsReview, tsInProgress]) then Continue;
      if not PJNeedsFile(T) then Continue;      { ja desenhada: falta conferir e concluir }
      Why := Desk.CannotStart(T); if (Why <> '') and (Why <> PJT(PJ_SAVE_FIRST)) then Continue;
      App := PJKindInfo(T.Kind).ToolName; Exe := '';
      if Assigned(OnProgram) then Exe := OnProgram(T);
      if Exe = '' then
        M := AIChatItem(cikNote, OFFER + Id, Format(PJT('O %s não está instalado junto do MultiProject. A %s espera por ele.'), [App, Label_(Id)]))
      else if not Knows(Exe) then
      begin
        { um cartao com botao, e nao uma linha: e aqui que a execucao comeca }
        Inc(Hand); if Hand > 1 then Break;
        M := AIChatItem(cikCard, OFFER + Id, Format(PJT('O %s instalado ainda não trabalha sozinho: ele abre com a tarefa, você desenha e salva.'), [App]));
        M.Title := Format(PJT('A %s está liberada para fazer no %s.'), [Label_(Id), App]); M.Accent := clSuitePrimary; M.MainButton := True;
        M.Buttons := [Format(PJT('Abrir no %s'), [App])];
        Add(M);
        Continue;
      end
      else
      begin
        M := AIChatItem(cikCard, OFFER + Id, Format(PJT('Clique em "Pedir ao %s" para começar. Ele abre, a IA desenha a peça pela ficha, e cada passo aparece aqui. Se ele precisar de você, eu aviso. Nada vai para máquina.'), [App]));
        M.Title := Format(PJT('O %s pode fazer a %s.'), [App, Label_(Id)]); M.Accent := clSuitePrimary; M.MainButton := True;
        M.Buttons := [Format(PJT('Pedir ao %s'), [App]), PJT('Fazer eu mesmo')];
      end;
      Add(M);
      Break;
    end;
  Result := R;
end;

{ ---------------- os botoes ---------------- }

procedure TPJAgentCards.Told(Sender: TObject; const AText: string);
var J: TPJAgentJob; Err, Who: string; Ok: Boolean;
begin
  J := Desk.Find(FAdjusting); FAdjusting := '';
  if (J = nil) or (Trim(AText) = '') then Exit;
  if FAdjustKind = akAdjust then Ok := Desk.Again(J, Trim(AText), Err)
  else begin Who := Trim(FDoc.Author); if Who = '' then Who := PJT('Responsável pelo projeto'); Ok := Desk.Accept(J, Who, Trim(AText), Err); end;
  if not Ok then Say(PJTMsg(Err)) else if J.State = jsAccepted then Say(Format(PJT('%s aceita.'), [Label_(J.TaskId)]));
  Changed;
end;

function TPJAgentCards.Press(const AId, ACaption: string): Boolean;
var Id, Err, Who: string; J: TPJAgentJob; T: TPJTask; I: Integer; Ok: Boolean;
begin
  Result := (Pos(CARD, AId) = 1) or (Pos(OFFER, AId) = 1);
  if not Result or FReadOnly then Exit;
  Ok := True; Err := '';
  Id := Copy(AId, Pos('-', AId) + 1, MaxInt); T := FDoc.FindTask(Id); J := Desk.Find(Id);
  if Id = '*' then
  begin
    for I := 0 to Desk.Count - 1 do if ACaption = Format(PJT('Parar a %s'), [Desk[I].TaskId]) then FStopping := Desk[I].TaskId;
    if Assigned(OnProgress) then OnProgress(Self);
    Exit;
  end;
  if T = nil then Exit;
  if ACaption = PJT('Fazer eu mesmo') then
  begin
    if J <> nil then Desk.Stop(J, PJT('Você assumiu a tarefa.'), Err);
    FSkipped.Add(Id);
    if Assigned(OnOpenTool) then OnOpenTool(Self, Id);
  end
  else if (Pos(OFFER, AId) = 1) and (ACaption = Format(PJT('Abrir no %s'), [PJKindInfo(T.Kind).ToolName])) then
  begin
    if Assigned(OnOpenTool) then OnOpenTool(Self, Id);
    Exit;
  end
  else if Pos(OFFER, AId) = 1 then
  begin
    if not Assigned(OnArtifact) then Exit;
    { sem arquivo de projeto, OnArtifact pede para salvar }
    Who := OnArtifact(T); if Who = '' then Exit;
    SameFile;
    Ok := Desk.Start(T, Who, Err);
    if Ok then Say(Format(PJT('Abrindo o %s para fazer a %s.'), [PJKindInfo(T.Kind).ToolName, Label_(Id)]));
  end
  else if J = nil then Exit
  else if (J.State = jsAsking) and (FStopping <> Id) and (ACaption <> PJT('Parar')) then
  begin
    Who := ACaption;
    if ACaption = PJT('Responder…') then begin Who := ''; if not InputQuery(J.App + ', ' + Id, J.Question.Text, Who) then Exit; end;
    Ok := Desk.Reply(J, Who, Err);
  end
  else if ACaption = PJT('Parar') then begin FStopping := Id; if Assigned(OnProgress) then OnProgress(Self); Exit; end
  else if ACaption = PJT('Ver o script') then begin ShowScriptFile(J.Script); Exit; end
  else if ACaption = PJT('Deixar continuar') then begin FStopping := ''; if Assigned(OnProgress) then OnProgress(Self); Exit; end
  else if ACaption = PJT('Parar mesmo') then begin FStopping := ''; Ok := Desk.Stop(J, PJT('Parado por você.'), Err); end
  else if ACaption = PJT('Continuar') then Ok := Desk.Resume(J, Err)
  else if ACaption = PJT('Tentar de novo') then Ok := Desk.Resume(J, Err)
  else if (ACaption = PJT('Recomeçar')) or (ACaption = PJT('Pedir de novo')) then Ok := Desk.Again(J, '', Err)
  else if ACaption = PJT('Aceitar') then
  begin
    Who := Trim(FDoc.Author); if Who = '' then Who := PJT('Responsável pelo projeto');
    Ok := Desk.Accept(J, Who, '', Err);
    if Ok then Say(Format(PJT('%s aceita.'), [Label_(Id)]));
  end
  else if (ACaption = PJT('Pedir ajuste…')) or (ACaption = PJT('Aceitar assim mesmo…')) then
  begin
    if ACaption = PJT('Pedir ajuste…') then begin FAdjustKind := akAdjust; Who := PJT('O que ele deve mudar? A ficha continua valendo.'); end
    else begin FAdjustKind := akAccept; Who := PJT('Por que aceita diferente do pedido? O motivo fica no projeto.'); end;
    FAdjusting := Id;
    if FDoc.Mode <> pmAssisted then
    begin
      { sem conversa na tela: a pergunta abre numa janela }
      Err := ''; if InputQuery(J.App + ', ' + Id, Who, Err) then Told(Self, Err) else FAdjusting := '';
    end
    else if Assigned(OnAsk) then OnAsk(Who, '', @Told);
    Exit;
  end
  else if Assigned(OnOpenTool) then begin OnOpenTool(Self, Id); Exit; end;
  Changed;
  if Ok then SayStates else Say(PJTMsg(Err));
end;

function TPJAgentCards.PressLink(const AId: string): Boolean;
var S, Err: string; I: Integer; J: TPJAgentJob;
begin
  Result := (Pos(NOTE, AId) = 1) or (Pos(OFFER, AId) = 1) or (Pos(CARD, AId) = 1);
  if Result and (Pos(CARD, AId) = 1) then
  begin
    S := Copy(AId, Length(CARD) + 1, MaxInt); I := FOpenLogs.IndexOf(S);
    if I >= 0 then FOpenLogs.Delete(I) else FOpenLogs.Add(S);
    if Assigned(OnProgress) then OnProgress(Self);
    Exit;
  end;
  if not Result or FReadOnly then Exit;
  if Pos(OFFER, AId) = 1 then begin if Assigned(OnOpenTool) then OnOpenTool(Self, Copy(AId, Length(OFFER) + 1, MaxInt)); Exit; end;
  S := Copy(AId, Length(NOTE) + 1, MaxInt); I := LastDelimiter('-', S);
  J := Desk.Find(Copy(S, 1, I - 1));
  if J = nil then Exit;
  if not Desk.Reopen(J, StrToIntDef(Copy(S, I + 1, MaxInt), -1), Err) then Say(PJTMsg(Err));
  Changed;
end;

end.
