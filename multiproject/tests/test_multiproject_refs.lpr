program test_multiproject_refs;

{ Imagens e referencias do projeto (MA05), sem tela: copia ao lado do .mproj,
  SHA-256, mudar de pasta, decisoes, desfazer, .mproj e contrato do analista.
  Usa a LCL so por causa do TAI_DOCFILESMANAGER. }

{$mode objfpc}{$H+}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Interfaces, Classes, SysUtils, aireferencelog, aisurvey, aijsonutils, multiproject_types, multiproject_document, multiproject_json,
  multiproject_analyst, multiproject_refs;

var
  Passed, Failed: Integer;
  Root: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function MakeFile(const AName, AText: string): string;
var F: TFileStream;
begin
  Result := Root + AName;
  ForceDirectories(ExtractFilePath(Result));
  F := TFileStream.Create(Result, fmCreate);
  try if AText <> '' then F.WriteBuffer(AText[1], Length(AText)); finally F.Free; end;
end;

function One(const S: string): TPJStrings;
begin
  Result := nil; SetLength(Result, 1); Result[0] := S;
end;

function Parse(P: TPJProject; const AChoices: string; out R: TPJAnalystReply; out Why: string): Boolean;
begin
  Result := PJParseAnalyst('{"format":"MultiProject.AIAnalyst","schema_version":2,"message":"Qual destes?","choices":' + AChoices + '}', R, Why, PJAnalystContext(P, 'oi'));
end;

