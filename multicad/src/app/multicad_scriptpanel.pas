unit multicad_scriptpanel;

{ MultiCAD - o painel de baixo: o que a peca deve ser, o script e o registro do
  que esta acontecendo. Em cima dele, a faixa com o proximo passo e os botoes
  (multicad_agentbar). O trabalho esta em multicad_agentplan.

  Com tarefa do MultiProject ele ja abre pronto para comecar. Sem tarefa, abre
  pelo menu Script, e a pessoa escreve o que quer. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Graphics, Controls, ExtCtrls, StdCtrls, Forms, multisuite_controls, multicad_agentplan, multicad_agentbar, multicad_main;

type
  TCadScriptPanel = class(TPanel)
  private
    FMain: TMainForm;
    FBar: TCadAgentBar;
    FCols: array[0..2] of TPanel;
    FTitles: array[0..2] of TLabel;
    FRun, FEdit: TSuiteButton;
    FSplit: TSplitter;
    FTask: Boolean;
    FTaskFile, FBase: string;   { a tarefa, e o texto que foi posto na descricao }
    FTaskAge: LongInt;
    FFile: string;
    FTimer: TTimer;
    procedure Look(Sender: TObject);
    procedure Prefill;
    procedure Put(const AText: string);
    function OfThePart(out AScript: string): string;
    procedure Resized(Sender: TObject);
    procedure Titles(Sender: TObject);
    procedure Log(const AText: string; ABad: Boolean);
    procedure NewScript(Sender: TObject);
    procedure RunClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure HideClick(Sender: TObject);
    function Wish: string;
  public
    Ask, Script, LogBox: TMemo;
    constructor CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI = nil);
    { menu Script e janela Modelar por IA }
    procedure Open(const AText: string);
    property Bar: TCadAgentBar read FBar;
    property RunButton: TSuiteButton read FRun;
  end;

function StartCadScriptPanel(AMain: TMainForm; const ATaskFile: string): TCadScriptPanel;

implementation

uses multicad_types, multicad_mesh, multicad_document, multicad_sketch, multicad_refgeom, multicad_agentops, fpjson, jsonparser, multisuite_i18n, multicad_i18n, multicad_log, multicad_script_ui, multicad_text3ddlg;

{ a tarefa, uma informacao por linha. Os caminhos dos arquivos sao so para a pessoa }
function TaskLines(const AFile: string; AFiles: Boolean = True): string;
var L: TStringList; J: TJSONData; O, S: TJSONObject; R: string;

  function List(AFrom: TJSONObject; const AKey: string): TJSONArray;
  var D: TJSONData;
  begin D := AFrom.Find(AKey); if D is TJSONArray then Result := TJSONArray(D) else Result := nil; end;

  procedure Add(const T: string);
  begin if Trim(T) <> '' then R := R + Trim(T) + LineEnding; end;

  procedure Each(A: TJSONArray; AKind: Integer);
  var K: Integer; X: TJSONObject;
  begin
    if A = nil then Exit;
    for K := 0 to A.Count - 1 do
      if A.Items[K] is TJSONObject then
      begin
        X := A.Objects[K];
        case AKind of
          0: Add(X.Get('key', '') + ': ' + X.Get('value', '') + ' ' + X.Get('unit', ''));
          1: Add(CadTr('Aceite') + ': ' + X.Get('text', ''));
          2: Add(X.Get('role', '') + ' ' + X.Get('source_task', '') + ': ' + X.Get('path', ''));
        end;
      end
      else if A.Items[K].JSONType = jtString then Add(A.Strings[K]);
  end;

begin
  Result := ''; R := ''; L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(AFile); J := GetJSON(L.Text);
      if not (J is TJSONObject) then Exit;
      O := TJSONObject(J);
      Add(O.Get('task', '') + ' - ' + O.Get('name', '')); Add(O.Get('short', '')); Add(O.Get('long', ''));
      if O.Find('tech_spec') is TJSONObject then
      begin S := O.Objects['tech_spec']; Add(S.Get('text', '')); Each(List(S, 'items'), 0); end;
      Each(List(O, 'func_spec'), 1); Add(O.Get('notes', ''));
      if AFiles then if List(O, 'references') <> nil then Each(List(O, 'references'), 2) else Each(List(O, 'inputs'), 2);
      Result := R;
    except on E: Exception do begin CadLogException('ler a tarefa ' + AFile, E); Result := CadTr('Não foi possível ler a tarefa:') + ' ' + E.Message; end; end;
  finally J.Free; L.Free; end;
end;

