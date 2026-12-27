unit multiproject_worddoc;

{ A documentacao do projeto em Word (.docx), para quem nao tem o MultiProject.
  O mesmo conteudo da tela, com as imagens confirmadas, sumario, numero de
  pagina, historico das versoes e a impressao digital. Quem escreve o arquivo e
  o TAIDOCXWriter, da CHATGPT. Sem tela. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aidocversions, multiproject_types, multiproject_document, multiproject_lang;

{ AMissing: imagens que nao entraram, com o motivo no documento }
function PJSaveWord(P: TPJProject; const AProjectFile: string; ANumber: Integer; const AFile: string; out AMissing: Integer; out Err: string): Boolean;
{ as fichas de AIds, uma por pagina, para quem vai executar sem o MultiProject }
function PJSaveSheetsWord(P: TPJProject; const AIds: TPJStrings; const AFile: string; out Err: string): Boolean;
{ nome sugerido: "Braco para tampinhas, versao 1.docx" }
function PJWordName(P: TPJProject; ANumber: Integer): string;

implementation

uses aisha256, aidocxwriter, multiproject_refs, multiproject_projectdoc, multiproject_sheet;

function ProjectTitle(P: TPJProject): string;
begin
  Result := Trim(P.Name);
  if Result = '' then Result := Trim(P.ObjectiveShort);
end;

function PJWordName(P: TPJProject; ANumber: Integer): string;
var I: Integer;
begin
  Result := Format(PJT('%s, versão %d'), [ProjectTitle(P), ANumber]);
  for I := 1 to Length(Result) do
    if Result[I] in ['\', '/', ':', '*', '?', '"', '<', '>', '|', #0..#31] then Result[I] := '-';
  Result := Result + '.docx';
end;

procedure WordTable(W: TAIDOCXWriter; const T: TAIDocBlock);
var L: TStringList; H, R: array of string; Wd: array of Integer; J, N, Cols: Integer;
begin
  if Length(T.Rows) = 0 then Exit;
  if T.Text <> '' then W.AddParagraph(T.Text);
  L := TStringList.Create;
  try
    L.StrictDelimiter := True; L.Delimiter := #9; L.QuoteChar := #0;
    L.DelimitedText := T.Rows[0]; Cols := L.Count;
    H := nil; SetLength(H, Cols);
    for N := 0 to Cols - 1 do H[N] := L[N];
    R := nil; SetLength(R, Cols * High(T.Rows));
    for J := 1 to High(T.Rows) do
    begin
      L.DelimitedText := T.Rows[J];
      for N := 0 to Cols - 1 do if N < L.Count then R[(J - 1) * Cols + N] := L[N];
    end;
    Wd := nil; SetLength(Wd, Cols);
    for N := 0 to Cols - 1 do Wd[N] := 3;
    if H[0] = 'ID' then begin Wd[0] := 1; if Cols > 1 then Wd[1] := 4; end
    else if Cols = 2 then begin Wd[0] := 2; Wd[1] := 5; end;
    W.AddTable(H, R, Cols, Wd);
  finally L.Free; end;
end;

function PJSaveWord(P: TPJProject; const AProjectFile: string; ANumber: Integer; const AFile: string; out AMissing: Integer; out Err: string): Boolean;
var W: TAIDOCXWriter; V: TAIDocVersion; I, K: Integer; B: TAIDocBlock; C: TAIDocChapter;

  procedure Picture(const T: TAIDocBlock);
  var F: string; J: Integer; Good: Boolean;
  begin
    F := ''; J := -1;
    if Length(T.Refs) > 0 then J := P.Refs.IndexOf(T.Refs[0]);
    if J >= 0 then F := PJRefFile(P, AProjectFile, J);
    { a imagem tem de ser a que foi confirmada nesta versao }
    Good := (F <> '') and FileExists(F) and ((T.Hash = '') or (AISha256File(F) = T.Hash)) and W.AddImage(F, 150, 120);
    if not Good then begin Inc(AMissing); W.AddCaption(PJT('A imagem não está mais no lugar, ou mudou depois desta versão.')); end;
    W.AddCaption(T.Text);
  end;

  procedure History;
  var J: Integer; T: TAIDocBlock;
  begin
    T := AIDocTable(PJT('Versão') + #9 + PJT('Data') + #9 + PJT('Situação') + #9 + PJT('Confirmada por'));
    for J := 0 to P.Docs.Count - 1 do
      if P.Docs[J].Number <= ANumber then
        AIDocRow(T, [IntToStr(P.Docs[J].Number), FormatDateTime('dd"/"mm"/"yyyy hh":"nn', P.Docs[J].CreatedAt), PJDocStateText(P.Docs[J].State), P.Docs[J].ConfirmedBy]);
    W.AddHeading(PJT('Histórico de versões')); WordTable(W, T);
  end;

begin
  Result := False; Err := ''; AMissing := 0;
  I := P.Docs.IndexOf(ANumber);
  if I < 0 then begin Err := P.DocumentLock; Exit; end;
  V := P.Docs[I];
  W := TAIDOCXWriter.Create;
  try
    W.Title := ProjectTitle(P); W.Author := P.Author;
    W.ContentsTitle := PJT('Sumário'); W.PageNumbers := True;
    W.FooterText := ProjectTitle(P) + ', ' + Format(PJT('versão %d'), [ANumber]);
    W.AddTitle(ProjectTitle(P));
    W.AddCaption(PJDocLine(V));
    if V.State = adsDraft then W.AddCaption(PJT('Rascunho: ainda não foi confirmada.'));
    for K := 0 to High(V.Chapters) do
    begin
      C := V.Chapters[K];
      W.AddHeading(C.Title);
      for B in C.Blocks do
        case B.Kind of
          adbText: W.AddParagraph(B.Text);
          adbTable: WordTable(W, B);
          adbImage: Picture(B);
        end;
    end;
    History;
    W.AddCaption(Format(PJT('Impressão digital do conteúdo (SHA-256): %s'), [V.Print]));
    Result := W.SaveToFile(AFile);
    Err := W.LastError;
  finally
    W.Free;
  end;
end;

function PJSaveSheetsWord(P: TPJProject; const AIds: TPJStrings; const AFile: string; out Err: string): Boolean;
var W: TAIDOCXWriter; Id, S: string; T: TPJTask; C: TAIDocChapter; B: TAIDocBlock; First: Boolean;
begin
  W := TAIDOCXWriter.Create;
  try
    W.Title := ProjectTitle(P); W.Author := P.Author; W.ContentsTitle := PJT('Sumário'); W.PageNumbers := True;
    W.FooterText := ProjectTitle(P) + ', ' + PJT('fichas das tarefas');
    W.AddTitle(ProjectTitle(P)); W.AddCaption(PJT('Fichas das tarefas') + ', ' + FormatDateTime('dd"/"mm"/"yyyy', Now));
    First := True;
    for Id in AIds do
    begin
      T := P.FindTask(Id);
      if (T = nil) or (T.Sheet.WrittenAt = 0) then Continue;
      if not First then W.AddPageBreak;
      First := False;
      W.AddHeading(T.Id + ' ' + T.Name); W.AddCaption(PJSheetLine(P, T));
      S := PJSheetStateText(PJSheetState(P, T));
      if T.Sheet.ReleasedPrint = PJSheetPrint(T) then S := S + ': ' + T.Sheet.ReleasedBy + ', ' + FormatDateTime('dd"/"mm"/"yyyy', T.Sheet.ReleasedAt);
      W.AddCaption(S);
      for C in PJSheetChapters(P, T) do
      begin
        { no sumario de varias fichas, so as tarefas }
        W.AddHeading(C.Title, 2 + Ord(Length(AIds) > 1));
        for B in C.Blocks do if B.Kind = adbTable then WordTable(W, B) else W.AddParagraph(B.Text);
      end;
    end;
    Result := W.SaveToFile(AFile); Err := W.LastError;
  finally W.Free; end;
end;

end.
