unit multisuite_taskresult;

{ MultiSuite - volta da execucao para o MultiProject.

  O MultiProject abre o MultiCNC com --file <artefato> --task <artefato>.task.json.
  Quando a maquina termina, para ou da erro, o MultiCNC grava
  <artefato>.result.json ao lado do artefato:

    { "format": "MultiSuite.TaskResult", "schema_version": 1,
      "app": "MultiCNC", "task": "T-0020", "artifact": "carcaca.gcode",
      "sha1": "<sha1 do arquivo executado>", "status": "done",
      "machine": "Ender-3", "started": "2026-12-19T15:00:00",
      "finished": "2026-12-19T16:10:00", "message": "..." }

  status: "done" (maquina confirmou todas as linhas), "stopped" (parado pelo
  operador), "failed" (erro), "sent" (arquivo entregue a uma impressora de
  resina que imprime sozinha: pendrive ou Wi-Fi).

  O MultiProject le o resultado ao conferir os artefatos. So considera o
  resultado quando o sha1 bate com o artefato atual: um arquivo trocado depois
  da execucao nao herda a execucao antiga. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils;

type
  TSuiteTaskResult = record
    App, Task, Artifact, Sha1, Status, Machine, Message: string;
    Started, Finished: TDateTime;
  end;

function SuiteTaskResultFile(const ArtifactFile: string): string;
function SuiteFileSha1(const FileName: string): string;
{ Le o id da tarefa no contexto (task.json); vazio se nao houver }
function SuiteTaskIdFromContext(const TaskFile: string): string;
{ Grava o resultado; devolve False (sem levantar) se nao conseguir }
function SuiteWriteTaskResult(const ArtifactFile, TaskFile, App, Status, Machine, Msg: string;
  Started: TDateTime; out Err: string): Boolean;
function SuiteReadTaskResult(const ArtifactFile: string; out R: TSuiteTaskResult): Boolean;
{ Texto da tarefa para pedir a uma IA (nome, descricao, especificacao tecnica e
  criterios de aceite), lido do contexto task.json; vazio se nao houver }
function SuiteTaskBrief(const TaskFile: string): string;
{ valor de um item da especificacao tecnica da tarefa (chave sem diferenciar maiusculas) }
function SuiteTaskTechValue(const TaskFile, Key: string): string;

implementation

uses {$IFDEF WINDOWS}Windows,{$ELSE}BaseUnix,{$ENDIF} fpjson, jsonparser, sha1, DateUtils;

{$IFDEF WINDOWS}
const
  MOVEFILE_WRITE_THROUGH = 8;   { falta na unidade Windows do FPC 3.2.2 }
{$ENDIF}

var
  GResultTmpSeq: LongInt = 0;

function SuiteTaskResultFile(const ArtifactFile: string): string;
begin
  Result := ArtifactFile + '.result.json';
end;

function SuiteFileSha1(const FileName: string): string;
begin
  Result := '';
  if FileExists(FileName) then Result := LowerCase(SHA1Print(SHA1File(FileName)));
end;

function IsoOf(D: TDateTime): string;
begin
  if D <= 0 then Exit('');
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D);
end;

function DateOf(const S: string): TDateTime;
begin
  if not TryISO8601ToDate(S, Result, False) then Result := 0;
end;

function SuiteTaskIdFromContext(const TaskFile: string): string;
var L: TStringList; J: TJSONData;
begin
  Result := '';
  if (TaskFile = '') or not FileExists(TaskFile) then Exit;
  L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(TaskFile);
      J := GetJSON(L.Text);
      if J is TJSONObject then Result := TJSONObject(J).Get('task', '');
    except
      Result := '';
    end;
  finally
    J.Free; L.Free;
  end;
end;

function SuiteWriteTaskResult(const ArtifactFile, TaskFile, App, Status, Machine, Msg: string;
  Started: TDateTime; out Err: string): Boolean;
