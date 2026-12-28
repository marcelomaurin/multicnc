unit multicad_script_ui;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, Menus;
{ Menu "Script": quem escreve e manda rodar e o MNote2; o MultiCAD o abre com o
  script e mostra a peca que ele rodar (multicad_scriptlink). }
procedure AddCadScriptMenu(AMenu:TMainMenu);
{ abre um script no MNote2 }
procedure CadEditScript(const ASource,AFile:string);
var
  { mostra o painel do script (multicad_scriptpanel), com este pedido ja escrito }
  CadScriptAIOpen:procedure(const AText:string) of object=nil;
{ MNote2 a usar; vazio se nao foi achado }
function FindMNote2:string;
{ Antes do commit 52ff36a (2.87), o MNote2 encerra o que ja estiver aberto quando outro comeca, sem
  salvar: por isso o MultiCAD pergunta antes de abri-lo de novo. Depois dela, ele
  entrega o script ao que ja esta aberto, e nao ha o que perguntar. }
function MNote2Running:Boolean;
function MNote2HandsOver(const Exe:string):Boolean;
implementation
uses {$IFDEF WINDOWS}Windows,JwaTlHelp32,{$ELSE}BaseUnix,{$ENDIF} SysUtils, IniFiles, Dialogs, Controls, Process, multicad_i18n, multicad_diagnostics;
type
  TCadScriptMenu=class(TComponent)
    procedure OpenClick(Sender:TObject);
    procedure NewClick(Sender:TObject);
    procedure AIClick(Sender:TObject);
  private
    function SaveNew(const Source:string; out FileName:string):Boolean;
    function Editor:string;
    procedure LaunchEditor(const Exe,FileName:string);
  end;
const
  NEW_SCRIPT=
    '{ Medidas em mm. No MNote2, mande executar: a peça aparece no MultiCAD. }'+LineEnding+
    'begin'+LineEnding+
    '  EsbocoPlano(''superior'');'+LineEnding+
    '  Retangulo(0, 0, 40, 20);'+LineEnding+
    '  Extrudar(10);'+LineEnding+
    'end.';
  MNOTE_NAME='MNote2'{$IFDEF WINDOWS}+'.exe'{$ENDIF};
procedure Fail(const S:string);
begin CadMessageDlg(S,mtError,[mbOK],0);end;
function ScriptIni:string;
begin
  Result:=SysUtils.GetEnvironmentVariable('MULTISUITE_CONFIG_DIR');
  if Result='' then Result:=GetAppConfigDir(False);
  Result:=IncludeTrailingPathDelimiter(ExpandFileName(Result))+'multicad_script.ini';
end;
function SavedMNote2:string;
var I:TIniFile;
begin
  Result:='';
  if not FileExists(ScriptIni) then Exit;
  I:=TIniFile.Create(ScriptIni);
  try Result:=I.ReadString('MNote2','exe','');finally I.Free;end;
end;
function FindMNote2:string;
var Home:string;
  function Found(const S:string):Boolean;
  begin Result:=(S<>'') and FileExists(S);if Result then FindMNote2:=ExpandFileName(S);end;
begin
  Result:='';
  Home:=IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  if Found(SysUtils.GetEnvironmentVariable('MULTICAD_MNOTE2_EXE')) then Exit;
  if Found(SavedMNote2) then Exit;
  { instalado junto }
  if Found(Home+MNOTE_NAME) then Exit;
  { multicnc/bin, com o repositorio do MNote2 ao lado }
  if Found(Home+SetDirSeparators('../../MNote2/src/')+MNOTE_NAME) then Exit;
  if Found(Home+SetDirSeparators('../../MNote2/bin/')+MNOTE_NAME) then Exit;
  { instalador proprio do MNote2 }
  {$IFDEF WINDOWS}
  if Found(SysUtils.GetEnvironmentVariable('ProgramFiles(x86)')+'\MNote2\'+MNOTE_NAME) then Exit;
  {$ENDIF}
end;
function MNote2Running:Boolean;
{$IFDEF WINDOWS}
var H:THandle; E:TProcessEntry32W;
begin
  Result:=False;
  H:=CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS,0);
  if H=INVALID_HANDLE_VALUE then Exit;
  try
    E:=Default(TProcessEntry32W);E.dwSize:=SizeOf(E);
    if Process32FirstW(H,E) then
      repeat Result:=SameText(UTF8Encode(UnicodeString(PWideChar(@E.szExeFile[0]))),MNOTE_NAME);
      until Result or not Process32NextW(H,E);
  finally CloseHandle(H);end;
