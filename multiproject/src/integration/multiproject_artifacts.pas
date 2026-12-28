unit multiproject_artifacts;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, multiproject_document, multiproject_types, multiproject_lang;
function PJArtifactFile(T: TPJTask; const ProjectFile: string): string;
procedure PJLinkArtifact(P: TPJProject; T: TPJTask; const ProjectFile, FileName: string);
const
  PJ_SCRIPT_EXT = '.mcscript';     // o script do MultiCAD, ao lado da peca e com o mesmo nome
{ o script que faz a peca desta tarefa, com o caminho inteiro; '' = nao ha }
function PJScriptFile(T: TPJTask; const ProjectFile: string): string;
{ guarda na tarefa onde esta o script. False = ja estava, ou o arquivo nao existe }
function PJLinkScript(P: TPJProject; T: TPJTask; const ProjectFile, FileName: string): Boolean;
function PJRefreshArtifacts(P: TPJProject; const ProjectFile: string; ForceCheck: Boolean; out Warnings: string): Boolean;
{ copia "peca.mcad" para "peca_rev_A.mcad", ao lado, quando a revisao o derrubou.
  Nunca passa por cima de um arquivo. AKept: as copias feitas agora, uma por linha }
function PJKeepRevoked(P: TPJProject; const ProjectFile: string; out AKept, AErr: string): Boolean;
implementation
uses sha1, StrUtils, multiproject_checks, multiproject_kinds, multiproject_states, multisuite_taskresult;

procedure InvalidateCriteria(T: TPJTask);
var I: Integer;
begin
  for I := 0 to High(T.FuncSpec) do
  begin
    T.FuncSpec[I].State := csPending;
    T.FuncSpec[I].Evidence := '';
  end;
end;

function InvalidateConsumers(P: TPJProject; const Id: string): string;
var IDs: TStringList; N, I: Integer; T: TPJTask;
begin
  IDs := TStringList.Create;
  try
    IDs.Add(Id); N := 0;
    while N < IDs.Count do
    begin
      for I := 0 to P.LinkCount-1 do
        { The first edge must consume the changed artifact; once invalidated,
          downstream dependencies (including release milestones) are affected. }
        if ((N > 0) or P.Links[I].Artifact) and
          SameText(P.Links[I].FromId, IDs[N]) and
          (IDs.IndexOf(P.Links[I].ToId) < 0) then IDs.Add(P.Links[I].ToId);
      Inc(N);
    end;
    for N := 1 to IDs.Count-1 do
    begin
      T := P.FindTask(IDs[N]);
      if (T <> nil) and not (T.State in [tsCancelled, tsSuggested]) then
      begin
        T.State := tsOutdated;
        InvalidateCriteria(T);
      end;
    end;
    Result := IDs.CommaText;
  finally IDs.Free; end;