function StartCadScriptPanel(AMain: TMainForm; const ATaskFile: string): TCadScriptPanel;
var Part, Task: string;
begin
  Task := ATaskFile; if (Task <> '') and not FileExists(Task) then begin CadLog('SCRIPT.PANEL', 'tarefa sem arquivo: ' + Task); Task := ''; end;
  Part := ''; if (Task <> '') and SameText(ExtractFileExt(AMain.Document.FileName), '.mcad') then Part := AMain.Document.FileName;
  Result := TCadScriptPanel.CreateFor(AMain, Part, Task);
end;

constructor TCadScriptPanel.CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI);
var I: Integer; Head: TPanel;

  function Memo(AParent: TPanel; const AName: string; ARead: Boolean): TMemo;
  begin
    Result := TMemo.Create(Self); Result.Name := AName; Result.Parent := AParent; Result.Align := alClient; Result.Lines.Clear;
    Result.ScrollBars := ssAutoVertical; Result.ReadOnly := ARead; Result.BorderSpacing.Around := 2;
  end;

  function Small(AClick: TNotifyEvent; AParent: TPanel): TSuiteButton;
  begin
    Result := TSuiteButton.Create(Self); Result.Parent := AParent; Result.Align := alRight; Result.BackColor := clSuiteCard;
    Result.BorderSpacing.Around := 2; Result.SetLook(sbsSoft, clSuitePrimary); Result.OnClick := AClick;
  end;

begin
  inherited Create(AMain);
  Name := 'ScriptPanel'; Caption := '';
  FMain := AMain; FTask := ATaskFile <> ''; Visible := False; Parent := AMain; Align := alBottom; Height := 264;
  BevelOuter := bvNone; Color := clSuiteCard;
  FSplit := TSplitter.Create(Self); FSplit.Parent := AMain; FSplit.Align := alBottom; FSplit.Visible := False;
  for I := 0 to 2 do
  begin
    FCols[I] := TPanel.Create(Self); FCols[I].Parent := Self; FCols[I].BevelOuter := bvNone; FCols[I].Caption := ''; FCols[I].Color := clSuiteCard;
    if I = 2 then FCols[I].Align := alClient else FCols[I].Align := alLeft; FCols[I].Left := I * 400;
    Head := TPanel.Create(Self); Head.Parent := FCols[I]; Head.Align := alTop; Head.Height := 28; Head.BevelOuter := bvNone; Head.Caption := ''; Head.Color := clSuiteCard;
    FTitles[I] := TLabel.Create(Self); FTitles[I].Parent := Head; FTitles[I].SetBounds(8, 7, 300, 18); FTitles[I].Font.Color := clSuiteMuted; FTitles[I].ShowAccelChar := False;
    if I = 1 then begin FEdit := Small(@EditClick, Head); FRun := Small(@RunClick, Head); end;
  end;
  Ask := Memo(FCols[0], 'ScriptAsk', False); Script := Memo(FCols[1], 'ScriptText', False); LogBox := Memo(FCols[2], 'ScriptLog', True);
  Script.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'Monospace'{$ENDIF}; Script.WordWrap := False; Script.ScrollBars := ssAutoBoth; Script.HideSelection := False;
  FTaskFile := ATaskFile; if FTask then begin FTaskAge := FileAge(ATaskFile); Put(TaskLines(ATaskFile)); end;
  FBar := TCadAgentBar.CreateFor(AMain, AArtifact, ATaskFile, AAsk, Self);
  FBar.OnLog := @Log; FBar.OnScript := @NewScript; FBar.OnState := @Titles; FBar.OnWish := @Wish;
  if not FTask then FBar.OnHide := @HideClick;
  OnResize := @Resized;
  Titles(nil); Resized(nil);
  if FTask then
  begin
    Log('MultiCAD ' + FormatDateTime('dd/mm/yyyy hh:nn', FileDateToDateTime(FileAge(ParamStr(0)))) + ', ' + ParamStr(0), False);
    Log(Format(CadTr('Tarefa %s aberta.'), [FBar.Agent.TaskId]), False);
    if FBar.Agent.State = casOffer then Log(CadTr('Para começar, clique em Gerar script e executar.'), False);
    if (FBar.Agent.ScriptFile <> '') and FileExists(FBar.Agent.ScriptFile) then
    begin Script.Lines.LoadFromFile(FBar.Agent.ScriptFile); Log(Format(CadTr('Script desta tarefa: %s'), [FBar.Agent.ScriptFile]), False); end;
    Open('');
  end;
  FFile := FMain.Document.FileName;
  FTimer := TTimer.Create(Self); FTimer.Interval := 500; FTimer.OnTimer := @Look;
  CadScriptAIOpen := @Open; CadMeshToScript := @Open;
end;

