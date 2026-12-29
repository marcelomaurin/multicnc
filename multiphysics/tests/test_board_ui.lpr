program test_board_ui;
{ Etapa Circuito: abre a placa, o programa do Arduino e aciona as entradas
  pela tela. --shots <pasta> grava capturas. }
{$mode objfpc}{$H+}
uses {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, Math, Graphics, Controls, StdCtrls, ComCtrls, Types,
  multisuite_controls, multisuite_context, multisuite_i18n, makepcb_model, makepcb_library, makepcb_route, multiphysics_board,
  multiphysics_boardsim, multiphysics_boardstation, multiphysics_tests, multiphysics_main, multiphysics_i18n, multiphysics_check;
type
  TViewAccess = class(TBoardView);
var
  F: TMultiPhysicsForm; St: TBoardStation; D: TMPDocument; Dir, Hex, Shots, FW: string; L: TStringList;
  U, R1, L1, SW, VR, R2, L2, I: Integer; Raised: Boolean; Pt: TPoint;

function Put(const Foot, Value: string; X, Y: Double): Integer;
var C: TMPComponent;
begin
  C := D.AddComponent(MakePCBLibrary.Find(Foot), X, Y); C.Value := Value;
  if C.Ref = '' then C.Ref := D.NextRef(C.Footprint.RefPrefix);
  Result := D.ComponentCount - 1;
end;

function Ctl(const N: string): TComponent;
begin
  Result := St.FindComponent(N);
  if Result = nil then raise Exception.Create('controle ausente: ' + N);
end;

procedure Click(const N: string);
begin
  Check(TSuiteButton(Ctl(N)).Enabled, N + ' habilitado');
  TSuiteButton(Ctl(N)).Click;
end;

function OutText(const N: string): string;
begin
  Result := TListBox(Ctl(N)).Items.Text;
end;

procedure SelectLang(Lang: TSuiteLang);
var I: Integer; H: TSuiteHeader;
begin
  for I := 0 to F.ComponentCount-1 do
    if F.Components[I] is TSuiteHeader then
    begin
      H := TSuiteHeader(F.Components[I]);
      H.LangCombo.ItemIndex := Ord(Lang);
      H.LangCombo.OnChange(H.LangCombo);
      Application.ProcessMessages;
      Check(SuiteCurrentLang=Lang, 'seletor de idioma da placa');
      Exit;
    end;
  raise Exception.Create('cabecalho ausente');
end;

procedure Shot(const N: string);
var B: TBitmap; P: TPortableNetworkGraphic;
begin
  if Shots = '' then Exit;
  Application.ProcessMessages; F.Repaint; Application.ProcessMessages;
  B := F.GetFormImage; P := TPortableNetworkGraphic.Create;
  try P.Assign(B); P.SaveToFile(Shots + '/' + N + '.png'); finally P.Free; B.Free; end;
end;

{ roda pelo temporizador da tela }
procedure Live(Ms: Integer);
var T: QWord;
begin
  T := GetTickCount64;
  while GetTickCount64 - T < QWord(Ms) do begin Application.ProcessMessages; Sleep(5); end;
end;

begin
  Application.Initialize;
  if ParamStr(1) = '--shots' then Shots := ParamStr(2);
  Hex := ExtractFilePath(ParamStr(0)) + 'data/placa_teste/placa_teste.hex';
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mpbui' + IntToStr(GetProcessID);
  ForceDirectories(Dir);
  D := TMPDocument.Create; F := TMultiPhysicsForm.Create(nil); L := TStringList.Create;
  try
    F.SetBounds(20, 20, 1366, 860); F.Show;
    St := F.BoardStation;
    D.BoardW := 90; D.BoardH := 62; D.DoubleSided := True;
    U := Put('ATmega328P (DIP-28)', 'ATmega328P', 45, 32);
    R1 := Put('Resistor 0.4 pol', '330R', 14, 52); L1 := Put('LED 5 mm', 'Vermelho', 32, 52);
    SW := Put('Botao 6x6', '', 14, 12); VR := Put('Potenciometro', '10K', 45, 11);
    R2 := Put('Resistor 0.4 pol', '1K', 58, 52); L2 := Put('LED 5 mm', 'Azul', 76, 52);
    D.AddWire(U, 6, U, 19); D.AddWire(U, 7, U, 21);
    D.AddWire(U, 18, R1, 0); D.AddWire(R1, 1, L1, 1); D.AddWire(L1, 0, U, 7);
    D.AddWire(U, 14, R2, 0); D.AddWire(R2, 1, L2, 1); D.AddWire(L2, 0, U, 7);
    D.AddWire(U, 3, SW, 0); D.AddWire(SW, 2, U, 7);
    D.AddWire(VR, 0, U, 7); D.AddWire(VR, 2, U, 6); D.AddWire(VR, 1, U, 22);
    D.Changed; D.SaveToFile(Dir + '/placa.mpcb');
    { mesmo caminho do botao "Analisar circuito" do MakePCB e do LaserPCB }
    F.ApplySuiteContext(ParseSuiteContext(['--file', Dir + '/placa.mpcb']));
    Check(St.HasBoard and St.Center.Visible, 'a placa aberta com --file aparece no centro');
    SelectLang(slEnUS);
    Check((TSuiteButton(Ctl('BoardOpenButton')).Caption='Open board...') and
      (TSuiteButton(Ctl('BoardProgramButton')).Caption='Open program...'), 'comandos da placa em ingles');
    SelectLang(slDeDE);
    Check(TSuiteButton(Ctl('BoardOpenButton')).Caption='Platine öffnen...', 'comando da placa em alemao');
    SelectLang(slRuRU);
    Check(TSuiteButton(Ctl('BoardOpenButton')).Caption='Открыть плату...', 'comando da placa em russo');
    SelectLang(slPtBR);
    Check((TSuiteButton(Ctl('BoardOpenButton')).Caption='Abrir placa...') and St.HasBoard, 'placa e idioma original preservados');
    Check(TComboBox(Ctl('BoardPlus')).ItemIndex >= 0, 'alimentacao escolhida sozinha');
    Check(Pos('Nao roteada', OutText('BoardFindings')) > 0, 'analise feita ao abrir');
    TListBox(Ctl('BoardFindings')).ItemIndex := 0; TListBox(Ctl('BoardFindings')).OnClick(nil);
    Check(St.View.MarkOn, 'escolher um erro mostra o lugar na placa');
    Shot('1_analise');
    Click('BoardRunButton'); Check(not St.Running, 'sem programa nao roda');
    L.Text := '{"format":"multisuite-firmware","version":1,"family":"esp32","mcu":"esp32","image":"x.bin"}';
    FW := Dir + '/firmware.msfw.json'; L.SaveToFile(FW); Raised := False;
    try St.LoadProgram(FW); except on E: Exception do Raised := Pos('ATmega328P', E.Message) > 0; end;
    Check(Raised, 'programa de ESP32 e recusado com explicacao');
    L.LoadFromFile(Hex); L.SaveToFile(Dir + '/p.hex');
    L.Text := '{"format":"multisuite-firmware","version":1,"family":"avr","mcu":"atmega328p","clock_hz":16000000,"image":"p.hex","board":"placa.mpcb","ref":""}';
    L.SaveToFile(FW); F.ApplySuiteContext(ParseSuiteContext(['--file', FW]));
    Check(St.Sim.MCU.Loaded, 'abre o firmware.msfw.json do MNote2');
    St.View.MarkOn := False;
    Click('BoardRunButton'); Check(St.Running, 'rodando');
    Live(900);
    Check(St.Sim.MCU.Cycles > 4000000, Format('o temporizador anda: %.2f s de programa', [St.Sim.MCU.Seconds]));
    Check(Pos('inicio', TMemo(Ctl('BoardSerialMemo')).Text) > 0, 'serial na tela');
    Check(Pos('Pino D13: saída', OutText('BoardOutputs')) > 0, 'saidas na tela');
    Shot('2_rodando_solto');
    { clique do mouse no botao da placa }
    Pt := St.View.PartPoint(SW);
    TViewAccess(St.View).MouseDown(mbLeft, [ssLeft], Pt.X, Pt.Y);
    Live(400);
    Check(St.Sim.Part[L1].Current > 0.008, 'apertar o botao no desenho acende o LED');
    Check(TCheckBox(Ctl('BoardInputCheck')).Checked, 'a lista acompanha o desenho');
    Shot('3_rodando_apertado');
    TViewAccess(St.View).MouseUp(mbLeft, [], Pt.X, Pt.Y);
    Live(300);
    Check(St.Sim.Part[L1].Current < 1e-5, 'soltar apaga');
    for I := 0 to High(St.Sim.Inputs) do if St.Sim.Inputs[I].Comp = VR then TListBox(Ctl('BoardInputs')).ItemIndex := I;
    TListBox(Ctl('BoardInputs')).OnClick(nil); TTrackBar(Ctl('BoardInputTrack')).Position := 100; Live(400);
    CheckNear(St.Sim.PinVolts(8), 5, 0.01, 'potenciometro pela tela: A0 em 5 V');
    TEdit(Ctl('BoardSerialEdit')).Text := 'Q'; Click('BoardSendButton'); Live(500);
    Check(Pos('eco Q', TMemo(Ctl('BoardSerialMemo')).Text) > 0, 'envia pela serial');
    Click('BoardPauseButton'); Check(not St.Running, 'pausa');
    { a placa e um tipo de teste, com as suas etapas; a netlist e outro }
    Check((F.TestKind = tkBoard) and (Length(F.Steps) = 4), 'abre como teste de placa, com as etapas dele');
    for I := 0 to F.ComponentCount - 1 do
      if (F.Components[I] is TSuiteButton) and (TSuiteButton(F.Components[I]).Caption = 'Resolver circuito') then
        Check(not TSuiteButton(F.Components[I]).IsVisible, 'a netlist nao aparece no teste de placa');
    L.Text := '{"sources":[]}'; L.SaveToFile(Dir + '/s.lpcb');
    F.ApplySuiteContext(ParseSuiteContext(['--file', Dir + '/s.lpcb']));
    Check(St.HasBoard, 'arquivo sem circuito nao fecha a placa aberta');
  finally
    F.Free; D.Free; L.Free;
    DeleteFile(Dir + '/placa.mpcb'); DeleteFile(Dir + '/p.hex'); DeleteFile(FW); DeleteFile(Dir + '/s.lpcb'); RemoveDir(Dir);
  end;
  Finish('etapa Circuito: placa, programa, entradas e saidas');
end.
