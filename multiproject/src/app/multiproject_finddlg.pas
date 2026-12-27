unit multiproject_finddlg;

{ MultiProject - Tarefas > Buscar: digita um pedaco do nome, do codigo, da
  descricao, da ferramenta ou das notas e escolhe a tarefa. Maiuscula e acento
  nao importam. So escolhe; quem mostra a tarefa e a janela. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType,
  aiquantity, multisuite_controls, multisuite_icons,
  multiproject_types, multiproject_document, multiproject_views, multiproject_dpi, multiproject_lang;

type
  TPJFindDialog = class(TForm)
  private
    FDoc: TPJProject;
    FIds: TStringList;
    procedure Fill(Sender: TObject);
    procedure GoClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    Input: TEdit;
    List: TListBox;
    CountLabel: TLabel;
    GoButton, CancelButton: TSuiteButton;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject);
    destructor Destroy; override;
    { '' = nenhuma }
    function ChosenId: string;
  end;

{ todas as palavras de AText aparecem na tarefa, em qualquer ordem }
function PJTaskMatches(T: TPJTask; const AText: string): Boolean;
{ '' = cancelado }
function PJFindTask(AOwner: TComponent; ADoc: TPJProject): string;

implementation

function PJTaskMatches(T: TPJTask; const AText: string): Boolean;
var W: TStringList; Hay: string; I: Integer;
begin
  Hay := AIFold(T.Id + ' ' + T.Name + ' ' + T.ShortDesc + ' ' + T.LongDesc + ' ' + T.Notes + ' ' + KindCaption(T.Kind) + ' ' + KindToolName(T.Kind));
  W := TStringList.Create;
  try
    W.Delimiter := ' '; W.StrictDelimiter := True; W.QuoteChar := #0;
    W.DelimitedText := AIFold(AText);
    for I := 0 to W.Count - 1 do
      if (Trim(W[I]) <> '') and (Pos(Trim(W[I]), Hay) = 0) then Exit(False);
    Result := True;
  finally
    W.Free;
  end;
end;

constructor TPJFindDialog.CreateFor(AOwner: TComponent; ADoc: TPJProject);
begin
  inherited CreateNew(AOwner);
  FDoc := ADoc; FIds := TStringList.Create;
  Caption := PJT('MultiProject · Buscar tarefa');
  BorderStyle := bsDialog; Position := poOwnerFormCenter; Color := clWhite;
  KeyPreview := True; OnKeyDown := @DialogKeyDown;
  ClientWidth := 560; ClientHeight := 420;
  with TLabel.Create(Self) do
  begin
    Parent := Self; SetBounds(20, 16, 520, 20); AutoSize := False; Font.Color := clSuiteText;
    Caption := PJT('Nome, código ou descrição da tarefa');
  end;
  Input := TEdit.Create(Self); Input.Parent := Self; Input.SetBounds(20, 40, 520, 30);
  CountLabel := TLabel.Create(Self); CountLabel.Parent := Self; CountLabel.AutoSize := False;
  CountLabel.SetBounds(20, 78, 520, 20); CountLabel.Font.Color := clSuiteMuted;
  List := TListBox.Create(Self); List.Parent := Self; List.SetBounds(20, 102, 520, 254); List.OnDblClick := @GoClick;
  GoButton := TSuiteButton.Create(Self); GoButton.Parent := Self; GoButton.SetBounds(200, 370, 190, 34);
  GoButton.Caption := PJT('Ir para a tarefa'); GoButton.SetLook(sbsSolid, clSuitePrimary, sikSearch); GoButton.OnClick := @GoClick;
  CancelButton := TSuiteButton.Create(Self); CancelButton.Parent := Self; CancelButton.SetBounds(400, 370, 140, 34);
  CancelButton.Caption := PJT('Cancelar'); CancelButton.OnClick := @CancelClick;
  Input.OnChange := @Fill;
  PJFitDpi(Self);
  Fill(nil);
  ActiveControl := Input;
end;

destructor TPJFindDialog.Destroy;
begin
  FIds.Free;
  inherited Destroy;
end;

procedure TPJFindDialog.Fill(Sender: TObject);
var I: Integer;
begin
  List.Items.BeginUpdate;
  try
    List.Items.Clear; FIds.Clear;
    for I := 0 to FDoc.Count - 1 do
      if PJTaskMatches(FDoc[I], Input.Text) then
      begin
        FIds.Add(FDoc[I].Id);
        List.Items.Add(FDoc[I].Id + '  ' + FDoc[I].Name + '  (' + KindCaption(FDoc[I].Kind) + ')');
      end;
  finally
    List.Items.EndUpdate;
  end;
  if FIds.Count > 0 then List.ItemIndex := 0;
  if FDoc.Count = 0 then CountLabel.Caption := PJT('O projeto ainda não tem tarefas.')
  else if FIds.Count = 0 then CountLabel.Caption := PJT('Nenhuma tarefa encontrada.')
  else CountLabel.Caption := Format(PJT('Tarefas encontradas: %d'), [FIds.Count]);
  GoButton.Enabled := FIds.Count > 0;
end;

function TPJFindDialog.ChosenId: string;
begin
  if (List.ItemIndex < 0) or (List.ItemIndex >= FIds.Count) then Result := '' else Result := FIds[List.ItemIndex];
end;

procedure TPJFindDialog.GoClick(Sender: TObject);
begin
  if ChosenId <> '' then ModalResult := mrOK;
end;

procedure TPJFindDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ do campo, as setas andam na lista }
procedure TPJFindDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE: begin Key := 0; ModalResult := mrCancel; end;
    VK_RETURN: if ActiveControl <> CancelButton then begin Key := 0; GoClick(nil); end;
    VK_DOWN, VK_UP:
      if (ActiveControl = Input) and (List.Items.Count > 0) then
      begin
        if Key = VK_DOWN then begin if List.ItemIndex < List.Items.Count - 1 then List.ItemIndex := List.ItemIndex + 1; end
        else if List.ItemIndex > 0 then List.ItemIndex := List.ItemIndex - 1;
        Key := 0;
      end;
  end;
end;

function PJFindTask(AOwner: TComponent; ADoc: TPJProject): string;
var F: TPJFindDialog;
begin
  Result := '';
  F := TPJFindDialog.CreateFor(AOwner, ADoc);
  try
    if F.ShowModal = mrOK then Result := F.ChosenId;
  finally
    F.Free;
  end;
end;

end.
