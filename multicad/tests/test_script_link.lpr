program test_script_link;

{ O MNote2 manda rodar um script e a janela do MultiCAD mostra a peca.
  Uso: test_script_link <executavel do MultiCAD> [pasta_das_capturas]
  O executavel e chamado com os mesmos parametros que o MNote2 2.87 usa. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Menus, Graphics, Classes, SysUtils, Process, fpjson, jsonparser, multicad_main, multicad_i18n, multicad_units,
  multicad_scriptlink, multicad_scriptpost, multicad_script_ui, multisuite_i18n;

const
  BOX = 'begin'#10' EsbocoPlano(''superior''); Retangulo(0,0,40,20); Extrudar(%d);'#10'end.';

var
  Passed, Failed, I, N: Integer;
  Exe, Dir, Shots, Other: string;
  F: TMainForm;
  Link: TCadScriptLink;
  J: TJSONObject;
  Code: Integer;
  L: TSuiteLang;
  Root: TMenuItem;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end
  else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
end;

procedure Save(const AFile, AText: string);
var S: TStringList;
begin
  S := TStringList.Create;
  try S.Text := AText; S.SaveToFile(AFile); finally S.Free; end;
end;

{ como o MNote2: mesmos parametros, espera acabar e le o relatorio }
procedure Run(const AScript: string; const AExtra: string = '');
var P: TProcess; Report: string; S: TStringList; Limit: QWord;
begin
  FreeAndNil(J); Code := -1;
  Report := Dir + 'relatorio.json'; DeleteFile(Report);
  P := TProcess.Create(nil); S := TStringList.Create;
  try
    P.Executable := Exe;
    P.Parameters.Add('--script'); P.Parameters.Add(AScript);
    P.Parameters.Add('--result'); P.Parameters.Add(Report);
    P.Parameters.Add('--output'); P.Parameters.Add(ChangeFileExt(AScript, '.mcad'));
    P.Parameters.Add('--mode'); P.Parameters.Add('new');
    if AExtra <> '' then begin P.Parameters.Add('--show'); P.Parameters.Add(AExtra); end;
    P.Execute;
    Limit := GetTickCount64 + 40000;
    while P.Running and (GetTickCount64 < Limit) do begin Application.ProcessMessages; Sleep(10); end;
    if P.Running then begin P.Terminate(9); WriteLn('nao terminou'); end else Code := P.ExitCode;
    if FileExists(Report) then begin S.LoadFromFile(Report); J := GetJSON(S.Text) as TJSONObject; end
    else J := TJSONObject.Create;
  finally S.Free; P.Free; end;
end;

procedure Shot(const AName: string);
var B: Graphics.TBitmap; P: TPortableNetworkGraphic; T: QWord;
begin
  if Shots = '' then Exit;
  T := GetTickCount64 + 500;
  while GetTickCount64 < T do begin Application.ProcessMessages; Sleep(10); end;
  B := F.GetFormImage; P := TPortableNetworkGraphic.Create;
  try P.Assign(B); P.SaveToFile(Shots + AName); finally P.Free; B.Free; end;
end;

function Shows(const AFile: string; AVolume: Double): Boolean;
begin
  Result := SameFileName(F.Document.FileName, AFile) and (Abs(F.Rebuilder.TotalVolume - AVolume) < 0.05);
end;

begin
  Exe := ExpandFileName(ParamStr(1));
  if ParamCount > 1 then begin Shots := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(2))); ForceDirectories(Shots); end;
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'script link é ' + IntToStr(GetProcessID) + PathDelim;
  ForceDirectories(Dir);
  if GetEnvironmentVariable('MULTISUITE_CONFIG_DIR') = '' then begin WriteLn('Aponte MULTISUITE_CONFIG_DIR para uma pasta temporaria'); Halt(2); end;
  RequireDerivedFormResource := False;
  Application.Initialize;
  Application.CreateForm(TMainForm, F);
  F.Show; Application.ProcessMessages;
  Link := StartCadScriptLink(F);
  J := nil;

  Save(Dir + 'peça.mcscript', Format(BOX, [10]));
  Run(Dir + 'peça.mcscript');
  Check((Code = 0) and J.Get('ok', False), 'o script roda e devolve ok');
  Check(J.Get('shown', '') = 'open_window', 'a janela aberta atende: ' + J.Get('shown', ''));
  Check(Shows(Dir + 'peça.mcad', 8000) and not F.Document.Modified, 'a janela mostra a peca do script');
  Shot('script_na_janela.png');

  Save(Dir + 'peça.mcscript', Format(BOX, [25]));
  Run(Dir + 'peça.mcscript');
  Check((Code = 0) and (J.Get('shown', '') = 'open_window') and Shows(Dir + 'peça.mcad', 20000), 'rodar de novo refaz a peca do zero, na mesma janela');

  Save(Dir + 'outra.mcscript', Format(BOX, [5]));
  Run(Dir + 'outra.mcscript');
  Check((Code = 0) and Shows(Dir + 'outra.mcad', 4000), 'outro script tambem usa a janela livre');

  N := Link.Shown;
  Save(Dir + 'erro.mcscript', 'begin'#10' Extrudar(1,2,3,4);'#10'end.');
  Run(Dir + 'erro.mcscript');
  Check((Code = 1) and not J.Get('ok', True) and (J.Get('line', 0) = 2) and (J.Get('error', '') <> ''), 'erro volta com a linha: ' + J.Get('error', ''));
  Check(not FileExists(Dir + 'erro.mcad') and (Link.Shown = N) and Shows(Dir + 'outra.mcad', 4000), 'script com erro nao cria peca nem mexe na janela');

  Save(Dir + 'outra.mcscript', 'begin'#10' Extrudar(1,2,3,4);'#10'end.');
  Run(Dir + 'outra.mcscript');
  Check((Code = 1) and FileExists(Dir + 'outra.mcad'), 'script com erro preserva a peca anterior');

  { peca nao salva: a janela nao se oferece }
  F.Document.Modified := True;
  Check(not Link.Available, 'janela com alteracao nao salva nao se oferece');
  Other := F.Document.FileName;
  Save(Dir + 'peça.mcscript', Format(BOX, [10]));
  Run(Dir + 'peça.mcscript', 'no');
  Check((Code = 0) and (J.Find('shown') = nil) and SameFileName(F.Document.FileName, Other), '--show no so monta a peca');
  Check(not CadTakePiece('', Other), 'nenhum aviso ficou para tras');
  F.Document.Modified := False;

  { menu Script nos 11 idiomas }
  for L := Low(TSuiteLang) to High(TSuiteLang) do
  begin
    SuiteSetLang(L); N := 0; Root := nil;
    for I := 0 to F.Menu.Items.Count - 1 do if F.Menu.Items[I].Caption = 'Script' then begin Inc(N); Root := F.Menu.Items[I]; end;
    Check((N = 1) and (Root.Count = 3) and CadHasTranslation('Novo script no MNote2...', L) and CadHasTranslation('Abrir script no MNote2...', L)
      and CadHasTranslation('Gerar script com IA...', L), 'menu Script em ' + CAD_LANG_CODES[L]);
  end;
  SuiteSetLang(slPtBR);
  { o texto cai na divisa de um bloco de leitura }
  with TStringList.Create do
  try
    Text := StringOfChar('x', 1 shl 20 - 5) + 'MNote2.OpenFiles';
    SaveToFile(Dir + 'novo.bin');
    Text := StringOfChar('x', 1 shl 20 + 9) + 'MNote2.OpenFile';
    SaveToFile(Dir + 'velho.bin');
  finally
    Free;
  end;
  Check(MNote2HandsOver(Dir + 'novo.bin') and not MNote2HandsOver(Dir + 'velho.bin') and not MNote2HandsOver(Dir + 'falta.bin'),
    'so avisa quando o MNote2 encerra o outro');

  J.Free;
  WriteLn('test_script_link: ', Passed, ' passaram, ', Failed, ' falharam');
  if Failed > 0 then Halt(1);
end.
