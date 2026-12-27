unit multiproject_newdlg;

{ MultiProject - pergunta feita ao criar um projeto: Assistido por IA ou
  Tradicional (no arquivo, mode 'assisted' e 'manual').
  Regra: multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md, secao 1.
  Fechar ou cancelar nao escolhe nada: o projeto aberto fica como esta. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  multisuite_controls, multisuite_icons, multiproject_types, multiproject_dpi, multiproject_lang;

type
  TPJNewProjectDialog = class(TForm)
  private
    procedure ManualClick(Sender: TObject);
    procedure AssistedClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    AssistedButton, ManualButton, CancelButton: TSuiteButton;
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
    Result.SetBounds(24, Y, 230, 44);
    Result.Caption := ACaption;
    Result.SetLook(sbsSolid, clSuitePrimary, AIcon);
    Result.OnClick := AClick;
    L := TLabel.Create(Self);
    L.Parent := Self;
    L.AutoSize := False;
    L.WordWrap := True;
    L.SetBounds(272, Y, 344, 84);
    L.Font.Color := clSuiteText;
    L.Caption := AText;
  end;

var L: TLabel;
begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Novo projeto');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @DialogKeyDown;
  ClientWidth := 640;
  ClientHeight := 316;
  Mode := pmManual;
  L := TLabel.Create(Self);
  L.Parent := Self;
  L.SetBounds(24, 20, 592, 24);
  L.Font.Style := [fsBold];
  L.Font.Size := 12;
  L.Font.Color := clSuiteText;
  L.Caption := PJT('Como você quer conduzir este projeto?');
  AssistedButton := Choice(PJT('Assistido por IA'),
    PJT('O analista (IA) conversa com você e propõe o objetivo. O projeto só anda com a viabilidade aceita e as dúvidas resolvidas.'),
    64, sikWand, @AssistedClick);
  ManualButton := Choice(PJT('Tradicional'),
    PJT('Você monta as tarefas e decide tudo. Dúvidas e pendências não bloqueiam o projeto.'),
    156, sikPen, @ManualClick);
  CancelButton := TSuiteButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(476, 262, 140, 34);
  CancelButton.Caption := PJT('Cancelar');
  CancelButton.OnClick := @CancelClick;
  PJFitDpi(Self);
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
