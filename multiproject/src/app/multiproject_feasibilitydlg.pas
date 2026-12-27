unit multiproject_feasibilitydlg;

{ MultiProject - tela da checagem de viabilidade (etapa 1, modo assistido).
  Mostra o que sera avaliado, os pareceres anteriores e o parecer novo, que pode
  ser escrito pela pessoa ou rascunhado pela IA (OnAskAI). A IA nao marca quem
  aceitou o escopo: esse campo e sempre da pessoa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, aifeasibilitylog, multiproject_types, multiproject_feasibility, multiproject_dpi, multiproject_lang, multiproject_ask;

type
  { comeca o pedido; o rascunho volta em Drafted }
  TPJAskFeasibility = procedure of object;

  TPJFeasibilityDialog = class(TForm)
  private
    FY: Integer;
    FDraft: TPJFeasibilityDraft;
    FModel, FAsked: string;
    function Typed: string;
    procedure UseDraft(Sender: TObject);
    function AddLabel(const ACaption: string): TLabel;
    function AddMemo(const ACaption: string; AHeight: Integer): TMemo;
    function AddEdit(const ACaption: string): TEdit;
    procedure VerdictChange(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    Verdict: TComboBox;
    Reasons, Limits, Alternatives, QuestionsMemo: TMemo;
    References, AssessedBy, AcceptedBy: TEdit;
    ErrorLabel: TLabel;
    AIButton, SaveButton, CancelButton: TSuiteButton;
    AskPanel: TPJAskPanel;
    OnAskAI: TPJAskFeasibility;
    constructor CreateFor(AOwner: TComponent; const AScope, AHistory: string);
    procedure AIClick(Sender: TObject);
    procedure Drafted(AOk: Boolean; const ADraft: TPJFeasibilityDraft; const AModel: string);
    function Opinion: TAIFeasibilityOpinion;
    { uma pergunta por linha; so valem no parecer indeterminado }
    function Questions: TPJStrings;
  end;

implementation

function TPJFeasibilityDialog.AddLabel(const ACaption: string): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(20, FY, 660, 18);
  Result.Font.Color := clSuiteText;
  Result.Caption := ACaption;
  Inc(FY, 20);
end;

function TPJFeasibilityDialog.AddMemo(const ACaption: string; AHeight: Integer): TMemo;
begin
  AddLabel(ACaption);
  Result := TMemo.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(20, FY, 660, AHeight);
  Result.ScrollBars := ssAutoVertical;
  Inc(FY, AHeight + 6);
end;

function TPJFeasibilityDialog.AddEdit(const ACaption: string): TEdit;
begin
  AddLabel(ACaption);
  Result := TEdit.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(20, FY, 660, 26);
  Inc(FY, 32);
end;

constructor TPJFeasibilityDialog.CreateFor(AOwner: TComponent; const AScope, AHistory: string);
var M: TMemo; V: TAIFeasibility; S: string;
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Checagem de viabilidade');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  FY := 12;
  S := AScope;
  if AHistory <> '' then S := S + LineEnding + LineEnding + PJT('PARECERES ANTERIORES') + LineEnding + AHistory;
  M := AddMemo(PJT('O que será avaliado (objetivo da etapa 1)'), 60);
  M.Text := S;
  M.ReadOnly := True;
  AddLabel(PJT('Parecer'));
  Verdict := TComboBox.Create(Self);
  Verdict.Parent := Self;
  Verdict.Style := csDropDownList;
  Verdict.SetBounds(20, FY, 300, 28);
  for V := Low(V) to High(V) do Verdict.Items.Add(FeasibilityCaption(V));
  Verdict.ItemIndex := -1;
  Verdict.OnChange := @VerdictChange;
  AIButton := TSuiteButton.Create(Self);
  AIButton.Parent := Self;
  AIButton.SetBounds(440, FY - 4, 240, 34);
  AIButton.Caption := PJT('Rascunho com IA');
  AIButton.SetLook(sbsSoft, clSuitePrimary, sikWand);
  AIButton.OnClick := @AIClick;
  Inc(FY, 38);
  Reasons := AddMemo(PJT('Razões'), 52);
  Limits := AddMemo(PJT('Limites e condições (opcional)'), 40);
  Alternatives := AddMemo(PJT('Alternativas (obrigatório se inviável)'), 40);
  QuestionsMemo := AddMemo(PJT('O que falta saber, uma pergunta por linha (se indeterminado)'), 40);
  References := AddEdit(PJT('Referências usadas (opcional)'));
  AssessedBy := AddEdit(PJT('Quem avaliou'));
  AcceptedBy := AddEdit(PJT('Quem aceita este escopo (só se viável)'));
  ErrorLabel := AddLabel('');
  ErrorLabel.SetBounds(400, ErrorLabel.Top, 280, 40); ErrorLabel.WordWrap := True;
  ErrorLabel.Font.Color := clSuiteDanger;
  Inc(FY, 4);
  AskPanel := TPJAskPanel.Create(Self);
  AskPanel.Parent := Self; AskPanel.Color := Color;
  AskPanel.SetBounds(20, FY - 20, 370, 100);
  Inc(FY, 46);
  CancelButton := TSuiteButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(400, FY, 135, 34);
  CancelButton.Caption := PJT('Cancelar');
  CancelButton.OnClick := @CancelClick;
  SaveButton := TSuiteButton.Create(Self);
  SaveButton.Parent := Self;
  SaveButton.SetBounds(545, FY, 135, 34);
  SaveButton.Caption := PJT('Gravar');
  SaveButton.SetLook(sbsSolid, clSuitePrimary, sikSave);
  SaveButton.OnClick := @SaveClick;
  ClientWidth := 700;
  ClientHeight := FY + 46;
  PJFitDpi(Self);
  VerdictChange(nil);
end;

procedure TPJFeasibilityDialog.VerdictChange(Sender: TObject);
begin
  AcceptedBy.Enabled := Verdict.ItemIndex = Ord(afvViable);
  QuestionsMemo.Enabled := Verdict.ItemIndex = Ord(afvUndetermined);
end;

procedure TPJFeasibilityDialog.AIClick(Sender: TObject);
begin
  ErrorLabel.Caption := '';
  FAsked := Typed;
  if Assigned(OnAskAI) then OnAskAI();
end;

function TPJFeasibilityDialog.Typed: string;
begin
  Result := IntToStr(Verdict.ItemIndex) + Reasons.Text + '|' + Limits.Text + '|' + Alternatives.Text + '|' + QuestionsMemo.Text + '|' + AssessedBy.Text;
end;

procedure TPJFeasibilityDialog.Drafted(AOk: Boolean; const ADraft: TPJFeasibilityDraft; const AModel: string);
begin
  if not AOk then Exit;
  FDraft := ADraft; FModel := AModel;
  { quem escreveu durante a espera decide se troca pelo rascunho }
  if Typed = FAsked then UseDraft(nil)
  else
  begin
    AskPanel.OnReady := @UseDraft;
    AskPanel.Ready(PJT('O rascunho da IA chegou. Usar apaga o que você escreveu.'), PJT('Usar o rascunho'));
  end;
end;

procedure TPJFeasibilityDialog.UseDraft(Sender: TObject);
var Q, T: string;
begin
  AskPanel.Clear;
  Verdict.ItemIndex := Ord(FDraft.Opinion.Verdict);
  Reasons.Text := FDraft.Opinion.Reasons;
  Limits.Text := FDraft.Opinion.Limits;
  Alternatives.Text := FDraft.Opinion.Alternatives;
  T := '';
  for Q in FDraft.Questions do T := T + Q + LineEnding;
  QuestionsMemo.Text := TrimRight(T);
  AssessedBy.Text := Format(PJT('IA %s'), [FModel]);
  VerdictChange(nil);
end;

function TPJFeasibilityDialog.Opinion: TAIFeasibilityOpinion;
begin
  Result := Default(TAIFeasibilityOpinion);
  if Verdict.ItemIndex >= 0 then Result.Verdict := TAIFeasibility(Verdict.ItemIndex);
  Result.Reasons := Trim(Reasons.Text);
  Result.Limits := Trim(Limits.Text);
  Result.Alternatives := Trim(Alternatives.Text);
  Result.References := Trim(References.Text);
  Result.AssessedBy := Trim(AssessedBy.Text);
  Result.AcceptedBy := Trim(AcceptedBy.Text);
end;

function TPJFeasibilityDialog.Questions: TPJStrings;
var I: Integer;
begin
  Result := nil;
  if Verdict.ItemIndex <> Ord(afvUndetermined) then Exit;
  for I := 0 to QuestionsMemo.Lines.Count - 1 do
    if Trim(QuestionsMemo.Lines[I]) <> '' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(QuestionsMemo.Lines[I]);
    end;
end;

procedure TPJFeasibilityDialog.SaveClick(Sender: TObject);
begin
  if Verdict.ItemIndex < 0 then ErrorLabel.Caption := PJT('Escolha o parecer.')
  else if Trim(Reasons.Text) = '' then ErrorLabel.Caption := PJT('Escreva as razões.')
  else if (Verdict.ItemIndex = Ord(afvUnviable)) and (Trim(Alternatives.Text) = '') then
    ErrorLabel.Caption := PJT('Escreva pelo menos uma alternativa.')
  else if (Verdict.ItemIndex = Ord(afvUndetermined)) and (Length(Questions) = 0) then
    ErrorLabel.Caption := PJT('Escreva o que falta saber.')
  else if Trim(AssessedBy.Text) = '' then ErrorLabel.Caption := PJT('Informe quem avaliou.')
  else if (Verdict.ItemIndex = Ord(afvViable)) and (Trim(AcceptedBy.Text) = '') then
    ErrorLabel.Caption := PJT('Informe quem aceita o escopo.')
  else ModalResult := mrOK;
end;

procedure TPJFeasibilityDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJFeasibilityDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  Key := 0;
  ModalResult := mrCancel;
end;

end.