procedure TestFiles;
var P, Q: TPJProject; Err, Src, Proj, Moved, S: string; N, I: Integer; F: TStringList;
begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    P.Name := 'Suporte'; P.Mode := pmAssisted;
    Src := MakeFile('de fora' + PathDelim + 'ação.png', 'imagem 1');
    { ainda sem arquivo: fica no rascunho }
    N := PJAddImages(P, '', 'Quero assim', One(Src), One('ação'), Err);
    Check((N = 1) and (P.Conversation.Count = 1) and (P.Conversation[0].Text = 'Quero assim') and (P.Refs[0].Turn = 0), 'fala e imagem juntas: ' + Err);
    Check((PJRefState(P, '', 0) = rfOk) and (Pos(PJDraftFolder, PJRefFile(P, '', 0)) = 1), 'no rascunho');
    P.Undo;
    Check((P.Refs.Count = 0) and (P.Conversation.Count = 0), 'um desfazer tira as duas');
    P.Redo;
    Check(P.Refs.Count = 1, 'refazer');
    { salvar traz para junto }
    Proj := Root + 'projeto' + PathDelim + 'suporte.mproj'; ForceDirectories(ExtractFilePath(Proj));
    Check(PJBringRefs(P, '', Proj) = 0, 'nada faltou');
    Check((Pos('documentos/', P.Refs[0].Location) = 1) and (Pos('\', P.Refs[0].Location) = 0) and (PJRefState(P, Proj, 0) = rfOk), 'caminho relativo: ' + P.Refs[0].Location);
    S := P.Refs[0].Location;
    Check((PJBringRefs(P, Proj, Proj) = 0) and (P.Refs[0].Location = S), 'salvar de novo nao copia');
    PJDecideRef(P, 'RF-01', arsConfirmed, 'só a forma', Err);
    SaveProjectFile(P, Proj);
    { a pasta inteira muda de lugar }
    Moved := Root + 'outro lugar';
    Check(RenameFile(Root + 'projeto', Moved), 'renomear a pasta');
    Proj := Moved + PathDelim + 'suporte.mproj';
    LoadProjectFile(Q, Proj);
    Check((Q.Refs.Count = 1) and (PJRefState(Q, Proj, 0) = rfOk) and (Q.Refs[0].Note = 'só a forma'), 'projeto movido continua achando');
    { salvar como, noutra pasta }
    ForceDirectories(Root + 'copia');
    Check((PJBringRefs(Q, Proj, Root + 'copia' + PathDelim + 'b.mproj') = 0) and (PJRefState(Q, Root + 'copia' + PathDelim + 'b.mproj', 0) = rfOk), 'salvar como leva a imagem');
    { trocada no disco }
    F := TStringList.Create; try F.Text := 'trocada'; F.SaveToFile(PJRefFile(P, Proj, 0)); finally F.Free; end;
    Check(PJRefState(P, Proj, 0) = rfChanged, 'trocar a imagem e percebido');
    DeleteFile(PJRefFile(P, Proj, 0));
    Check(PJRefState(P, Proj, 0) = rfMissing, 'sumiu');
    Check(PJLocateRef(P, Proj, 'RF-01', Src, Err) and (PJRefState(P, Proj, 0) = rfOk) and (P.Refs[0].State = arsConfirmed), 'localizar a mesma conserva a decisao: ' + Err);
    Check(PJLocateRef(P, Proj, 'RF-01', MakeFile('nova.png', 'imagem 2'), Err) and (P.Refs[0].State = arsShown), 'outra imagem volta a perguntar');
    { recusas }
    I := P.Refs.Count; N := P.Conversation.Count;
    Check((PJAddImages(P, Proj, 'x', One(Root + 'nao existe.png'), One('x'), Err) = 0) and (Err <> '') and (P.Refs.Count = I) and (P.Conversation.Count = N), 'sem arquivo nao entra nem a fala');
    Src := MakeFile('grande.png', StringOfChar('x', PJ_REF_MAX_BYTES + 1));
    Check((PJAddImages(P, Proj, '', One(Src), One('x'), Err) = 0) and (Pos('20 MB', Err) > 0), 'grande demais: ' + Err);
    DeleteFile(Src);
    { caminho que sai do projeto, vindo de um arquivo de outra pessoa }
    for S in ['../../segredo.png', '/etc/hostname', '\\servidor\x\a.png', '//servidor/x/a.png', 'documentos/../../a.png'] do
    begin
      P.Refs.SetFile('RF-01', S, '');
      Check((PJRefFile(P, Proj, 0) = '') and (PJRefState(P, Proj, 0) = rfMissing), 'nao abre fora do projeto: ' + S);
    end;
  finally P.Free; Q.Free; end;
end;

procedure TestChoices;
var P, Q: TPJProject; R: TPJAnalystReply; Wait: TPJSurveyUpdates; Err, S, T: string;
const THREE = '[{"title":"Articulado","detail":"motores escondidos"},{"title":"Reto","detail":"mais simples"},{"title":"Baixo","detail":"ocupa menos"}]';
begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    P.Mode := pmAssisted;
    Check(ProjectToJSONText(P) = StringReplace(ProjectToJSONText(P), '"references"', '', []), 'sem referencia, o arquivo e o de sempre');
    Check(not Parse(P, '[{"title":"Só um","detail":"x"}]', R, Err) and not Parse(P, '[1,2]', R, Err) and not Parse(P, '[{"title":"a"},{"title":"b"}]', R, Err), 'contrato recusa: ' + Err);
    Check(not Parse(P, '[{"title":"a","detail":"b"},{"title":"a","detail":"b"},{"title":"a","detail":"b"},{"title":"a","detail":"b"}]', R, Err), 'no maximo tres');
    Check(Parse(P, THREE, R, Err) and (Length(R.Choices) = 3), 'contrato aceita: ' + Err);
    PJApplyAnalystTurn(P, 'oi', R, Wait);
    Check((P.Refs.Count = 3) and (P.Refs[2].Choice = 'E-01') and (P.Refs[0].Source = arfAI) and (P.Refs[0].State = arsShown), 'mostradas, nada decidido');
    PJApplyAnalystTurn(P, 'e a cor?', R, Wait);
    Check(P.Refs.Count = 3, 'uma rodada por vez');
    Check(PJChooseRef(P, 'RF-02', '', Err) and (P.Refs[1].State = arsConfirmed) and (P.Refs[0].State = arsRejected) and (Pos('Reto', P.Refs[0].Note) > 0), 'e este');
    P.Undo;
    Check((P.Refs[0].State = arsShown) and (P.Refs[1].State = arsShown), 'um desfazer volta a escolha');
    Check(PJChooseRef(P, 'RF-02', 'Parecido com o 2, mas mais baixo', Err) and (P.Refs[1].State = arsChanged) and (P.Refs[2].State = arsRejected), 'parecido, mas');
    S := PJRefsText(P);
    Check((Pos('RF-02 Reto', S) > 0) and (Pos('mais baixo', S) > 0) and (Pos('Articulado', S) = 0), 'recusada fora do entendimento: ' + S);
    T := PJAnalystPrompt(P, 'x');
    Check((Pos('"rejected"', T) > 0) and (Pos('person_said', T) > 0), 'o analista sabe o que foi recusado');
    PJReopenRef(P, 'RF-02');
    Check(P.Refs.CountOf(arsShown) = 3, 'mudar traz o grupo inteiro');
    Check(PJRejectChoice(P, 'E-01', Err) and (P.Refs.CountOf(arsRejected) = 3) and (PJRefsText(P) = ''), 'nenhum destes');
    PJApplyAnalystTurn(P, 'outra', R, Wait);
    Check((P.Refs.Count = 6) and (P.Refs[3].Choice = 'E-02'), 'outra rodada');
    { endereco }
    Check(PJSplitAddress(' https://exemplo.com/braco  gostei da base ', S, T) and (S = 'https://exemplo.com/braco') and (T = 'gostei da base'), 'separa o endereco');
    Check(not PJSplitAddress('veja https://exemplo.com', S, T) and not PJSplitAddress('file:///c:/x', S, T), 'so mensagem que comeca por endereco');
    Check((PJAddAddress(P, 'https://exemplo.com/braco gostei da base', Err) = 'RF-07') and (P.Refs[6].Title = 'exemplo.com') and
      (P.Refs[6].Location = 'https://exemplo.com/braco') and (P.Refs[6].Turn = P.Conversation.Count - 1), 'endereco guardado: ' + Err);
    { ida e volta }
    S := ProjectToJSONText(P); ProjectFromJSONText(Q, S);
    Check(ProjectToJSONText(Q) = S, 'ida e volta igual');
    Err := '';
    try ProjectFromJSONText(Q, StringReplace(S, '"rejected"', '"talvez"', [])); except on E: Exception do Err := E.Message; end;
    Check((Pos('references', Err) = 1) and (Q.Refs.Count = 7), 'estado desconhecido recusa sem mexer no aberto: ' + Err);
    Q.Refs.Clear;
    Check(Pos('"references"', ProjectToJSONText(Q)) = 0, 'apagadas nao voltam do arquivo lido');
  finally P.Free; Q.Free; end;
end;

begin
  Passed := 0; Failed := 0;
  Root := GetTempDir + 'pjr' + IntToStr(GetProcessID) + '_' + IntToStr(GetTickCount64) + PathDelim;
  ForceDirectories(Root);
  TestFiles;
  TestChoices;
  if Failed = 0 then Writeln(Format('PASS: %d checks (imagens, copia, mudar de pasta, escolha, desfazer, .mproj)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d', [Failed, Passed + Failed])); Halt(1); end;
end.
