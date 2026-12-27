unit multiproject_aidlg;

{ MultiProject - PJShowAdvice: mostra a orientacao da IA e pergunta o que
  aplicar. A configuracao da IA fica em multiproject_aiconfig. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, multiproject_dpi, multiproject_lang;

{ Updates/Plan: o que oferecer; devolve False se o usuario cancelar }
function PJShowAdvice(AOwner: TComponent; const Title, Text: string; HasUpdates, HasPlan: Boolean;
  out ApplyUpdates, ImportPlan: Boolean): Boolean;

implementation

function PJShowAdvice(AOwner: TComponent; const Title, Text: string; HasUpdates, HasPlan: Boolean;
  out ApplyUpdates, ImportPlan: Boolean): Boolean;
var F: TForm; M: TMemo; CU, CP: TCheckBox; B: TButton; Bottom: TPanel;
begin
  ApplyUpdates := False; ImportPlan := False;
  F := TForm.CreateNew(AOwner);
  try
    F.Caption := Title;
    F.Position := poOwnerFormCenter;
    F.Width := 640; F.Height := 520;
    Bottom := TPanel.Create(F); Bottom.Parent := F; Bottom.Align := alBottom; Bottom.Height := 96;
    Bottom.BevelOuter := bvNone;
    M := TMemo.Create(F); M.Parent := F; M.Align := alClient; M.ReadOnly := True;
    M.ScrollBars := ssAutoVertical; M.WordWrap := True; M.Text := Text;
    CU := TCheckBox.Create(F); CU.Parent := Bottom; CU.SetBounds(12, 6, 600, 24);
    CU.Caption := PJT('Aplicar os prazos sugeridos (Ctrl+Z desfaz)'); CU.Visible := HasUpdates;
    CP := TCheckBox.Create(F); CP.Parent := Bottom; CP.SetBounds(12, 32, 600, 24);
    CP.Caption := PJT('Trazer as tarefas novas como sugestões (aceite ou recuse na lateral)'); CP.Visible := HasPlan;
    CP.Checked := HasPlan;
    B := TButton.Create(F); B.Parent := Bottom; B.SetBounds(400, 58, 110, 30); B.Caption := 'OK';
    B.ModalResult := mrOK; B.Default := True;
    B := TButton.Create(F); B.Parent := Bottom; B.SetBounds(516, 58, 110, 30); B.Caption := PJT('Fechar');
    B.ModalResult := mrCancel; B.Cancel := True;
    PJFitDpi(F);
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      ApplyUpdates := HasUpdates and CU.Checked;
      ImportPlan := HasPlan and CP.Checked;
    end;
  finally
    F.Free;
  end;
end;

end.
