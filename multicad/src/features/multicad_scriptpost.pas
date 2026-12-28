unit multicad_scriptpost;

{ O caminho entre o script que o MNote2 mandou rodar e a janela do MultiCAD.

  O MNote2 chama "multicad --script ...". Esse processo monta a peca do zero,
  sozinho: script com defeito nao derruba a janela onde a pessoa trabalha.
  Pronta a peca, ele deixa um aviso numa pasta da propria pessoa, e uma janela
  aberta que esteja livre a mostra. Sem janela livre, abre-se outra.

    show-<pid>-<hora>.json    { "format": ..., "piece": "<arquivo .mcad>" }

  Pega o aviso quem conseguir trocar o nome dele: nunca duas janelas, e nunca
  uma janela e o processo do script. Nao ha rede nem porta aberta.
  So FCL: sem tela e sem temporizador. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils;

type
  TCadShownBy = (csbNone, csbOpenWindow, csbNewWindow);

const
  CAD_SHOWN_NAMES: array[TCadShownBy] of string = ('', 'open_window', 'new_window');
  { depois disto, uma janela livre com outra peca tambem pode mostrar }
  CAD_POST_YIELD_MS = 600;
  CAD_POST_WAIT_MS = 3000;

{ pasta dos avisos; vazia quando nao da para usar }
function CadPostDir: string;
{ Mostra a peca: numa janela aberta e livre ou, sem ela, numa nova. }
function CadShowPiece(const APiece: string): TCadShownBy;
{ Do lado da janela: ha peca para mostrar? AMine e a peca que ela ja mostra. }
function CadTakePiece(const AMine: string; out APiece: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF} DateUtils, Process, fpjson, jsonparser;

const
  POST_FORMAT = 'MultiCAD.ShowPiece';

{$IFDEF WINDOWS}
function AllowSetForegroundWindow(AProcess: DWORD): BOOL; stdcall; external 'user32.dll';
{$ENDIF}

function CadPostDir: string;
var
  Base: string;
begin
  Base := SysUtils.GetEnvironmentVariable('MULTISUITE_CONFIG_DIR');
  if Base = '' then
    Base := {$IFDEF WINDOWS}SysUtils.GetEnvironmentVariable('LOCALAPPDATA'){$ELSE}GetUserDir + '.config'{$ENDIF};
  if Base = '' then Exit('');
  Result := IncludeTrailingPathDelimiter(ExpandFileName(Base)) + 'multicad' + PathDelim + 'mostrar' + PathDelim;
  if not ForceDirectories(Result) then Result := '';
end;

{ idade em ms pelo nome, e nao pela data do arquivo, que so tem segundos }
function PostAge(const AName: string): Int64;
var
  S: string;
begin
  S := ChangeFileExt(ExtractFileName(AName), '');
  Delete(S, 1, LastDelimiter('-', S));
  Result := DateTimeToUnix(Now) * 1000 + MilliSecondOf(Now) - StrToInt64Def(S, 0);
end;

procedure NewWindow(const APiece: string);
var
  P: TProcess;
begin
  P := TProcess.Create(nil);
  try
    { quem chamou espera este processo acabar: a janela nova nao pode herdar
      a saida dele, senao o MNote2 ficaria preso ate ela fechar }
    P.InheritHandles := False;
    {$IFDEF WINDOWS}
    P.Executable := ParamStr(0);
    {$ELSE}
    P.Executable := '/bin/sh';
    P.Parameters.Add('-c');
    P.Parameters.Add('"$0" "$@" </dev/null >/dev/null 2>&1 &');
    P.Parameters.Add(ExpandFileName(ParamStr(0)));
    {$ENDIF}
    P.Parameters.Add('--file');
    P.Parameters.Add(APiece);
    P.Execute;
    {$IFNDEF WINDOWS}P.WaitOnExit;{$ENDIF}
  finally
    P.Free;
  end;
end;

function WritePost(const ADir, APiece: string): string;
var
  O: TJSONObject;
  L: TStringList;
  T: TDateTime;
  Tmp: string;
begin
  T := Now;
  Result := ADir + 'show-' + IntToStr(GetProcessID) + '-' + IntToStr(DateTimeToUnix(T) * 1000 + MilliSecondOf(T)) + '.json';
  Tmp := ChangeFileExt(Result, '.tmp');
  O := TJSONObject.Create;
  L := TStringList.Create;
  try
    O.Add('format', POST_FORMAT);
    O.Add('piece', APiece);
    L.Text := O.AsJSON;
    L.SaveToFile(Tmp);
    if not RenameFile(Tmp, Result) then Result := '';
  finally
    L.Free;
    O.Free;
  end;
end;

function CadShowPiece(const APiece: string): TCadShownBy;
var
  Dir, Post, Back: string;
  Limit: QWord;
begin
  Result := csbNone;
  if not FileExists(APiece) then Exit;
  Post := '';
  Dir := CadPostDir;
  if Dir <> '' then
    try
      {$IFDEF WINDOWS}AllowSetForegroundWindow(DWORD(-1));{$ENDIF}
      Post := WritePost(Dir, APiece);
    except
      Post := '';
    end;
  if Post <> '' then
  begin
    Limit := GetTickCount64 + CAD_POST_WAIT_MS;
    while FileExists(Post) and (GetTickCount64 < Limit) do Sleep(40);
    { ninguem pegou: tira o aviso, ou perde a corrida para uma janela }
    Back := ChangeFileExt(Post, '.back');
    if not RenameFile(Post, Back) then Exit(csbOpenWindow);
    SysUtils.DeleteFile(Back);
  end;
  NewWindow(APiece);
  Result := csbNewWindow;
end;

function ReadPost(const AFile: string): string;
var
  L: TStringList;
  D: TJSONData;
begin
  Result := '';
  D := nil;
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(AFile);
      D := GetJSON(L.Text);
      if (D is TJSONObject) and (TJSONObject(D).Get('format', '') = POST_FORMAT) then
        Result := TJSONObject(D).Get('piece', '');
    except
      Result := '';
    end;
  finally
    D.Free;
    L.Free;
  end;
  if not SameText(ExtractFileExt(Result), '.mcad') or not FileExists(Result) then Result := '';
end;

function CadTakePiece(const AMine: string; out APiece: string): Boolean;
var
  Dir, Name, Claim, Piece: string;
  R: TSearchRec;
  Names: TStringList;
  Age: Int64;
  I: Integer;
begin
  Result := False;
  APiece := '';
  Dir := CadPostDir;
  if Dir = '' then Exit;
  Names := TStringList.Create;
  try
    if SysUtils.FindFirst(Dir + 'show-*.json', faAnyFile, R) = 0 then
    begin
      repeat Names.Add(R.Name) until SysUtils.FindNext(R) <> 0;
      SysUtils.FindClose(R);
    end;
    for I := 0 to Names.Count - 1 do
    begin
      Name := Dir + Names[I];
      Age := PostAge(Name);
      { quem deixou este ja desistiu, ou foi encerrado: a peca nao aparece de surpresa }
      if (Age > 2 * CAD_POST_WAIT_MS) or (Age < -CAD_POST_WAIT_MS) then
      begin
        SysUtils.DeleteFile(Name);
        Continue;
      end;
      Piece := ReadPost(Name);
      if Piece = '' then Continue;
      { a janela que ja mostra esta peca tem a preferencia }
      if (AMine = '') or not SameFileName(ExpandFileName(AMine), ExpandFileName(Piece)) then
        if Age < CAD_POST_YIELD_MS then Continue;
      Claim := ChangeFileExt(Name, '.' + IntToStr(GetProcessID));
      if not RenameFile(Name, Claim) then Continue;
      SysUtils.DeleteFile(Claim);
      APiece := Piece;
      Exit(True);
    end;
  finally
    Names.Free;
  end;
end;

end.
