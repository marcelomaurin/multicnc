unit multiproject_refs;

{ Imagens e referencias do projeto (MA05): a copia do arquivo ao lado do .mproj,
  a conferencia pelo SHA-256 e as decisoes da pessoa, cada uma num passo de
  desfazer. O registro e o TAIReferenceLog, da biblioteca CHATGPT. Sem tela.

  O .mproj guarda so o caminho relativo: mudar a pasta do projeto de lugar nao
  perde imagem. Projeto ainda sem arquivo guarda na pasta de rascunhos, e o
  primeiro Salvar traz a copia para junto dele. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aireferencelog, aichattranscript, multiproject_types, multiproject_document;

const
  PJ_REF_MAX_BYTES = 20 * 1024 * 1024;
  PJ_REF_FOLDER = 'referencias';

type
  TPJRefFile = (rfNone, rfOk, rfMissing, rfChanged);

{ caminho completo da imagem; '' se nao for imagem ou se o caminho sair da pasta do projeto }
function PJRefFile(P: TPJProject; const AProjectFile: string; I: Integer): string;
{ le o arquivo inteiro para conferir }
function PJRefState(P: TPJProject; const AProjectFile: string; I: Integer): TPJRefFile;
{ copia a imagem e registra, ligada a fala ATurn; '' com o motivo }
function PJAddImage(P: TPJProject; const AProjectFile, ASource, ATitle: string; ATurn: Integer; out Err: string): string;
{ a pessoa mandou imagens, com ou sem texto: a fala e as imagens num passo so.
  Devolve quantas entraram }
function PJAddImages(P: TPJProject; const AProjectFile, AText: string; const AFiles, ATitles: TPJStrings; out Err: string): Integer;
{ "https://... comentario": devolve o endereco e o resto }
function PJSplitAddress(const AText: string; out AAddress, ARest: string): Boolean;
function PJAddAddress(P: TPJProject; const AText: string; out Err: string): string;
function PJDecideRef(P: TPJProject; const AId: string; AState: TAIReferenceState; const ANote: string; out Err: string): Boolean;
{ escolhe uma das opcoes mostradas juntas, com ou sem mudanca; as outras ficam descartadas }
function PJChooseRef(P: TPJProject; const AId, AChange: string; out Err: string): Boolean;
{ nenhuma das opcoes serve }
function PJRejectChoice(P: TPJProject; const AChoice: string; out Err: string): Boolean;
{ desenhos prontos das opcoes, um passo so; devolve quantos entraram. Opcao que ja
  foi decidida enquanto desenhava fica como esta }
function PJIllustrate(P: TPJProject; const AProjectFile: string; const AIds, AFiles: TPJStrings; ACount: Integer; out Err: string): Integer;
{ volta a perguntar; a opcao de um grupo traz o grupo inteiro }
procedure PJReopenRef(P: TPJProject; const AId: string);
{ a pessoa mostrou onde esta o arquivo; arquivo diferente volta a perguntar }
function PJLocateRef(P: TPJProject; const AProjectFile, AId, ASource: string; out Err: string): Boolean;
{ ao salvar noutro lugar: traz as imagens para junto do arquivo novo.
  Devolve quantas nao foram achadas }
function PJBringRefs(P: TPJProject; const AOldFile, ANewFile: string): Integer;
{ as que valem, uma por linha }
function PJRefsText(P: TPJProject): string;
function PJDraftFolder: string;

implementation

uses aisha256, multisuite_paths, multiproject_docstore, multiproject_conflicts, multiproject_lang;

function PJDraftFolder: string;
begin
  Result := SuiteConfigDir + 'multiproject_rascunhos' + PathDelim;
end;

{ o arquivo do projeto, ou um de mentira na pasta de rascunhos }
function Anchor(const AProjectFile: string): string;
begin
  if AProjectFile <> '' then Exit(ExpandFileName(AProjectFile));
  ForceDirectories(PJDraftFolder);
  Result := PJDraftFolder + 'rascunho.mproj';
end;

function Under(const AFile, AFolder: string): Boolean;
begin
  Result := Pos(IncludeTrailingPathDelimiter(ExpandFileName(AFolder)), ExpandFileName(AFile)) = 1;
end;

{ dentro da pasta do projeto, relativo e com /; no rascunho, completo }
function Stored(const AFile, AProjectFile: string): string;
begin
  Result := AFile;
  if AProjectFile <> '' then Result := ExtractRelativePath(ExtractFilePath(ExpandFileName(AProjectFile)), AFile);
  Result := StringReplace(Result, '\', '/', [rfReplaceAll]);
end;

function PJRefFile(P: TPJProject; const AProjectFile: string; I: Integer): string;
var S, Base: string;
begin
  Result := '';
  if P.Refs[I].Kind <> arkImage then Exit;
  S := SetDirSeparators(P.Refs[I].Location);
  { o caminho vem de um arquivo que pode ser de outra pessoa: so vale dentro do
    projeto ou dos rascunhos. Um \\servidor\x seria aberto so de mostrar }
  if (S = '') or (Copy(S, 1, 2) = '\\') or (Copy(S, 1, 2) = '//') then Exit;
  if (S[1] in ['/', '\']) or (ExtractFileDrive(S) <> '') then
  begin
    if Under(S, PJDraftFolder) then Result := ExpandFileName(S);
    Exit;
  end;
  if AProjectFile = '' then Exit;
  Base := ExtractFilePath(ExpandFileName(AProjectFile));
  if Under(Base + S, Base) then Result := ExpandFileName(Base + S);
end;

function PJRefState(P: TPJProject; const AProjectFile: string; I: Integer): TPJRefFile;
var F: string;
begin
  if P.Refs[I].Kind <> arkImage then Exit(rfNone);
  F := PJRefFile(P, AProjectFile, I);
  if (F = '') or not FileExists(F) then Exit(rfMissing);
  if AISha256File(F) = P.Refs[I].Hash then Result := rfOk else Result := rfChanged;
end;

function FileBytes(const AFile: string): Int64;
var R: TSearchRec;
begin
  Result := -1;
  if FindFirst(AFile, faAnyFile, R) = 0 then begin Result := R.Size; FindClose(R); end;
end;

{ copia conferida; '' com o motivo }
function CopyIn(P: TPJProject; const AProjectFile, ASource: string; out Err: string): string;
begin
  Result := ''; Err := '';
  if not FileExists(ASource) then begin Err := Format(PJT('Não achei o arquivo: %s'), [ExtractFileName(ASource)]); Exit; end;
  if FileBytes(ASource) > PJ_REF_MAX_BYTES then
  begin Err := Format(PJT('%s passa de 20 MB. Envie uma cópia menor.'), [ExtractFileName(ASource)]); Exit; end;
  try
    Result := PJStoreDocument(P, PJ_REF_FOLDER, Anchor(AProjectFile), ASource);
  except
    on E: Exception do Err := Format(PJT('Não foi possível guardar a imagem: %s'), [E.Message]);
  end;
end;

function PJAddImage(P: TPJProject; const AProjectFile, ASource, ATitle: string; ATurn: Integer; out Err: string): string;
var R: TAIReference; F: string;
begin
  Result := '';
  P.BeginChange('Guardar imagem');
  try
    F := CopyIn(P, AProjectFile, ASource, Err);
    if F = '' then Exit;
    R := AIReference(arkImage, arfPerson, ATitle);
    R.Location := Stored(F, AProjectFile); R.Hash := AISha256File(F); R.Turn := ATurn;
    Result := P.Refs.Add(R, Now, Err);
  finally
    P.EndChange;
  end;
end;

function PJAddImages(P: TPJProject; const AProjectFile, AText: string; const AFiles, ATitles: TPJStrings; out Err: string): Integer;
var I, Turn: Integer; S, E: string;
begin
  Result := 0; Err := '';
  P.BeginChange('Guardar imagem');
  try
    { a fala so entra se alguma imagem entrou }
    Turn := P.Conversation.Count;
    for I := 0 to High(AFiles) do
      if PJAddImage(P, AProjectFile, AFiles[I], ATitles[I], Turn, E) <> '' then Inc(Result) else if Err = '' then Err := E;
    if Result = 0 then Exit;
    S := Trim(AText);
    if S = '' then
    begin
      for E in ATitles do begin if S <> '' then S := S + ', '; S := S + E; end;
      S := Format(PJT('Imagem: %s'), [S]);
    end;
    P.Conversation.Add(acrUser, S, Now);
  finally
    P.EndChange;
  end;
end;

function PJSplitAddress(const AText: string; out AAddress, ARest: string): Boolean;
var S: string; N: Integer;
begin
  S := Trim(AText); N := 1;
  while (N <= Length(S)) and (S[N] > ' ') do Inc(N);
  AAddress := Copy(S, 1, N - 1); ARest := Trim(Copy(S, N, MaxInt));
  Result := AIIsWebAddress(AAddress);
end;

function PJAddAddress(P: TPJProject; const AText: string; out Err: string): string;
var R: TAIReference; A, Rest, T: string; N: Integer;
begin
  Result := ''; Err := '';
  if not PJSplitAddress(AText, A, Rest) then begin Err := PJT('Este endereço não abre no navegador.'); Exit; end;
  { nome: o site, sem o esquema }
  T := Copy(A, Pos('//', A) + 2, MaxInt);
  N := Pos('/', T);
  if N > 0 then SetLength(T, N - 1);
  R := AIReference(arkLink, arfWeb, T);
  R.Location := A; R.Turn := P.Conversation.Count;
  P.BeginChange('Guardar endereço');
  try
    Result := P.Refs.Add(R, Now, Err);
    if Result <> '' then P.Conversation.Add(acrUser, Trim(AText), Now);
  finally
    P.EndChange;
  end;
end;

function PJDecideRef(P: TPJProject; const AId: string; AState: TAIReferenceState; const ANote: string; out Err: string): Boolean;
begin
  P.BeginChange('Decidir referência');
  try
    Result := P.Refs.Decide(AId, AState, ANote, Now, Err);
    if Result then PJCheckConflicts(P);
  finally P.EndChange; end;
end;

function PJChooseRef(P: TPJProject; const AId, AChange: string; out Err: string): Boolean;
var I, K: Integer; E: string;
begin
  Result := False;
  K := P.Refs.IndexOf(AId);
  if K < 0 then begin Err := AId; Exit; end;
  P.BeginChange('Decidir referência');
  try
    if AChange = '' then Result := P.Refs.Decide(AId, arsConfirmed, '', Now, Err)
    else Result := P.Refs.Decide(AId, arsChanged, AChange, Now, Err);
    if Result and (P.Refs[K].Choice <> '') then
      for I := 0 to P.Refs.Count - 1 do
        if (I <> K) and SameText(P.Refs[I].Choice, P.Refs[K].Choice) then
          P.Refs.Decide(P.Refs[I].Id, arsRejected, Format(PJT('Escolhida outra: %s'), [P.Refs[K].Title]), Now, E);
    if Result then PJCheckConflicts(P);
  finally
    P.EndChange;
  end;
end;

function PJRejectChoice(P: TPJProject; const AChoice: string; out Err: string): Boolean;
var I: Integer;
begin
  Result := False; Err := '';
  P.BeginChange('Decidir referência');
  try
    for I := 0 to P.Refs.Count - 1 do
      if (AChoice <> '') and SameText(P.Refs[I].Choice, AChoice) then
        Result := P.Refs.Decide(P.Refs[I].Id, arsRejected, PJT('Nenhum destes'), Now, Err);
  finally
    P.EndChange;
  end;
end;

procedure PJReopenRef(P: TPJProject; const AId: string);
var I, K: Integer;
begin
  K := P.Refs.IndexOf(AId);
  if K < 0 then Exit;
  P.BeginChange('Rever referência');
  try
    P.Refs.Reopen(AId);
    if P.Refs[K].Choice <> '' then
      for I := 0 to P.Refs.Count - 1 do if SameText(P.Refs[I].Choice, P.Refs[K].Choice) then P.Refs.Reopen(P.Refs[I].Id);
    PJCheckConflicts(P);
  finally
    P.EndChange;
  end;
end;

function PJIllustrate(P: TPJProject; const AProjectFile: string; const AIds, AFiles: TPJStrings; ACount: Integer; out Err: string): Integer;
var I, K: Integer; F: string;
begin
  Result := 0; Err := '';
  P.BeginChange('Desenhar opções');
  try
    for I := 0 to ACount - 1 do
    begin
      K := P.Refs.IndexOf(AIds[I]);
      if (K < 0) or (P.Refs[K].State <> arsShown) then Continue;
      F := CopyIn(P, AProjectFile, AFiles[I], Err);
      if F = '' then Exit;
      if P.Refs.Illustrate(AIds[I], Stored(F, AProjectFile), AISha256File(F)) then Inc(Result);
    end;
  finally
    P.EndChange;
  end;
end;

function PJLocateRef(P: TPJProject; const AProjectFile, AId, ASource: string; out Err: string): Boolean;
var F, H: string; K: Integer;
begin
  Result := False;
  K := P.Refs.IndexOf(AId);
  if K < 0 then begin Err := AId; Exit; end;
  P.BeginChange('Localizar imagem');
  try
    F := CopyIn(P, AProjectFile, ASource, Err);
    if F = '' then Exit;
    H := AISha256File(F);
    { outra imagem: o que a pessoa disse era da anterior }
    if H <> P.Refs[K].Hash then P.Refs.Reopen(AId);
    Result := P.Refs.SetFile(AId, Stored(F, AProjectFile), H);
  finally
    P.EndChange;
  end;
end;

function PJBringRefs(P: TPJProject; const AOldFile, ANewFile: string): Integer;
var I: Integer; F, N, Err: string; Same: Boolean;
begin
  Result := 0;
  Same := (AOldFile <> '') and (ExtractFilePath(ExpandFileName(AOldFile)) = ExtractFilePath(ExpandFileName(ANewFile)));
  for I := 0 to P.Refs.Count - 1 do
  begin
    if P.Refs[I].Kind <> arkImage then Continue;
    if Same and not Under(PJRefFile(P, AOldFile, I), PJDraftFolder) then Continue;
    F := PJRefFile(P, AOldFile, I);
    N := '';
    if F <> '' then N := CopyIn(P, ANewFile, F, Err);
    if N = '' then Inc(Result)
    { o SHA-256 fica o de antes: se o arquivo tinha mudado, continua a aparecer }
    else P.Refs.SetFile(P.Refs[I].Id, Stored(N, ANewFile), P.Refs[I].Hash);
  end;
end;

function PJRefsText(P: TPJProject): string;
var I: Integer; S: string;
begin
  Result := '';
  for I := 0 to P.Refs.Count - 1 do
    if P.Refs.InUse(I) then
    begin
      S := P.Refs[I].Note;
      if S = '' then S := P.Refs[I].Detail;
      if S <> '' then S := ': ' + S;
      Result := Result + LineEnding + '• ' + P.Refs[I].Id + ' ' + P.Refs[I].Title + S;
    end;
  Result := Trim(Result);
end;

end.
