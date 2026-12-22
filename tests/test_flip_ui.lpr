program test_flip_ui;
{ Troca de face pela janela do MultiCNC, no simulador local.
  Parametro opcional: um G-code frente/verso gerado pelo LaserPCB. }
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces, Forms, Controls, StdCtrls, SysUtils, Classes, mainform, multisuite_controls;
type
  TAsk = class
    Count: Integer;
    Title, Text: string;
    Answer: Boolean;
    function Ask(const ATitle, AText: string): Boolean;
  end;
var
  F: TMainForm;
  A: TAsk;
  L: TStringList;
  FN: string;
  N: Integer = 0;
  Console: TMemo;

function TAsk.Ask(const ATitle, AText: string): Boolean;
begin
  Inc(Count); Title := ATitle; Text := AText; Result := Answer;
end;

procedure Check(V: Boolean; const Msg: string);
begin
  Inc(N);
  if not V then raise Exception.Create(Msg);
end;

{ legenda original ou traduzida }
function Button(const C, C2: string): TSuiteButton;
var I: Integer; All: string;
begin
  All := '';
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TSuiteButton then
    begin
      if SameText(TSuiteButton(F.Components[I]).Caption, C) or SameText(TSuiteButton(F.Components[I]).Caption, C2) then Exit(TSuiteButton(F.Components[I]));
      All := All + TSuiteButton(F.Components[I]).Caption + '|';
    end;
  raise Exception.Create('Botao: ' + C + ' em ' + All);
end;

{ roda a janela ate a condicao ou o limite }
procedure Run(MS: Integer; Questions: Integer; const Txt: string);
var T0: QWord;
begin
  T0 := GetTickCount64;
  while GetTickCount64 - T0 < QWord(MS) do
  begin
    Application.ProcessMessages;
    Sleep(5);
    if (Questions > 0) and (A.Count >= Questions) then Exit;
    if (Txt <> '') and (Pos(Txt, Console.Text) > 0) then Exit;
  end;
end;

const DONE = 'Program completed';
begin
  A := TAsk.Create;
  L := TStringList.Create;
  FN := '';
  try
    try
      Application.Initialize;
      F := TMainForm.Create(nil);
      F.Position := poDesigned; F.SetBounds(-2600, 20, 1280, 800); F.Show;
      F.OnAskHold := @A.Ask;
      Console := TMemo(F.FindComponent('ConsoleLog'));
      TComboBox(F.FindComponent('MachineType')).ItemIndex := 1;
      if Assigned(TComboBox(F.FindComponent('MachineType')).OnChange) then
        TComboBox(F.FindComponent('MachineType')).OnChange(F);
      TComboBox(F.FindComponent('CommunicationMode')).ItemIndex := 2;
      TComboBox(F.FindComponent('CommunicationMode')).OnChange(F);
      if ParamCount > 0 then L.LoadFromFile(ParamStr(1))
      else L.Text := 'G21'#10'G90'#10'M4 S200'#10'G1 X10 F6000'#10'M5'#10'G0 X0 Y0'#10 +
        'M0 (MSG,TROCAR FACE: vire a placa da esquerda para a direita)'#10'M4 S300'#10'G1 X8 F6000'#10'M5';
      FN := GetTempFileName(GetTempDir, 'cnc');
      L.SaveToFile(FN);
      Button('Connect Device', 'Conectar simulador').Click;
      F.OnDropFiles(F, [FN]);
      Check(Button('Start', 'Iniciar').Enabled, 'pronto para iniciar: ' + Console.Text);
      Button('Start', 'Iniciar').Click;
      A.Answer := False;
      Run(40000, 1, 'aborted');
      Check(A.Count = 1, 'perguntou uma vez: ' + Console.Text);
      Check(Pos('face', LowerCase(A.Title)) > 0, 'titulo: ' + A.Title);
      Check((Pos('laser', A.Text) > 0) and (Pos('esquerda para a direita', A.Text) > 0), 'texto: ' + A.Text);
      Run(1500, 0, DONE);
      Check((A.Count = 1) and (Pos(DONE, Console.Text) = 0), 'com Nao continua parado e nao repete a pergunta');
      A.Answer := True;
      Check(Button('Resume', 'Retomar').Enabled, 'Retomar disponivel');
      Button('Resume', 'Retomar').Click;
      Check(A.Count = 2, 'Retomar pergunta de novo');
      Run(40000, 0, DONE);
      Check(Pos(DONE, Console.Text) > 0, 'verso concluido: ' + Console.Text);
      Check(A.Count = 2, 'sem perguntas a mais');
      Writeln('PASS: ', N, ' checks (troca de face na janela do MultiCNC)');
    finally
      if FN <> '' then DeleteFile(FN);
      F.Free;
      L.Free;
      A.Free;
    end;
  except
    on E: Exception do begin Writeln('FAIL: ', E.Message); Halt(1); end;
  end;
end.
