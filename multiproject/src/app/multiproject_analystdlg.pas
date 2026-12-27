unit multiproject_analystdlg;

{ MultiProject - conversa com o analista (modo assistido).
  A tela so mostra e pede: quem chama a IA, guarda a conversa e muda o projeto
  sao os eventos, ligados pela janela principal. Se a IA falhar, o texto
  digitado continua no campo. Ctrl+Enter envia. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, multiproject_analyst, multiproject_dpi, multiproject_lang, multiproject_ask;

type
  { resposta pronta, para teste }
  TPJAnalystSend = function(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean of object;
  { comeca o envio; a resposta volta em Answered }
  TPJAnalystAsk = procedure(const AText: string) of object;
  { devolve o que dizer na linha de aviso }
  TPJAnalystAct = function(const AReply: TPJAnalystReply): string of object;
  TPJAnalystHistory = function: string of object;

  TPJAnalystDialog = class(TForm)
  private
    FReply: TPJAnalystReply;
    FPending: string;              // mensagem enviada, sem resposta ainda
    function AddLabel(const ACaption: string; X, Y, W: Integer): TLabel;
    function AddMemo(X, Y, W, H: Integer; AReadOnly: Boolean): TMemo;
    function AddButton(const ACaption: string; X, Y, W: Integer; AIcon: TSuiteIconKind; AClick: TNotifyEvent): TSuiteButton;
    procedure CloseClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ShowState(const ANote: string; AError: Boolean);
  public
    Transcript, Input, Proposal: TMemo;
    SendButton, ObjectiveButton, DoubtsButton, CloseButton: TSuiteButton;
    NoteLabel: TLabel;
    AskPanel: TPJAskPanel;
    OnSend: TPJAnalystAsk;
    OnUseObjective, OnAddDoubts: TPJAnalystAct;
    OnHistory: TPJAnalystHistory;
    constructor CreateFor(AOwner: TComponent);
    procedure Start;
    procedure SendClick(Sender: TObject);
    { a mensagem fica na conversa; em falha ou cancelamento volta ao campo }
    procedure Answered(AOk: Boolean; const AReply: TPJAnalystReply; const AReason: string);
    procedure Dropped(Sender: TObject);
    procedure ObjectiveClick(Sender: TObject);
    procedure DoubtsClick(Sender: TObject);
  end;

implementation

const
  WELCOME = 'Conte o que você quer construir, para que serve e o que não pode faltar. ' +
    'Eu pergunto o resto e proponho o texto do objetivo; nada entra no projeto sem o seu clique.';

function TPJAnalystDialog.AddLabel(const ACaption: string; X, Y, W: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(X, Y, W, 20);
  Result.Font.Color := clSuiteText;
  Result.Caption := ACaption;
end;

function TPJAnalystDialog.AddMemo(X, Y, W, H: Integer; AReadOnly: Boolean): TMemo;
begin
  Result := TMemo.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(X, Y, W, H);
  Result.ReadOnly := AReadOnly;
  Result.ScrollBars := ssAutoVertical;
end;

function TPJAnalystDialog.AddButton(const ACaption: string; X, Y, W: Integer; AIcon: TSuiteIconKind;
  AClick: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(X, Y, W, 34);
  Result.Caption := ACaption;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AClick;
end;

constructor TPJAnalystDialog.CreateFor(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Conversa com o analista');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  ClientWidth := 900;
  ClientHeight := 624;
  AddLabel(PJT('Conversa'), 20, 14, 520);
  Transcript := AddMemo(20, 36, 540, 374, True);
  AddLabel(PJT('Sua mensagem (Ctrl+Enter envia)'), 20, 420, 520);
  Input := AddMemo(20, 442, 540, 84, False);
  AddLabel(PJT('O que o analista propõe'), 580, 14, 300);
  Proposal := AddMemo(580, 36, 300, 374, True);
  ObjectiveButton := AddButton(PJT('Usar no objetivo'), 580, 442, 300, sikSave, @ObjectiveClick);
  DoubtsButton := AddButton(PJT('Registrar as dúvidas'), 580, 484, 300, sikNew, @DoubtsClick);
  NoteLabel := AddLabel('', 20, 534, 520);
  NoteLabel.Height := 52;
  AskPanel := TPJAskPanel.Create(Self);
  AskPanel.Parent := Self; AskPanel.Color := Color;
  AskPanel.SetBounds(20, 530, 540, 84);
  SendButton := AddButton(PJT('Enviar'), 596, 572, 134, sikWand, @SendClick);
  SendButton.SetLook(sbsSolid, clSuitePrimary, sikWand);
  CloseButton := AddButton(PJT('Fechar'), 740, 572, 140, sikSave, @CloseClick);
  CloseButton.ClearIcon;
  PJFitDpi(Self);
  ActiveControl := Input;
end;

procedure TPJAnalystDialog.Start;
begin
  ShowState('', False);
end;

procedure TPJAnalystDialog.ShowState(const ANote: string; AError: Boolean);
var S: string;
begin
  S := '';
  if Assigned(OnHistory) then S := OnHistory();
  if S = '' then S := PJT('Analista') + ': ' + PJT(WELCOME);
  if FPending <> '' then S := S + LineEnding + LineEnding + PJT('Você') + ': ' + FPending;
  Transcript.Text := S;
  Transcript.SelStart := Length(Transcript.Text);   { mostra o fim da conversa }
  Proposal.Text := PJAnalystProposalText(FReply);
  ObjectiveButton.Enabled := FReply.HasObjective;
  DoubtsButton.Enabled := Length(FReply.Doubts) > 0;
  NoteLabel.Caption := ANote;
  if ANote <> '' then AskPanel.Clear;
  if AError then NoteLabel.Font.Color := clSuiteDanger else NoteLabel.Font.Color := clSuiteText;
end;

procedure TPJAnalystDialog.SendClick(Sender: TObject);
begin
  if not SendButton.Enabled then Exit;
  if Trim(Input.Text) = '' then begin ShowState(PJT('Escreva a mensagem.'), True); Exit; end;
  if not Assigned(OnSend) then Exit;
  FPending := Trim(Input.Text);
  Input.Clear;
  SendButton.Enabled := False;
  SendButton.Hint := PJT('Aguardando a resposta'); SendButton.ShowHint := True;
  ShowState('', False);
  OnSend(FPending);
end;

procedure TPJAnalystDialog.Answered(AOk: Boolean; const AReply: TPJAnalystReply; const AReason: string);
begin
  if AOk then begin FReply := AReply; FPending := ''; end;
  Dropped(nil);
  ShowState(AReason, not AOk);
end;

procedure TPJAnalystDialog.Dropped(Sender: TObject);
begin
  { quem ja escreveu a proxima mensagem nao perde nenhuma das duas }
  if FPending <> '' then
    if Trim(Input.Text) = '' then Input.Text := FPending else Input.Text := FPending + LineEnding + Input.Text;
  FPending := '';
  SendButton.Enabled := True; SendButton.ShowHint := False;
  Input.SelStart := Length(Input.Text);
  if Sender <> nil then ShowState('', False);
end;

procedure TPJAnalystDialog.ObjectiveClick(Sender: TObject);
var S: string;
begin
  if not Assigned(OnUseObjective) then Exit;
  S := OnUseObjective(FReply);
  FReply.HasObjective := False;
  ShowState(S, False);
end;

procedure TPJAnalystDialog.DoubtsClick(Sender: TObject);
var S: string;
begin
  if not Assigned(OnAddDoubts) then Exit;
  S := OnAddDoubts(FReply);
  FReply.Doubts := nil;
  ShowState(S, False);
end;

procedure TPJAnalystDialog.CloseClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJAnalystDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (ssCtrl in Shift) then
  begin
    Key := 0;
    SendClick(nil);
  end
  else if (Key = VK_ESCAPE) and (Trim(Input.Text) = '') then
  begin
    { com texto digitado o Esc nao fecha, para nao perder a mensagem }
    Key := 0;
    ModalResult := mrCancel;
  end;
end;

end.
