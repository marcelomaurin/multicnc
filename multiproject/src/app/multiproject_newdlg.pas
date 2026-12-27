unit multiproject_newdlg;

{ MultiProject - pergunta feita ao criar um projeto: Manual ou Assistido.
  Regra: multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md, secao 1.
  Fechar ou cancelar nao escolhe nada: o projeto aberto fica como esta. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, multiproject_types;

type
  TPJNewProjectDialog = class(TForm)
  private
    procedure ManualClick(Sender: TObject);
    procedure AssistedClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    ManualButton, AssistedButton, CancelButton: TSuiteButton;
    Mode: TPJProjectMode;
    constructor CreateFor(AOwner: TComponent);
  end;

{ False = cancelado }
function PJAskProjectMode(AOwner: TComponent; out AMode: TPJProjectMode): Boolean;

implementation

constructor TPJNewProjectDialog.CreateFor(AOwner: TComponent);

  function Choice(const ACaption, AText: string; Y: Integer; AIcon: TSuiteIconKind;
    AClick: TNotifyEvent): TSuiteButton;
  var L: TLabel;
  begin
    Result := TSuiteButton.Create(Self);
    Result.Parent := Self;
    Result.SetBounds(24, Y, 170, 44);
    Result.Caption := ACaption;
    Result.SetLook(sbsSolid, clSuitePrimary, AIcon);
    Result.OnClick := AClick;
    L := TLabel.Create(Self);
    L.Parent := Self;
    L.AutoSize := False;
    L.WordWrap := True;
    L.SetBounds(212, Y, 344, 84);
    L.Font.Color := clSuiteText;
    L.Caption := AText;
  end;

var L: TLabel;
begin
  inherited CreateNew(AOwner);
  Caption := 'MultiProject · Novo projeto';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  ClientWidth := 580;
  ClientHeight := 316;
  Mode := pmManual;
  L := TLabel.Create(Self);
  L.Parent := Self;
  L.SetBounds(24, 20, 532, 24);
  L.Font.Style := [fsBold];
  L.Font.Size := 12;
  L.Font.Color := clSuiteText;
  L.Caption := 'Como você quer conduzir este projeto?';
  ManualButton := Choice('Manual',
    'Você monta as tarefas e decide tudo. Dúvidas e pendências não bloqueiam o projeto.',
    64, sikPen, @ManualClick);
  AssistedButton := Choice('Assistido',
    'O analista conduz a conversa, e o projeto só anda com as dúvidas resolvidas. ' +
    'Viabilidade, dúvidas e revisão já funcionam; a conversa com o analista ainda está em construção.',
    156, sikWand, @AssistedClick);
  CancelButton := TSuiteButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(436, 262, 120, 34);
  CancelButton.Caption := 'Cancelar';
  CancelButton.OnClick := @CancelClick;
end;

procedure TPJNewProjectDialog.ManualClick(Sender: TObject);
begin
  Mode := pmManual;
  ModalResult := mrOK;
end;

procedure TPJNewProjectDialog.AssistedClick(Sender: TObject);
begin
  Mode := pmAssisted;
  ModalResult := mrOK;
end;

procedure TPJNewProjectDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJNewProjectDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end;
end;

function PJAskProjectMode(AOwner: TComponent; out AMode: TPJProjectMode): Boolean;
var F: TPJNewProjectDialog;
begin
  AMode := pmManual;
  F := TPJNewProjectDialog.CreateFor(AOwner);
  try
    Result := F.ShowModal = mrOK;
    if Result then AMode := F.Mode;
  finally
    F.Free;
  end;
end;

end.
