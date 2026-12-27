unit multiproject_decisiondlg;

{ MultiProject - telas de duvidas, decisoes e revisao (etapa 6): registrar uma
  duvida, registrar a resposta aprovada, conferir uma tarefa e aprovar a revisao. So coleta os textos; quem confere e grava e o
  documento (TPJProject.AddDecision e ResolveDecision, multiproject_review). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, aidecisionlog, aireviewcycle,
  multiproject_review, multiproject_dpi, multiproject_lang;

type
  TPJDecisionDialog = class(TForm)
  private
    FY: Integer;
    FEmptyText: string;
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure AddLabel(const ACaption: string; AHeight: Integer);
    function AddMemo(const ACaption: string; AHeight: Integer): TMemo;
    function AddEdit(const ACaption: string): TEdit;
    procedure Finish;
  public
    MainText, Evidence: TMemo;       // duvida ou resposta; evidencia
    Origin, ApprovedBy: TEdit;
    Impact: TComboBox;               // so na conferencia
    ErrorLabel: TLabel;
    SaveButton, CancelButton: TSuiteButton;
    constructor CreateQuestion(AOwner: TComponent; const ATaskCaption: string);
    constructor CreateAnswer(AOwner: TComponent; const ADecision: TAIDecision);
    constructor CreateCheck(AOwner: TComponent; const ATaskText, AReason: string);
    constructor CreateApproval(AOwner: TComponent; const AText: string);
  end;

implementation

constructor TPJDecisionDialog.CreateQuestion(AOwner: TComponent; const ATaskCaption: string);
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Nova dúvida');
  FEmptyText := PJT('Escreva a dúvida.');
  FY := 16;
  if ATaskCaption = '' then AddLabel(PJT('Dúvida do projeto inteiro'), 20)
  else AddLabel(Format(PJT('Sobre a tarefa %s'), [ATaskCaption]), 20);
  MainText := AddMemo(PJT('O que precisa ser decidido?'), 90);
  Origin := AddEdit(PJT('Quem levantou ou de onde veio (opcional)'));
  Finish;
end;

constructor TPJDecisionDialog.CreateAnswer(AOwner: TComponent; const ADecision: TAIDecision);
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Resolver dúvida');
  FEmptyText := PJT('Escreva a resposta.');
  FY := 16;
  AddLabel(ADecision.Id + ': ' + ADecision.Question, 60);
  MainText := AddMemo(PJT('Resposta'), 70);
  Evidence := AddMemo(PJT('Evidência ou justificativa (opcional)'), 56);
  ApprovedBy := AddEdit(PJT('Quem aprovou'));
  Finish;
end;

constructor TPJDecisionDialog.CreateCheck(AOwner: TComponent; const ATaskText, AReason: string);
var I: TAIReviewImpact;
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Conferir tarefa');
  FEmptyText := PJT('Escreva o que foi conferido.');
  FY := 16;
  AddLabel(AReason, 60);
  AddLabel(ATaskText, 130);
  AddLabel(PJT('A resposta muda esta tarefa?'), 20);
  Impact := TComboBox.Create(Self);
  Impact.Parent := Self;
  Impact.Style := csDropDownList;
  Impact.SetBounds(20, FY, 480, 28);
  { sem escolha inicial: "sem impacto" precisa ser uma decisao, nao o padrao }
  for I := Low(I) to High(I) do Impact.Items.Add(ReviewImpactCaption(I));
  Impact.ItemIndex := -1;
  Inc(FY, 38);
  MainText := AddMemo(PJT('O que foi conferido e por quê'), 70);
  Finish;
end;

constructor TPJDecisionDialog.CreateApproval(AOwner: TComponent; const AText: string);
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Aprovar revisão');
  FY := 16;
  MainText := AddMemo(PJT('Relatório da revisão'), 280);
  MainText.Text := AText;
  MainText.ReadOnly := True;
  ApprovedBy := AddEdit(PJT('Quem aprova e libera o projeto'));
  Finish;
end;

procedure TPJDecisionDialog.AddLabel(const ACaption: string; AHeight: Integer);
var L: TLabel;
begin
  L := TLabel.Create(Self);
  L.Parent := Self;
  L.AutoSize := False;
  L.WordWrap := True;
  L.ShowAccelChar := False;
  L.SetBounds(20, FY, 480, AHeight);
  L.Font.Color := clSuiteText;
  L.Caption := ACaption;
  Inc(FY, AHeight + 4);
end;

function TPJDecisionDialog.AddMemo(const ACaption: string; AHeight: Integer): TMemo;
begin
  AddLabel(ACaption, 20);
  Result := TMemo.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(20, FY, 480, AHeight);
  Result.ScrollBars := ssAutoVertical;
  Result.WantReturns := True;
  Inc(FY, AHeight + 10);
end;

function TPJDecisionDialog.AddEdit(const ACaption: string): TEdit;
begin
  AddLabel(ACaption, 20);
  Result := TEdit.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(20, FY, 480, 28);
  Inc(FY, 38);
end;

procedure TPJDecisionDialog.Finish;
begin
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  ErrorLabel := TLabel.Create(Self);
  ErrorLabel.Parent := Self;
  ErrorLabel.SetBounds(20, FY, 480, 20);
  ErrorLabel.Font.Color := clSuiteDanger;
  Inc(FY, 26);
  CancelButton := TSuiteButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(220, FY, 135, 34);
  CancelButton.Caption := PJT('Cancelar');
  CancelButton.OnClick := @CancelClick;
  SaveButton := TSuiteButton.Create(Self);
  SaveButton.Parent := Self;
  SaveButton.SetBounds(365, FY, 135, 34);
  SaveButton.Caption := PJT('Gravar');
  SaveButton.SetLook(sbsSolid, clSuitePrimary, sikSave);
  SaveButton.OnClick := @SaveClick;
  ClientWidth := 520;
  ClientHeight := FY + 50;
  PJFitDpi(Self);
  ActiveControl := MainText;
end;

procedure TPJDecisionDialog.SaveClick(Sender: TObject);
begin
  { campo obrigatorio vazio: avisa sem fechar, para nao perder o que foi escrito }
  if Trim(MainText.Text) = '' then
    ErrorLabel.Caption := FEmptyText
  else if (Impact <> nil) and (Impact.ItemIndex < 0) then
    ErrorLabel.Caption := PJT('Escolha se a resposta muda a tarefa.')
  else if (ApprovedBy <> nil) and (Trim(ApprovedBy.Text) = '') then
    ErrorLabel.Caption := PJT('Informe quem aprovou.')
  else
    ModalResult := mrOK;
end;

procedure TPJDecisionDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJDecisionDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  Key := 0;
  ModalResult := mrCancel;
end;

end.