procedure TCadScriptPanel.Open(const AText: string);
begin
  if FTask then begin if Trim(Ask.Text) = '' then Put(FBase); end
  else if Trim(AText) <> '' then Ask.Text := Trim(AText)
  else Prefill;
  Visible := True; FSplit.Visible := True; FSplit.Top := Top - 1; FBar.Refresh_;
  FMain.EmptyHint := CadTr('Peça vazia: use Gerar script e executar'); FMain.UpdatePartStatus;
  if ((AText <> '') or not FTask) and Ask.CanFocus then Ask.SetFocus;
end;

procedure TCadScriptPanel.Put(const AText: string);
begin
  Ask.Text := Trim(AText); FBase := Trim(Ask.Text);
end;

{ o que ja se sabe da peca aberta sem tarefa: a ficha ao lado dela, o pedido
  guardado no script, ou o que ela tem hoje }
function TCadScriptPanel.OfThePart(out AScript: string): string;
var D: TCadDocument; F, S: string; L: TStringList; I, K, T: Integer; B: TCadBox3; Mesh: TCadMesh; Z: TCadVec3;
begin
  Result := ''; AScript := ''; D := FMain.Document; F := D.FileName;
  if F <> '' then
  begin
    if FileExists(ChangeFileExt(F, '.mcscript')) then
    begin
      L := TStringList.Create;
      try try L.LoadFromFile(ChangeFileExt(F, '.mcscript')); AScript := L.Text; except on E: Exception do CadLogException('ler o script de ' + F, E); end;
      finally L.Free; end;
    end;
    if FileExists(F + '.task.json') then begin Result := TaskLines(F + '.task.json', False); if Result <> '' then Exit; end;
    Result := CadScriptWish(AScript); if Result <> '' then Exit;
  end;
  if FMain.Rebuilder.BodyCount = 0 then Exit;
  B := BoxEmpty;
  for I := 0 to FMain.Rebuilder.BodyCount - 1 do
  begin Mesh := FMain.Rebuilder.Body(I).Mesh; for T := 0 to Mesh.VertCount - 1 do BoxAdd(B, Mesh.Verts[T]); end;
  if B.Empty then Exit;
  Z := BoxSize(B); S := ''; K := 0;
  for I := 0 to D.Count - 1 do
    if (I > 3) and not (D.Feature(I) is TCadSketch) and not (D.Feature(I) is TCadPlane) and not (D.Feature(I) is TCadAxis) and (K < 40) then begin Inc(K); if S <> '' then S := S + ', '; S := S + D.Feature(I).Name; end;
  Result := Format(CadTr('Peça: %s'), [D.Name]) + LineEnding + Format(CadTr('Material: %s'), [D.Material]) + LineEnding +
    Format(CadTr('Tamanho da peça: %s x %s x %s mm (largura, fundo, altura).'), [CadPlanNumber(Round(Z.X * 10) / 10), CadPlanNumber(Round(Z.Z * 10) / 10), CadPlanNumber(Round(Z.Y * 10) / 10)]);
  if S <> '' then Result := Result + LineEnding + Format(CadTr('Operações: %s'), [S]);
end;

{ o que a pessoa escreveu nao e trocado }
procedure TCadScriptPanel.Prefill;
var S, P: string;
begin
  if FTask or (Trim(Ask.Text) <> FBase) then Exit;
  S := OfThePart(P); Put(S);
  if (Trim(Script.Text) = '') and (P <> '') then Script.Text := P;
end;

procedure TCadScriptPanel.Look(Sender: TObject);
var A: LongInt;
begin
  if (FBar.Agent = nil) or FBar.Agent.Working then Exit;
  if FTask then
  begin
    { o MultiProject regrava a tarefa quando a ficha muda }
    A := FileAge(FTaskFile);
    if (A <> -1) and (A <> FTaskAge) then begin FTaskAge := A; if Trim(Ask.Text) = FBase then Put(TaskLines(FTaskFile)) else FBase := Trim(TaskLines(FTaskFile)); end;
  end
  else if FMain.Document.FileName <> FFile then begin FFile := FMain.Document.FileName; if Visible then Prefill; end;
end;

procedure TCadScriptPanel.HideClick(Sender: TObject);
begin
  Visible := False; FSplit.Visible := False; FMain.EmptyHint := ''; FMain.UpdatePartStatus;
end;

