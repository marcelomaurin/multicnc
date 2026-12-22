program test_large_program_ui;
{ Programa grande na tela: mostra um trecho, busca no programa inteiro e
  analisa tudo. Nao conecta em nenhuma maquina. }
{$mode objfpc}{$H+}
uses Interfaces, Forms, Controls, StdCtrls, SysUtils, Classes, LCLType, mainform;
var
  F: TMainForm; M: TMemo; E: TEdit; L: TStringList; FN, Equip: string; I: Integer; Key: Word;

procedure Check(OK: Boolean; const Msg: string);
begin if not OK then raise Exception.Create(Msg); end;

procedure Search(const Text: string);
begin
  if E.Text <> Text then E.Text := Text;
  Key := VK_F3; F.OnKeyDown(F, Key, []);
end;

function HasText(const Text: string): Boolean;
var K: Integer; C: TComponent;
begin
  Result := False;
  for K := 0 to F.ComponentCount - 1 do begin
    C := F.Components[K];
    if (C is TLabel) and (Pos(Text, TLabel(C).Caption) > 0) then Exit(True);
    if (C is TMemo) and (C <> M) and (Pos(Text, TMemo(C).Text) > 0) then Exit(True);
  end;
end;

begin
  FN := GetTempFileName(GetTempDir, 'bui'); Equip := GetTempFileName(GetTempDir, 'beq');
  L := TStringList.Create;
  try try
    DeleteFile(Equip);
    Application.Initialize;
    F := TMainForm.CreateWithEquipmentFile(Application, Equip);
    F.Show; Application.ProcessMessages;
    M := TMemo(F.FindComponent('ProgramText')); E := TEdit(F.FindComponent('ProgramSearch'));
    { pequeno: tudo no campo, como sempre }
    L.Text := 'G21'#10'G90'#10'M3 S100'#10'G1 X10 F500'#10'G1 X20';
    L.SaveToFile(FN); F.OpenFile(FN);
    Check(M.Lines.Count = 5, 'small program is shown whole');
    Search('X20'); Check(M.SelText = 'X20', 'search in small program');
    { grande }
    L.Text := '; teste'#10'G21'#10'G90'#10'M3 S100'#10'G0 X0 Y0'#10'G1 X1 F500';
    for I := 1 to 250000 do L.Add('G1 X' + IntToStr(1 + I and 1) + ' Y' + IntToStr(I div 2500));
    L.Add('(ALVO ação) G1 X150 Y120');
    L.Add('M5');
    L.SaveToFile(FN); F.OpenFile(FN);
    Check(M.Lines.Count = 20000, 'large program shows a part');
    Check(M.Lines[1] = 'G21', 'part starts at the beginning');
    Check(HasText('de 250008. A busca percorre o programa inteiro'), 'range is explained');
    Check(HasText('X 0.00..150.00') or HasText('X 0,00..150,00'), 'limits use the whole program');
    Check(HasText('Programa grande: o desenho mostra 1 de cada 2 movimentos'), 'sampled drawing is explained');
    Search('X150');
    Check((M.SelText = 'X150') and (Pos('ALVO', M.Lines[M.CaretPos.Y]) > 0), 'search reaches the end: ' + M.SelText);
    Check(HasText('Command 250007 in loaded program'), 'line number of the whole program');
    Search('G21'); Check(M.SelText = 'G21', 'search returns to the start');
    Search('Y77'); I := M.SelStart; Search('Y77');
    Check((M.SelText = 'Y77') and (M.SelStart > I), 'F3 goes to the next line');
    Search('NAO EXISTE'); Check(HasText('Text not found'), 'not found');
    { volta ao pequeno }
    L.Text := 'G21'#10'G1 X5 F100'; L.SaveToFile(FN); F.OpenFile(FN);
    Check(M.Lines.Count = 2, 'small program after a large one');
    Search('X5'); Check(M.SelText = 'X5', 'search after a large program');
    Writeln('PASS: large program in the window (part, whole-program search, limits)');
  except on X: Exception do begin Writeln('FAIL: ', X.Message); ExitCode := 1; end; end;
  finally L.Free; DeleteFile(FN); DeleteFile(Equip); end;
end.
