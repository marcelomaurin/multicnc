unit multiproject_repactdlg;

{ "Mudar...": a pessoa ajusta a proposta de uma atividade, ou escreve a dela.
  Uma linha para cada coisa que pode mudar, com o valor de hoje ao lado. Quem
  confere e PJReviewDecide; aqui so se coleta. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, Grids, Graphics, LCLType,
  multisuite_controls, multisuite_icons, aireviewcycle, multiproject_types, multiproject_document, multiproject_review, multiproject_dpi, multiproject_lang;

type
  TPJRepactDialog = class(TForm)
  private
    FDoc: TPJProject;
    FItem: TAIReviewItem;
    FKeys: TAIReviewChanges;        // o que cada linha muda, com o valor de hoje
    FExtra: TAIReviewChanges;       // atividade nova proposta: continua como veio
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure KeyClose(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure AddRow(const AField, AName, ACaption: string);
    procedure SelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
  public
    Grid: TStringGrid;
    Impact: TComboBox;
    Note: TMemo;
    CancelTask: TCheckBox;
    ErrorLabel: TLabel;
    SaveButton, CancelButton: TSuiteButton;
    { AError: por que a tentativa anterior foi recusada }
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject; const AItem: TAIReviewItem; const AError: string);
    { a linha deste campo; -1 = nao ha }
    function RowOf(const AField, AName: string): Integer;
    { o que ficou escrito }
    function Collect: TAIReviewItem;
  end;

implementation

constructor TPJRepactDialog.CreateFor(AOwner: TComponent; ADoc: TPJProject; const AItem: TAIReviewItem; const AError: string);
var T: TPJTask; I, R, Y: Integer; Im: TAIReviewImpact; C: TAIReviewChange;

  function Text(const S: string; AHeight: Integer): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := Self; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
    Result.Font.Color := clSuiteText; Result.SetBounds(20, Y, 640, AHeight); Result.Caption := S; Inc(Y, AHeight + 4);
  end;

begin
  inherited CreateNew(AOwner);
  FDoc := ADoc; FItem := AItem; T := ADoc.FindTask(AItem.Ref); Y := 14;
  BorderStyle := bsDialog; Position := poOwnerFormCenter; Color := clWhite; KeyPreview := True; OnKeyDown := @KeyClose;
  Caption := PJT('MultiProject · Mudar a proposta');
  Text(T.Id + ' ' + T.Name, 20).Font.Style := [fsBold];
  Text(PJT('A resposta da dúvida atinge esta atividade?'), 18);
  Impact := TComboBox.Create(Self); Impact.Parent := Self; Impact.Style := csDropDownList; Impact.SetBounds(20, Y, 240, 28);
  for Im := Low(Im) to High(Im) do Impact.Items.Add(ReviewImpactCaption(Im));
  Impact.ItemIndex := Ord(AItem.Impact); Inc(Y, 38);
  CancelTask := TCheckBox.Create(Self); CancelTask.Parent := Self; CancelTask.Caption := PJT('Tirar esta atividade do projeto'); CancelTask.SetBounds(290, Y - 34, 370, 24);
  Text(PJT('Escreva só na coluna da direita. O que ficar igual não muda.'), 18).Font.Color := clSuiteMuted;
  Grid := TStringGrid.Create(Self); Grid.Parent := Self; Grid.SetBounds(20, Y, 640, 250); Inc(Y, 260);
  Grid.ColCount := 3; Grid.RowCount := 1; Grid.FixedRows := 1; Grid.FixedCols := 0;
  Grid.Options := Grid.Options + [goEditing, goAlwaysShowEditor, goTabs] - [goRangeSelect]; Grid.OnSelectCell := @SelectCell;
  Grid.ColWidths[0] := 200; Grid.ColWidths[1] := 200; Grid.ColWidths[2] := 216;
  Grid.Cells[0, 0] := PJT('O que é'); Grid.Cells[1, 0] := PJT('Hoje'); Grid.Cells[2, 0] := PJT('Como fica');
  AddRow('duration', '', PJT('Duração')); AddRow('cost', '', PJT('Custo fixo (R$)')); AddRow('resources', '', PJT('Recursos'));
  AddRow('predecessors', '', PJT('Depende de')); AddRow('summary', '', PJT('Descrição'));
  for I := 0 to High(T.TechItems) do AddRow('spec', T.TechItems[I].Key, '');
  for I := 0 to High(T.FuncSpec) do AddRow('criterion', T.FuncSpec[I].Id, '');
  for C in AItem.Changes do
  begin
    if C.Field = 'cancel' then begin CancelTask.Checked := True; Continue; end;
    if C.Field = 'payer' then Continue;
    if C.Field = 'new_task' then begin SetLength(FExtra, Length(FExtra) + 1); FExtra[High(FExtra)] := C; Continue; end;
    R := RowOf(C.Field, C.Name);
    if R < 0 then begin AddRow(C.Field, C.Name, ''); R := Grid.RowCount - 1; FKeys[R - 1].UnitName := C.UnitName; end;
    Grid.Cells[2, R] := PJChangeValue(FDoc, C, True);
    if C.Field = 'cost' then Grid.Cells[2, R] := C.NewValue;
    if C.UnitName <> '' then FKeys[R - 1].UnitName := C.UnitName;
  end;
  { uma linha em branco para medida nova: o nome se escreve na primeira coluna }
  if not ADoc.HasChildren(ADoc.IndexOfId(T.Id)) then
  begin
    SetLength(FKeys, Length(FKeys) + 1); FKeys[High(FKeys)] := AIReviewChange('spec', '', '', '');
    Grid.RowCount := Grid.RowCount + 1; Grid.Cells[0, Grid.RowCount - 1] := '';
  end;
  Text(PJT('Motivo'), 18);
  Note := TMemo.Create(Self); Note.Parent := Self; Note.SetBounds(20, Y, 640, 56); Note.ScrollBars := ssAutoVertical; Inc(Y, 62);
  Note.Text := AItem.Answer; if Note.Text = '' then Note.Text := AItem.Note;
  ErrorLabel := Text('', 34); ErrorLabel.Font.Color := clSuiteDanger; ErrorLabel.Caption := AError;
  CancelButton := TSuiteButton.Create(Self); CancelButton.Parent := Self; CancelButton.SetBounds(350, Y, 140, 34); CancelButton.Caption := PJT('Cancelar'); CancelButton.OnClick := @CancelClick;
  SaveButton := TSuiteButton.Create(Self); SaveButton.Parent := Self; SaveButton.SetBounds(500, Y, 160, 34); SaveButton.Caption := PJT('Aceitar assim'); SaveButton.OnClick := @SaveClick;
  SaveButton.SetLook(sbsSolid, clSuitePrimary, sikSave);
  ClientWidth := 680; ClientHeight := Y + 48;
  PJFitDpi(Self);
  ActiveControl := Grid;
  Grid.Col := 2; Grid.Row := 1;
end;

procedure TPJRepactDialog.AddRow(const AField, AName, ACaption: string);
var C: TAIReviewChange; U: string; R: Integer;
begin
  C := Default(TAIReviewChange); C.Field := AField; C.Name := AName;
  C.OldValue := PJReviewValue(FDoc, FDoc.FindTask(FItem.Ref), AField, AName, U); C.UnitName := U;
  SetLength(FKeys, Length(FKeys) + 1); FKeys[High(FKeys)] := C;
  R := Grid.RowCount; Grid.RowCount := R + 1;
  if ACaption <> '' then Grid.Cells[0, R] := ACaption else Grid.Cells[0, R] := PJChangeCaption(C);
  Grid.Cells[1, R] := Trim(C.OldValue + ' ' + U); Grid.Cells[2, R] := Grid.Cells[1, R];
end;

procedure TPJRepactDialog.SelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
begin
  { so a coluna nova; o nome, so na medida que ainda nao existe }
  CanSelect := (ACol = 2) or ((ACol = 0) and (ARow >= 1) and (ARow <= Length(FKeys)) and (FKeys[ARow - 1].Field = 'spec') and (FKeys[ARow - 1].Name = ''));
end;

function TPJRepactDialog.RowOf(const AField, AName: string): Integer;
begin
  for Result := 1 to Length(FKeys) do
    if (FKeys[Result - 1].Field = AField) and SameText(FKeys[Result - 1].Name, AName) then Exit;
  Result := -1;
end;

function TPJRepactDialog.Collect: TAIReviewItem;
var I: Integer; C: TAIReviewChange; S: string;

  procedure Put(const X: TAIReviewChange);
  begin
    SetLength(Result.Changes, Length(Result.Changes) + 1); Result.Changes[High(Result.Changes)] := X;
  end;

begin
  Result := FItem; Result.Changes := nil; Result.Decision := ardEdited;
  Result.Impact := TAIReviewImpact(Max(0, Impact.ItemIndex)); Result.Answer := Trim(Note.Text);
  if CancelTask.Checked then begin Put(AIReviewChange('cancel', '', '', 'yes')); if Result.Impact = ariNone then Result.Impact := ariAdjust; Exit; end;
  for I := 0 to High(FKeys) do
  begin
    C := FKeys[I]; S := Trim(Grid.Cells[2, I + 1]);
    if (C.Field = 'spec') and (C.Name = '') then begin C.Name := Trim(Grid.Cells[0, I + 1]); if (C.Name = '') or (S = '') then Continue; end;
    if (C.UnitName <> '') and (Length(S) > Length(C.UnitName)) and SameText(Copy(S, Length(S) - Length(C.UnitName) + 1, MaxInt), C.UnitName) then
      S := Trim(Copy(S, 1, Length(S) - Length(C.UnitName)));
    if PJSameValue(FDoc, C.Field, S, C.OldValue) then Continue;
    C.NewValue := S; Put(C);
  end;
  for C in FExtra do Put(C);
end;

procedure TPJRepactDialog.SaveClick(Sender: TObject);
var It: TAIReviewItem;
begin
  Grid.EditorMode := False;
  It := Collect;
  if Trim(Note.Text) = '' then ErrorLabel.Caption := PJT('Escreva o motivo.')
  else if (It.Impact = ariNone) and (It.Changes <> nil) then ErrorLabel.Caption := PJT('Algo muda aqui: escolha Ajuste ou Refazer.')
  else ModalResult := mrOK;
end;

procedure TPJRepactDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJRepactDialog.KeyClose(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  Key := 0; ModalResult := mrCancel;
end;

end.