function TCadScriptPanel.Wish: string;
var Was, Now_: TStringList; S: string;
begin
  { com tarefa vale a ficha, e mais o que a pessoa mudou no texto dela }
  if FTask then
  begin
    Result := ''; Was := TStringList.Create; Now_ := TStringList.Create;
    try
      Was.Text := FBase; Now_.Text := Ask.Text;
      for S in Now_ do if (Trim(S) <> '') and (Was.IndexOf(S) < 0) then Result := Result + Trim(S) + LineEnding;
      if Trim(Ask.Text) <> '' then
        for S in Was do if (Trim(S) <> '') and (Now_.IndexOf(S) < 0) then Result := Result + 'Não vale mais: ' + Trim(S) + LineEnding;
    finally Was.Free; Now_.Free; end;
    Exit(Trim(Result));
  end;
  { usado: agora e o pedido desta peca, e outra peca aberta traz o dela }
  Result := Trim(Ask.Text); FBase := Result;
  if Result = '' then
  begin
    Log(CadTr('Escreva à esquerda o que a peça deve ser, com as medidas.'), True);
    if Ask.CanFocus then Ask.SetFocus;
  end;
end;

procedure TCadScriptPanel.Resized(Sender: TObject);
begin
  FCols[0].Width := ClientWidth * 32 div 100; FCols[1].Width := ClientWidth * 34 div 100;
end;

procedure TCadScriptPanel.Titles(Sender: TObject);

  procedure Fit(B: TSuiteButton; const S: string);
  begin
    if B.Caption <> CadTr(S) then
    begin B.Caption := CadTr(S); Canvas.Font := B.Font; Canvas.Font.Style := [fsBold]; B.Width := Canvas.TextWidth(B.Caption) + 40; end;
  end;

begin
  { a pessoa abriu outra peca: a tarefa ficou para tras }
  if FTask and (FBar.Agent <> nil) and (FBar.Agent.TaskId = '') then
  begin FTask := False; Put(''); FFile := #0; FBar.OnHide := @HideClick; FBar.Refresh_; end;
  if FTask then FTitles[0].Caption := CadTr('O que a tarefa pede (pode mudar)') else FTitles[0].Caption := CadTr('O que você quer, com as medidas');
  FTitles[1].Caption := CadTr('Script em Pascal'); FTitles[2].Caption := CadTr('O que está acontecendo');
  Fit(FRun, 'Executar este script'); Fit(FEdit, 'Abrir no MNote2');
  FRun.Enabled := (FBar.Agent <> nil) and not FBar.Agent.Working; FEdit.Enabled := FRun.Enabled;
  Script.ReadOnly := not FRun.Enabled; Ask.ReadOnly := not FRun.Enabled;
end;

procedure TCadScriptPanel.Log(const AText: string; ABad: Boolean);
var S: string; I, P, N: Integer;
begin
  S := AText; if ABad then S := CadTr('ERRO') + ': ' + S;
  { um erro pode vir em varias linhas }
  S := StringReplace(StringReplace(S, #13, '', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
  if LogBox.Lines.Count > 2000 then LogBox.Lines.Clear;
  LogBox.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + S);
  LogBox.CaretPos := Point(0, LogBox.Lines.Count - 1);
  LogBox.VertScrollBar.Position := LogBox.VertScrollBar.Range;
  CadLog('SCRIPT.LOG', S);
  N := 0; if FBar <> nil then if FBar.Agent <> nil then N := FBar.Agent.RunningLine;
  if (N > 0) and (N <= Script.Lines.Count) then
  begin
    P := 0; for I := 0 to N - 2 do Inc(P, Length(UTF8Decode(Script.Lines[I])) + Length(LineEnding));
    Script.SelStart := P; Script.SelLength := Length(UTF8Decode(Script.Lines[N - 1]));
  end;
  { o programa roda sem devolver a vez a janela }
  if N > 0 then begin LogBox.Update; Script.Update; end;
end;

procedure TCadScriptPanel.NewScript(Sender: TObject);
begin
  if FBar.Agent <> nil then Script.Text := AdjustLineBreaks(FBar.Agent.Plan.Script) else Script.Clear;
end;

procedure TCadScriptPanel.RunClick(Sender: TObject);
begin
  if Trim(Script.Text) = '' then begin Log(CadTr('Ainda não há script para executar.'), True); Exit; end;
  if (FBar.Agent = nil) or FBar.Agent.Working then Exit;
  if FMain.Editing then begin Log(CadTr('Termine o esboço ou a operação aberta antes de executar.'), True); Exit; end;
  if not FTask then FBar.Agent.Describe(Ask.Text);
  FBar.Agent.RunHere(Script.Text);
end;

procedure TCadScriptPanel.EditClick(Sender: TObject);
var F: string;
begin
  if Trim(Script.Text) = '' then begin Log(CadTr('Ainda não há script para executar.'), True); Exit; end;
  F := ''; if FBar.Agent <> nil then F := FBar.Agent.ScriptFile;
  CadEditScript(Script.Text, F);
end;

end.