end;
{$ELSE}
var R:TSearchRec;
begin
  Result:=False;
  if FindFirst('/proc/*',faDirectory,R)<>0 then Exit;
  try
    repeat Result:=(StrToIntDef(R.Name,0)>0) and SameText(ExtractFileName(fpReadLink('/proc/'+R.Name+'/exe')),MNOTE_NAME);
    until Result or (FindNext(R)<>0);
  finally FindClose(R);end;
end;
{$ENDIF}
{ Antes de criar o script: sem o MNote2 nao adianta escolher nome de arquivo. }
function TCadScriptMenu.Editor:string;
var D:TOpenDialog; I:TIniFile;
begin
  Result:=FindMNote2;
  if Result<>'' then Exit;
  if CadMessageDlg(CadTr('O MNote2, que edita e roda os scripts, não foi encontrado. Deseja indicar onde ele está?'),
    mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
  D:=TOpenDialog.Create(nil);
  try
    D.Title:=CadTr('Onde está o MNote2?');D.Filter:='MNote2|'+MNOTE_NAME;
    D.Options:=D.Options+[ofFileMustExist];
    if not D.Execute then Exit;
    Result:=ExpandFileName(D.FileName);
    ForceDirectories(ExtractFilePath(ScriptIni));
    I:=TIniFile.Create(ScriptIni);
    try I.WriteString('MNote2','exe',Result);finally I.Free;end;
  finally D.Free;end;
end;
{ O MNote2 que entrega o script leva este texto (mnote_single_instance.pas) }
function MNote2HandsOver(const Exe:string):Boolean;
const MARK='MNote2.OpenFiles'; BLOCK=1 shl 20;
var F:TFileStream; S:string; N,Keep:Integer;
begin
  Result:=False;
  try
    F:=TFileStream.Create(Exe,fmOpenRead or fmShareDenyNone);
    try
      SetLength(S,BLOCK+Length(MARK));Keep:=0;
      repeat
        N:=F.Read(S[Keep+1],BLOCK);
        Result:=Pos(MARK,Copy(S,1,Keep+N))>0;
        if Result or (N<=0) then Break;
        N:=Keep+N;Keep:=Length(MARK)-1;if Keep>N then Keep:=N;
        Move(S[N-Keep+1],S[1],Keep);
      until False;
    finally F.Free;end;
  except on EStreamError do Result:=False;end;
end;
procedure TCadScriptMenu.LaunchEditor(const Exe,FileName:string);
var S:string; P:TProcess; I:Integer;
begin
  if MNote2Running and not MNote2HandsOver(Exe) and (CadMessageDlg(Format(CadTr('O MNote2 já está aberto e vai fechar para abrir este script. Salve lá o que você mudou antes de continuar.'+
    ' Script: %s. Abrir agora?'),[FileName]),mtWarning,[mbYes,mbNo],0)<>mrYes) then Exit;
  P:=TProcess.Create(nil);
  try
    P.Executable:=Exe;P.InheritHandles:=False;
    P.Parameters.Add(ExpandFileName(FileName));
    for I:=1 to GetEnvironmentVariableCount do begin
      S:=GetEnvironmentString(I);
      if not SameText(Copy(S,1,19),'MNOTE_MULTICAD_EXE=') then
        P.Environment.Add(S);
    end;
    P.Environment.Add('MNOTE_MULTICAD_EXE='+ExpandFileName(ParamStr(0)));
    P.Execute;
  finally P.Free;end;
end;
function TCadScriptMenu.SaveNew(const Source:string; out FileName:string):Boolean;
var D:TSaveDialog; F:TStringList;
begin
  Result:=False; FileName:='';
  D:=TSaveDialog.Create(nil);
  try
    D.Title:=CadTr('Salvar novo script');
    D.Filter:=CadTr('Script do MultiCAD')+' (*.mcscript)|*.mcscript';
    D.DefaultExt:='mcscript';
    if not D.Execute then Exit;
    FileName:=ExpandFileName(D.FileName);
    if not SameText(ExtractFileExt(FileName),'.mcscript') then
      raise Exception.Create(CadTr('Use a extensão .mcscript.'));
    if FileExists(FileName) then raise Exception.Create(CadTr('Já existe um script com este nome. Escolha outro.'));
    F:=TStringList.Create;
    try F.Text:=Source; F.SaveToFile(FileName);finally F.Free;end;
    Result:=True;
  finally D.Free;end;
end;
procedure TCadScriptMenu.OpenClick(Sender:TObject);
var D:TOpenDialog; Exe:string;
begin
  Exe:=Editor;if Exe='' then Exit;
  D:=TOpenDialog.Create(nil);
  try
    D.Title:=CadTr('Abrir script no MNote2'); D.Filter:=CadTr('Script do MultiCAD')+' (*.mcscript)|*.mcscript';
    D.Options:=D.Options+[ofFileMustExist];
    if D.Execute then
      try LaunchEditor(Exe,D.FileName);except on E:Exception do Fail(E.Message);end;
  finally D.Free;end;
end;
procedure TCadScriptMenu.NewClick(Sender:TObject);
var Fn,Exe:string;
begin
  Exe:=Editor;if Exe='' then Exit;
  try
    if SaveNew(NEW_SCRIPT,Fn) then LaunchEditor(Exe,Fn);
  except on E:Exception do Fail(E.Message);end;
end;
procedure TCadScriptMenu.AIClick(Sender:TObject);
begin
  if Assigned(CadScriptAIOpen) then CadScriptAIOpen('');
end;
{ O arquivo ja gravado abre direto, se for o mesmo texto; senao pede um nome. }
procedure CadEditScript(const ASource,AFile:string);
var M:TCadScriptMenu; Exe,Fn:string; L:TStringList; Same:Boolean;
begin
  M:=TCadScriptMenu.Create(nil);
  try
    Exe:=M.Editor;if Exe='' then Exit;
    Same:=False;
    if (AFile<>'') and FileExists(AFile) then begin
      L:=TStringList.Create;
      try L.LoadFromFile(AFile);Same:=Trim(AdjustLineBreaks(L.Text))=Trim(AdjustLineBreaks(ASource));finally L.Free;end;
    end;
    if Same then M.LaunchEditor(Exe,AFile)
    else if M.SaveNew(ASource,Fn) then M.LaunchEditor(Exe,Fn);
  except on E:Exception do Fail(E.Message);end;
  M.Free;
end;
procedure AddCadScriptMenu(AMenu:TMainMenu);
var H:TCadScriptMenu; Root:TMenuItem;
  procedure Add(const Title:string; Event:TNotifyEvent);
  var Item:TMenuItem;
  begin Item:=TMenuItem.Create(AMenu);Item.Caption:=CadTr(Title);Item.OnClick:=Event;Root.Add(Item);end;
begin
  H:=TCadScriptMenu.Create(AMenu);
  Root:=TMenuItem.Create(AMenu);Root.Caption:='Script';AMenu.Items.Add(Root);
  Add('Novo script no MNote2...',@H.NewClick);
  Add('Abrir script no MNote2...',@H.OpenClick);
  Add('Gerar script com IA...',@H.AIClick);
end;
end.