var O: TJSONObject; L: TStringList; Tmp, FN: string; Replaced: Boolean;
begin
  Result := False; Err := '';
  if ArtifactFile = '' then begin Err := 'sem artefato'; Exit; end;
  FN := SuiteTaskResultFile(ArtifactFile);
  O := TJSONObject.Create;
  L := TStringList.Create;
  Tmp := FN + '.' + IntToStr(GetProcessID) + '.' + IntToStr(InterlockedIncrement(GResultTmpSeq)) + '.tmp';
  Replaced := False;
  try
    try
      O.Add('format', 'MultiSuite.TaskResult');
      O.Add('schema_version', 1);
      O.Add('app', App);
      O.Add('task', SuiteTaskIdFromContext(TaskFile));
      O.Add('artifact', ExtractFileName(ArtifactFile));
      O.Add('sha1', SuiteFileSha1(ArtifactFile));
      O.Add('status', Status);
      O.Add('machine', Machine);
      O.Add('started', IsoOf(Started));
      O.Add('finished', IsoOf(Now));
      O.Add('message', Msg);
      L.Text := O.FormatJSON;
      L.SaveToFile(Tmp);
      {$IFDEF WINDOWS}
      Replaced := MoveFileExW(PWideChar(UTF8Decode(Tmp)), PWideChar(UTF8Decode(FN)),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
      if not Replaced then Err := 'nao foi possivel gravar ' + FN + ': ' + SysErrorMessage(GetLastError);
      {$ELSE}
      Replaced := fpRename(Tmp, FN) = 0;
      if not Replaced then Err := 'nao foi possivel gravar ' + FN;
      {$ENDIF}
      Result := Replaced;
    except
      on E: Exception do Err := E.Message;
    end;
  finally
    if (not Replaced) and FileExists(Tmp) then SysUtils.DeleteFile(Tmp);
    L.Free; O.Free;
  end;
end;

function SuiteReadTaskResult(const ArtifactFile: string; out R: TSuiteTaskResult): Boolean;
var L: TStringList; J: TJSONData; O: TJSONObject; FN: string;
begin
  Result := False;
  R := Default(TSuiteTaskResult);
  FN := SuiteTaskResultFile(ArtifactFile);
  if not FileExists(FN) then Exit;
  L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(FN);
      J := GetJSON(L.Text);
      if not (J is TJSONObject) then Exit;
      O := TJSONObject(J);
      if (O.Get('format', '') <> 'MultiSuite.TaskResult') or (O.Get('schema_version', 0) <> 1) then Exit;
      R.App := O.Get('app', ''); R.Task := O.Get('task', ''); R.Artifact := O.Get('artifact', '');
      R.Sha1 := O.Get('sha1', ''); R.Status := O.Get('status', ''); R.Machine := O.Get('machine', '');
      R.Message := O.Get('message', '');
      R.Started := DateOf(O.Get('started', '')); R.Finished := DateOf(O.Get('finished', ''));
      Result := R.Status <> '';
    except
      Result := False;
    end;
  finally
    J.Free; L.Free;
  end;
end;

function SuiteTaskBrief(const TaskFile: string): string;
var L: TStringList; J: TJSONData; O, Spec, It: TJSONObject; A: TJSONArray; I: Integer; S, V: string;
begin
  Result := '';
  if (TaskFile = '') or not FileExists(TaskFile) then Exit;
  L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(TaskFile);
      J := GetJSON(L.Text);
      if not (J is TJSONObject) then Exit;
      O := TJSONObject(J);
      if O.Get('format', '') <> 'MultiProject.Task' then Exit;
      S := Trim(O.Get('name', ''));
      V := Trim(O.Get('long', ''));
      if V = '' then V := Trim(O.Get('short', ''));
      if V <> '' then S := S + '. ' + V;
      Spec := O.Get('tech_spec', TJSONObject(nil));
      if Spec <> nil then
      begin
        A := Spec.Get('items', TJSONArray(nil));
        if A <> nil then
          for I := 0 to A.Count - 1 do
            if A.Items[I] is TJSONObject then
            begin
              It := A.Objects[I];
              S := S + '. ' + It.Get('key', '') + ': ' + Trim(It.Get('value', '') + ' ' + It.Get('unit', ''));
            end;
        V := Trim(Spec.Get('text', ''));
        if V <> '' then S := S + '. ' + V;
      end;
      A := O.Get('func_spec', TJSONArray(nil));
      if A <> nil then
        for I := 0 to A.Count - 1 do
          if A.Items[I] is TJSONObject then S := S + '. Requisito: ' + A.Objects[I].Get('text', '');
      Result := Trim(S);
    except
      Result := '';
    end;
  finally
    J.Free; L.Free;
  end;
end;

function SuiteTaskTechValue(const TaskFile, Key: string): string;
var L: TStringList; J: TJSONData; O, Spec: TJSONObject; A: TJSONArray; I: Integer;
begin
  Result := '';
  if (TaskFile = '') or not FileExists(TaskFile) then Exit;
  L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(TaskFile); J := GetJSON(L.Text);
      if not (J is TJSONObject) then Exit;
      O := TJSONObject(J);
      if O.Get('format', '') <> 'MultiProject.Task' then Exit;
      Spec := O.Get('tech_spec', TJSONObject(nil)); if Spec = nil then Exit;
      A := Spec.Get('items', TJSONArray(nil)); if A = nil then Exit;
      for I := 0 to A.Count - 1 do
        if (A.Items[I] is TJSONObject) and SameText(Trim(A.Objects[I].Get('key', '')), Key) then
          Exit(Trim(A.Objects[I].Get('value', '')));
    except
      Result := '';
    end;
  finally
    J.Free; L.Free;
  end;
end;

end.