end;
function PJArtifactFile(T: TPJTask; const ProjectFile: string): string;
begin
  Result := T.Artifact.Path;
  if Result = '' then Exit;
  if (ExtractFileDrive(Result) = '') and not (Result[1] in ['/', '\']) then
  begin
    if ProjectFile = '' then Exit('');
    Result := ExpandFileName(ExtractFilePath(ExpandFileName(ProjectFile)) + Result);
  end;
end;
procedure PJLinkArtifact(P: TPJProject; T: TPJTask; const ProjectFile, FileName: string);
begin
  P.BeginChange('Vincular arquivo');
  try
    T.Artifact.Tool := PJKindInfo(T.Kind).ToolName;
    if PJIsGCode(FileName) then T.Artifact.Tool := 'MultiCNC';
    T.Artifact.Path := ExtractRelativePath(ExtractFilePath(ExpandFileName(ProjectFile)), ExpandFileName(FileName));
    { Keep the previous hash until refresh so replacing a ready file invalidates consumers. }
    T.Artifact.Size := -1; T.Artifact.MTime := -1; T.Artifact.Status := 'none';
  finally P.EndChange; end;
end;
function PJScriptFile(T: TPJTask; const ProjectFile: string): string;
begin
  Result := '';
  if (T = nil) or (ProjectFile = '') or (T.Artifact.Script = '') then Exit;
  Result := StringReplace(StringReplace(T.Artifact.Script, '\', DirectorySeparator, [rfReplaceAll]), '/', DirectorySeparator, [rfReplaceAll]);
  if (ExtractFileDrive(Result) = '') and (Result[1] <> DirectorySeparator) then Result := ExpandFileName(ExtractFilePath(ExpandFileName(ProjectFile)) + Result);
end;

function PJLinkScript(P: TPJProject; T: TPJTask; const ProjectFile, FileName: string): Boolean;
var S: string;
begin
  Result := False;
  if (T = nil) or (ProjectFile = '') or (FileName = '') or not FileExists(FileName) then Exit;
  S := ExtractRelativePath(ExtractFilePath(ExpandFileName(ProjectFile)), ExpandFileName(FileName));
  if S = T.Artifact.Script then Exit;
  P.BeginChange('Vincular o script da peça');
  try T.Artifact.Script := S; finally P.EndChange; end;
  Result := True;
end;

function PJKeepRevoked(P: TPJProject; const ProjectFile: string; out AKept, AErr: string): Boolean;
var I: Integer; F, N: string; A, B: TFileStream;
begin
  AKept := ''; AErr := '';
  for I := 0 to P.Count - 1 do
  begin
    if (P[I].Artifact.RevokedHash = '') or (P[I].Artifact.RevokedHash <> P[I].Artifact.Hash) then Continue;
    F := PJArtifactFile(P[I], ProjectFile);
    if (F = '') or not FileExists(F) then Continue;
    N := ChangeFileExt(F, '') + '_rev_' + P[I].Artifact.RevokedIn + ExtractFileExt(F);
    if FileExists(N) then Continue;
    try
      A := TFileStream.Create(F, fmOpenRead or fmShareDenyNone);
      try
        B := TFileStream.Create(N, fmCreate);
        try B.CopyFrom(A, 0); finally B.Free; end;
      finally A.Free; end;
      AKept := AKept + P[I].Id + ': ' + ExtractFileName(N) + LineEnding;
    except on E: Exception do AErr := AErr + P[I].Id + ': ' + E.Message + LineEnding; end;
  end;
  Result := AErr = '';
end;
function PJRefreshArtifacts(P: TPJProject; const ProjectFile: string; ForceCheck: Boolean; out Warnings: string): Boolean;
var I: Integer; T: TPJTask; SR: TSearchRec; FN, Hash, Status, Msg, Why, At: string;
    Size, MTime: Int64; Verified, Valid, Changed, Recording: Boolean; Run: TSuiteTaskResult;
  procedure BeginUpdate;
  begin
    if Recording then Exit;
    P.BeginChange('Conferir artefatos'); Recording := True;
  end;
begin
  Result := False; Warnings := ''; Recording := False;
  if ProjectFile = '' then Exit;
  try
    for I := 0 to P.Count-1 do
    begin
      T := P[I]; FN := PJArtifactFile(T, ProjectFile);
      if FN = '' then Continue;
      { feito no MultiCAD sem pedido daqui: o script fica ao lado da peca }
      if (T.Kind = tkPart) and FileExists(ChangeFileExt(FN, PJ_SCRIPT_EXT)) and not FileExists(PJScriptFile(T, ProjectFile)) then
      begin
        BeginUpdate; T.Artifact.Script := ExtractRelativePath(ExtractFilePath(ExpandFileName(ProjectFile)), ExpandFileName(ChangeFileExt(FN, PJ_SCRIPT_EXT))); Result := True;
      end;
      Size := -1; MTime := -1; Hash := '';
      if FindFirst(FN, faAnyFile, SR) = 0 then
      begin
        if (SR.Attr and faDirectory) = 0 then begin Size := SR.Size; MTime := SR.Time; end;
        FindClose(SR);
      end;
      if ForceCheck or (Size <> T.Artifact.Size) or (MTime <> T.Artifact.MTime) then
      try
        if Size >= 0 then Hash := SHA1Print(SHA1File(FN));
        Valid := PJCheckArtifact(T.Kind, FN, Verified, Msg);
        Changed := ((T.Artifact.Hash <> '') and (Hash <> T.Artifact.Hash)) or
          ((T.Artifact.Status = 'valid') or (T.Artifact.Status = 'ready')) and
          not (Valid and Verified);
        if Changed then
        begin
          BeginUpdate;
          Result := True;
          if T.State in [tsReview, tsDone] then T.State := tsReview;
          InvalidateCriteria(T);
          Warnings := Warnings + Format(PJT('%s: arquivo alterado ou inválido; revisar sucessoras. Cadeia: %s'), [T.Id, InvalidateConsumers(P, T.Id)]) + LineEnding;
        end;
        Status := 'none';
        if Size >= 0 then Status := 'created';
        if Valid and Verified then Status := 'valid';
        if Valid and Verified and (T.State = tsDone) then Status := 'ready';
        { o mesmo arquivo que uma revisao derrubou: precisa ser feito de novo }
        if (Hash <> '') and (Hash = T.Artifact.RevokedHash) then
        begin
          Status := 'revoked'; Msg := Format(PJT('este arquivo é da revisão %s e não vale mais; faça de novo'), [T.Artifact.RevokedIn]);
        end;
        if (T.Artifact.Hash <> Hash) or (T.Artifact.Status <> Status) or
          (T.Artifact.Size <> Size) or (T.Artifact.MTime <> MTime) or
          (T.Artifact.CheckMessage <> Msg) then
        begin
          BeginUpdate;
          T.Artifact.Hash := Hash; T.Artifact.Size := Size; T.Artifact.MTime := MTime;
          T.Artifact.Status := Status; T.Artifact.CheckMessage := Msg;
          T.Artifact.CheckedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now);
          Result := True;
        end;
      except on E: Exception do
      begin
        BeginUpdate;
        if (T.Artifact.Status = 'valid') or (T.Artifact.Status = 'ready') then
        begin
          if T.State in [tsReview, tsDone] then T.State := tsReview;
          InvalidateCriteria(T);
          Warnings := Warnings + Format(PJT('Cadeia: %s'), [InvalidateConsumers(P, T.Id)]) + LineEnding;
        end;
        T.Artifact.Status := 'created'; T.Artifact.MTime := -1;
        T.Artifact.CheckMessage := E.Message; Result := True;
        Warnings := Warnings + T.Id + ': ' + E.Message + LineEnding;
      end; end;
      { volta da execucao (MultiCNC): so vale para o arquivo que foi executado }
      if SuiteReadTaskResult(FN, Run) and SameText(Run.Sha1, T.Artifact.Hash) and (T.Artifact.Hash <> '') then
      begin
        At := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Run.Finished);
        if (At <> T.Artifact.RunAt) or (Run.Status <> T.Artifact.RunStatus) then
        begin
          BeginUpdate;
          Result := True;
          T.Artifact.RunStatus := Run.Status; T.Artifact.RunAt := At; T.Artifact.RunMessage := Run.Message;
          if (Run.Status = 'done') and (T.State <> tsDone) then
          begin
            if CanSetState(P, T.Id, tsDone, Why) then
            begin
              T.State := tsDone;
              if (T.Artifact.Status = 'valid') then T.Artifact.Status := 'ready';
              Warnings := Warnings + Format(PJT('%s: concluída pela máquina %s.'), [T.Id, Run.Machine]) + LineEnding;
            end
            else
              Warnings := Warnings + Format(PJT('%s: a máquina terminou, mas a tarefa ainda não pode ser concluída: %s'), [T.Id, Why]) + LineEnding;
          end
          else if (Run.Status = 'sent') and (T.State in [tsPlanned, tsOutdated]) then
          begin
            if CanSetState(P, T.Id, tsInProgress, Why) then T.State := tsInProgress;
            Warnings := Warnings + Format(PJT('%s: arquivo entregue à impressora; conclua quando a impressão terminar.'), [T.Id]) + LineEnding;
          end
          else if (Run.Status = 'failed') or (Run.Status = 'stopped') then
            Warnings := Warnings + Format(PJT('%s: execução %s na máquina %s: %s'), [T.Id, IfThen(Run.Status = 'failed', PJT('com erro'), PJT('parada')), Run.Machine, Run.Message]) + LineEnding;
        end;
      end;
    end;
  finally if Recording then P.EndChange; end;
end;
end.
