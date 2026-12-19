unit multicad_equationsdlg;

{ MultiCAD - janela "Equações e variáveis": todas as cotas dirigentes da peça
  numa tabela (nome completo, expressão, valor). A coluna Expressão é
  editável: "35-10mm", "Esboço1.aresta*2", ou "novo_nome = 40" para dar
  nome próprio. OK aplica as linhas alteradas, uma a uma; uma linha com erro
  volta ao valor anterior e o erro aparece no rodapé. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, Grids, Dialogs,
  multicad_document, multicad_equations;

type
  TCadEquationsDialog = class(TForm)
  private
    FDoc: TCadDocument;
    FItems: TCadVarItems;
    FOrig: array of string;
    FGrid: TStringGrid;
    FInfo: TLabel;
    procedure Fill;
    procedure OkClick(Sender: TObject);
  public
    ChangedCount: Integer;
    constructor CreateFor(AOwner: TComponent; ADoc: TCadDocument);
    { aplica as linhas alteradas; devolve a lista de erros (vazia = tudo certo) }
    function Apply(out Errors: string): Boolean;
    property Grid: TStringGrid read FGrid;
  end;

implementation

constructor TCadEquationsDialog.CreateFor(AOwner: TComponent; ADoc: TCadDocument);
var
  Bottom: TPanel;
  B: TButton;
begin
  inherited CreateNew(AOwner);
  FDoc := ADoc;
  Caption := 'Equações e variáveis';
  Width := 720;
  Height := 440;
  Position := poOwnerFormCenter;
  BorderIcons := [biSystemMenu];
  Bottom := TPanel.Create(Self);
  Bottom.Parent := Self;
  Bottom.Align := alBottom;
  Bottom.Height := 78;
  Bottom.BevelOuter := bvNone;
  FInfo := TLabel.Create(Self);
  FInfo.Parent := Bottom;
  FInfo.SetBounds(10, 6, 690, 32);
  FInfo.AutoSize := False;
  FInfo.WordWrap := True;
  FInfo.Caption := 'Edite a coluna Expressão: "35-10mm", "Esboço1.aresta*2" ou "nome = 40" para dar nome à cota. ' +
    'Ao confirmar, a peça é recalculada em cadeia.';
  B := TButton.Create(Self);
  B.Parent := Bottom;
  B.Caption := 'OK';
  B.SetBounds(520, 42, 90, 28);
  B.Default := True;
  B.OnClick := @OkClick;
  B := TButton.Create(Self);
  B.Parent := Bottom;
  B.Caption := 'Cancelar';
  B.SetBounds(616, 42, 90, 28);
  B.Cancel := True;
  B.ModalResult := mrCancel;
  FGrid := TStringGrid.Create(Self);
  FGrid.Name := 'EquationsGrid';
  FGrid.Parent := Self;
  FGrid.Align := alClient;
  FGrid.ColCount := 3;
  FGrid.FixedCols := 0;
  FGrid.Options := FGrid.Options + [goEditing, goColSizing] - [goRangeSelect];
  FGrid.Cells[0, 0] := 'Nome';
  FGrid.Cells[1, 0] := 'Expressão';
  FGrid.Cells[2, 0] := 'Valor';
  FGrid.ColWidths[0] := 230;
  FGrid.ColWidths[1] := 300;
  FGrid.ColWidths[2] := 150;
  Fill;
end;

procedure TCadEquationsDialog.Fill;
var
  I: Integer;
  U: string;
begin
  FItems := CadListVariables(FDoc);
  FGrid.RowCount := Max(2, Length(FItems) + 1);
  SetLength(FOrig, Length(FItems));
  for I := 0 to High(FItems) do
  begin
    FGrid.Cells[0, I + 1] := FItems[I].FullName;
    FOrig[I] := CadVarEditText(FItems[I]);
    FGrid.Cells[1, I + 1] := FOrig[I];
    if FItems[I].Angle then U := '°' else U := ' mm';
    FGrid.Cells[2, I + 1] := FormatFloat('0.####', FItems[I].Value) + U;
  end;
  if Length(FItems) = 0 then
  begin
    FGrid.Cells[0, 1] := '(a peça ainda não tem cotas)';
    FGrid.Options := FGrid.Options - [goEditing];
  end;
end;

function TCadEquationsDialog.Apply(out Errors: string): Boolean;
var
  I: Integer;
  Txt, Err: string;
begin
  Errors := '';
  ChangedCount := 0;
  for I := 0 to High(FItems) do
  begin
    Txt := Trim(FGrid.Cells[1, I + 1]);
    if Txt = FOrig[I] then
      Continue;
    if CadSetVariable(FDoc, FItems[I], Txt, Err) then
      Inc(ChangedCount)
    else
      Errors := Errors + FItems[I].FullName + ': ' + Err + LineEnding;
  end;
  Result := Errors = '';
end;

procedure TCadEquationsDialog.OkClick(Sender: TObject);
var
  Errors: string;
begin
  if Apply(Errors) then
    ModalResult := mrOK
  else
  begin
    MessageDlg('Equações e variáveis', 'Algumas linhas não foram aplicadas:' + LineEnding + Errors,
      mtWarning, [mbOK], 0);
    Fill;
    if ChangedCount > 0 then
      ModalResult := mrOK;
  end;
end;

end.
