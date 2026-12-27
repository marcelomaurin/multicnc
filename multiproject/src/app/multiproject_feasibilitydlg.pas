unit multiproject_feasibilitydlg;

{ MultiProject - tela da checagem de viabilidade (etapa 1, modo assistido).
  Mostra o que sera avaliado, os pareceres anteriores e o parecer novo, que pode
  ser escrito pela pessoa ou rascunhado pela IA (OnAskAI). A IA nao marca quem
  aceitou o escopo: esse campo e sempre da pessoa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, aifeasibilitylog, multiproject_types, multiproject_feasibility, multiproject_dpi;

type
  { devolve False e o motivo se a IA nao respondeu }
  TPJAskFeasibility = function(out ADraft: TPJFeasibilityDraft; out AModel, AReason: string): Boolean of object;

  TPJFeasibilityDialog = class(TForm)
  private
    FY: Integer;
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
    OnAskAI: TPJAskFeasibility;
    constructor CreateFor(AOwner: TComponent; const AScope, AHistory: string);
    procedure AIClick(Sender: TObject);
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
  Caption := 'MultiProject · Checagem de viabilidade';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  FY := 12;
  S := AScope;
  if AHistory <> '' then S := S + LineEnding + LineEnding + 'PARECERES ANTERIORES' + LineEnding + AHistory;
  M := AddMemo('O que será avaliado (objetivo da etapa 1)', 84);
  M.Text := S;
  M.ReadOnly := True;
  AddLabel('Parecer');
  Verdict := TComboBox.Create(Self);
  Verdict.Parent := Self;
  Verdict.Style := csDropDownList;
  Verdict.SetBounds(20, FY, 300, 28);
  for V := Low(V) to High(V) do Verdict.Items.Add(FeasibilityCaption(V));
  Verdict.ItemIndex := -1;
  Verdict.OnChange := @VerdictChange;
  AIButton := TSuiteButton.Create(Self);
  AIButton.Parent := Self;
  AIButton.SetBounds(480, FY - 4, 200, 34);
  AIButton.Caption := 'Rascunho com IA';
  AIButton.SetLook(sbsSoft, clSuitePrimary, sikWand);
  AIButton.OnClick := @AIClick;
  Inc(FY, 38);
  Reasons := AddMemo('Razões', 64);
  Limits := AddMemo('Limites e condições (opcional)', 40);
  Alternatives := AddMemo('Alternativas (obrigatório se inviável)', 48);
  QuestionsMemo := AddMemo('O que falta saber, uma pergunta por linha (se indeterminado)', 48);
  References := AddEdit('Referências usadas (opcional)');
  AssessedBy := AddEdit('Quem avaliou');
  AcceptedBy := AddEdit('Quem aceita este escopo (só se viável)');
  ErrorLabel := AddLabel('');
  ErrorLabel.Font.Color := clSuiteDanger;
  Inc(FY, 4);
  CancelButton := TSuiteButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(430, FY, 120, 34);
  CancelButton.Caption := 'Cancelar';
  CancelButton.OnClick := @CancelClick;
  SaveButton := TSuiteButton.Create(Self);
  SaveButton.Parent := Self;
  SaveButton.SetBounds(560, FY, 120, 34);
  SaveButton.Caption := 'Gravar';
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
var D: TPJFeasibilityDraft; Model, Reason, Q, T: string;
begin
  ErrorLabel.Caption := '';
  if not Assigned(OnAskAI) then Exit;
  if not OnAskAI(D, Model, Reason) then
  begin
    ErrorLabel.Caption := Reason;
    Exit;
  end;
  Verdict.ItemIndex := Ord(D.Opinion.Verdict);
  Reasons.Text := D.Opinion.Reasons;
  Limits.Text := D.Opinion.Limits;
  Alternatives.Text := D.Opinion.Alternatives;
  T := '';
  for Q in D.Questions do T := T + Q + LineEnding;
  QuestionsMemo.Text := TrimRight(T);
  AssessedBy.Text := 'IA ' + Model;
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
  if Verdict.ItemIndex < 0 then ErrorLabel.Caption := 'Escolha o parecer.'
  else if Trim(Reasons.Text) = '' then ErrorLabel.Caption := 'Escreva as razões.'
  else if (Verdict.ItemIndex = Ord(afvUnviable)) and (Trim(Alternatives.Text) = '') then
    ErrorLabel.Caption := 'Escreva pelo menos uma alternativa.'
  else if (Verdict.ItemIndex = Ord(afvUndetermined)) and (Length(Questions) = 0) then
    ErrorLabel.Caption := 'Escreva o que falta saber.'
  else if Trim(AssessedBy.Text) = '' then ErrorLabel.Caption := 'Informe quem avaliou.'
  else if (Verdict.ItemIndex = Ord(afvViable)) and (Trim(AcceptedBy.Text) = '') then
    ErrorLabel.Caption := 'Informe quem aceita o escopo.'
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
