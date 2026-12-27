unit multiproject_records;

{ A resposta que ja esta no projeto (MA11).

  O programa que executa pergunta "Raio dos cantos externos"; aqui se procura nos
  requisitos, nas decisoes, na ficha, no que foi respondido e nas referencias.

  So responde com certeza, e sem IA:
  - o registro fala exatamente disso: tem todas as palavras do assunto, e as que
    sobram sao o nome da peca ou do projeto. "Raio dos cantos internos" nao serve
    para "raio dos cantos";
  - diz um valor, e nao um limite;
  - todos os registros que falam disso dizem o mesmo, e nenhum limite e passado.
  Fora disso a pergunta e da pessoa. Dois valores diferentes voltam os dois. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aiquantity, aitasksheet, aidecisionlog, multiproject_types, multiproject_document;

type
  TPJRecordFind = (rfNone, rfFound, rfConflict);

  TPJRecord = record
    Ref: string;                   // RQ-03, D-0001, T-0002, RF-01 ou assunto do levantamento
    Text: string;                  // a frase, como esta escrita
    Value, UnitName: string;       // "3", "mm"; sem medida, Value e o texto
    Q: TAIQuantity;
    HasQ: Boolean;
  end;
  TPJRecords = array of TPJRecord;

{ ASubject: o nome do que falta. AFound: 1 em rfFound; os que discordam em rfConflict }
function PJFindRecord(P: TPJProject; T: TPJTask; const ASubject: string; out AFound: TPJRecords): TPJRecordFind;
{ poe na ficha o valor achado, com a origem. A ficha continua liberada: o que
  entrou ja estava aprovado num registro. False = nao cabe nela sem criar um
  problema, entao quem decide e a pessoa }
function PJCompleteSheet(P: TPJProject; T: TPJTask; APart: TAISheetPart; const ASubject: string; const R: TPJRecord): Boolean;
function PJRecordValue(const R: TPJRecord): string;
{ a decisao respondida com uma medida so: "Usar 4 mm". False = e uma explicacao }
function PJDecisionRecord(const D: TAIDecision; out R: TPJRecord): Boolean;

implementation

uses aisurvey, aireferencelog, multiproject_conflicts, multiproject_sheet;

function WordsOf(const S: string): TAIWords;
var T: string; C: Integer; Q: TAIQuantities;
begin
  { os numeros do texto atrapalhariam: aqui so interessam as palavras }
  T := S;
  for C := 1 to Length(T) do if T[C] in ['0'..'9', ':', '?', '.', ';', '(', ')'] then T[C] := ' ';
  Q := AIFindQuantities(T + ' 1 mm');
  Result := nil; if Length(Q) = 1 then Result := Q[0].Words;
end;

function PJRecordValue(const R: TPJRecord): string;
begin
  Result := Trim(R.Value + ' ' + R.UnitName);
end;

procedure SplitRaw(var R: TPJRecord);
var N: Integer;
begin
  { "220 x 220 mm": a unidade e a que vem depois do ultimo algarismo }
  N := Length(R.Q.Raw); while (N > 0) and not (R.Q.Raw[N] in ['0'..'9']) do Dec(N);
  R.Value := Trim(Copy(R.Q.Raw, 1, N)); R.UnitName := Trim(Copy(R.Q.Raw, N + 1, MaxInt));
end;

function PJDecisionRecord(const D: TAIDecision; out R: TPJRecord): Boolean;
var L: TAIQuantities;
begin
  R := Default(TPJRecord); L := AIFindQuantities(D.Answer);
  Result := (D.State = adsResolved) and (Length(L) = 1) and L[0].Exact;
  if not Result then Exit;
  R.Ref := D.Id; R.Text := D.Question + ' ' + D.Answer; R.Q := L[0]; R.HasQ := True; SplitRaw(R);
end;

function Same(const A, B: TPJRecord): Boolean;
begin
  if A.HasQ and B.HasQ then Result := (A.Q.Kind = B.Q.Kind) and AIQuantitiesMeet(A.Q, B.Q)
  else Result := not A.HasQ and not B.HasQ and (AIFold(Trim(A.Value)) = AIFold(Trim(B.Value)));
end;

function PJFindRecord(P: TPJProject; T: TPJTask; const ASubject: string; out AFound: TPJRecords): TPJRecordFind;
var Subject, Own, Mine: TAIWords; V: string; Limits: TPJRecords; I, K: Integer; S: TPJStatement; X: TAISheetItem; Q: TAISheetPart; N: TPJTask; Agree: Boolean;

  procedure Put(var L: TPJRecords; const R: TPJRecord);
  begin
    SetLength(L, Length(L) + 1); L[High(L)] := R;
  end;

  { fala disso, e so disso }
  function About(const W: TAIWords): Boolean;
  var V: string;
  begin
    Result := AIWordsInside(Subject, W);
    if Result then for V in W do if not AIHasWord(Subject, [V]) and not AIHasWord(Own, [V]) then Exit(False);
  end;

  { AWords nil = as palavras da propria frase }
  procedure Quantities(const ARef, AText, AValue: string; const AWords: TAIWords);
  var L: TAIQuantities; Z: TAIQuantity; R: TPJRecord;
  begin
    L := AIFindQuantities(AValue);
    if (AWords <> nil) and (Length(L) <> 1) then Exit;
    for Z in L do
    begin
      if AWords <> nil then begin if not About(AWords) then Continue; end
      else if not About(Z.Words) then Continue;
      R := Default(TPJRecord); R.Ref := ARef; R.Text := AText; R.Q := Z; R.HasQ := True;
      SplitRaw(R);
      if Z.Exact then Put(AFound, R) else Put(Limits, R);
    end;
  end;

  { linha de tabela: nome e valor separados }
  procedure Row(const ARef, AName, AValue, AUnit: string);
  var R: TPJRecord;
  begin
    if (Trim(AValue) = '') or not About(WordsOf(AName)) then Exit;
    if Length(AIFindQuantities(Trim(AValue + ' ' + AUnit))) = 1 then
    begin Quantities(ARef, AName + ': ' + Trim(AValue + ' ' + AUnit), Trim(AValue + ' ' + AUnit), WordsOf(AName)); Exit; end;
    R := Default(TPJRecord); R.Ref := ARef; R.Text := AName + ': ' + Trim(AValue + ' ' + AUnit); R.Value := Trim(AValue); R.UnitName := Trim(AUnit);
    Put(AFound, R);
  end;

  function Cites(const AId: string): Boolean;
  var Y: TAISheetItem; Z: TAISheetPart;
  begin
    Result := False;
    for Z in [aspInputs, aspInterfaces] do for Y in T.Sheet.Parts[Z].Items do Result := Result or (Y.Ref = AId);
  end;

begin
  Result := rfNone; AFound := nil; Limits := nil;
  Subject := WordsOf(ASubject);
  if Subject = nil then Exit;
  { palavra que da nome a outra tarefa diz que o registro e de la }
  Mine := WordsOf(T.Name); Own := nil;
  for V in WordsOf(P.Name) do
  begin
    Agree := True;
    for I := 0 to P.Count - 1 do if (P[I] <> T) and AIHasWord(WordsOf(P[I].Name), [V]) then Agree := False;
    if Agree then begin SetLength(Own, Length(Own) + 1); Own[High(Own)] := V; end;
  end;
  for V in Mine do begin SetLength(Own, Length(Own) + 1); Own[High(Own)] := V; end;
  for V in WordsOf('peca parte todo todos toda todas precisam preciso ficam mesmo mesma qual quais quanto quanta quantos') do
  begin SetLength(Own, Length(Own) + 1); Own[High(Own)] := V; end;
  { na ordem da ficha: requisito, decisao, ficha, o que foi dito, referencia }
  for S in PJStatements(P) do if P.Survey.IndexOfReq(S.Ref) >= 0 then Quantities(S.Ref, S.Text, S.Text, nil);
  for I := 0 to P.Decisions.Count - 1 do
    if (P.Decisions[I].State = adsResolved) and ((P.Decisions[I].Ref = '') or (P.Decisions[I].Ref = T.Id)) then
    begin
      { a mesma pergunta pode ter sido respondida de novo: vale a ultima }
      Agree := False;
      for K := I + 1 to P.Decisions.Count - 1 do
        Agree := Agree or (P.Decisions[K].State = adsResolved) and (P.Decisions[K].Ref = P.Decisions[I].Ref) and (P.Decisions[K].Question = P.Decisions[I].Question);
      if not Agree then Quantities(P.Decisions[I].Id, P.Decisions[I].Question + ' ' + P.Decisions[I].Answer, P.Decisions[I].Answer, WordsOf(P.Decisions[I].Question));
    end;
  for I := 0 to High(T.TechItems) do Row(T.Id, T.TechItems[I].Key, T.TechItems[I].Value, T.TechItems[I].UnitName);
  for Q in [aspInputs, aspInterfaces] do
    for X in T.Sheet.Parts[Q].Items do if X.Name <> '' then Row(T.Id, X.Name, X.Value, X.UnitName);
  { a vizinha so vale quando esta ficha a cita e o nome diz bem o que e:
    "Largura" existe em toda peca }
  if Length(Subject) > 1 then
    for I := 0 to P.Count - 1 do
    begin
      N := P[I];
      if (N = T) or (N.State in [tsCancelled, tsSuggested]) or not Cites(N.Id) then Continue;
      for K := 0 to High(N.TechItems) do Row(N.Id, N.TechItems[K].Key, N.TechItems[K].Value, N.TechItems[K].UnitName);
    end;
  for S in PJStatements(P) do if P.Survey.IndexOfReq(S.Ref) < 0 then Quantities(S.Ref, S.Text, S.Text, nil);

  if AFound = nil then Exit;
  Agree := True;
  for I := 1 to High(AFound) do Agree := Agree and Same(AFound[0], AFound[I]);
  for I := 0 to High(Limits) do if not Same(AFound[0], Limits[I]) then begin Agree := False; Put(AFound, Limits[I]); end;
  if Agree then begin SetLength(AFound, 1); Exit(rfFound); end;
  { so os que dizem coisa diferente, um de cada }
  I := 1;
  while I <= High(AFound) do
  begin
    Agree := False; for K := 0 to I - 1 do Agree := Agree or Same(AFound[K], AFound[I]) and (AFound[K].Q.Exact = AFound[I].Q.Exact);
    if Agree then begin for K := I to High(AFound) - 1 do AFound[K] := AFound[K + 1]; SetLength(AFound, High(AFound)); end else Inc(I);
  end;
  Result := rfConflict;
end;

function PJCompleteSheet(P: TPJProject; T: TPJTask; APart: TAISheetPart; const ASubject: string; const R: TPJRecord): Boolean;
var A: TAISheetParts; X: TAISheetItem; Y: TAISheetIssue; I: Integer; Err, Print, Who: string; At: TDateTime; Q: TAISheetQuestions;
begin
  Result := False;
  if PJSheetState(P, T) <> shReleased then Exit;
  if not (APart in [aspSpec, aspInterfaces, aspInputs]) then APart := aspSpec;
  A := PJSheetParts(T);
  { ja esta la: nada a completar }
  for X in A[APart].Items do if SameText(Trim(X.Name), Trim(ASubject)) and (X.Value <> '') then Exit(True);
  if A[APart].NotApplicable then A[APart] := Default(TAISheetPartData);
  X := AISheetItem(Trim(ASubject), R.Value, R.UnitName, R.Ref);
  if APart <> aspSpec then X.Ref := R.Ref;
  SetLength(A[APart].Items, Length(A[APart].Items));
  AISheetAdd(A[APart], X);
  for Y in PJCheckParts(P, T, A) do if not T.Sheet.IsAccepted(Y) then Exit;
  for I := 0 to P.Count - 1 do
    if (P[I] <> T) and (P[I].Sheet.WrittenAt > 0) and (P[I].State <> tsCancelled) then
      if AISheetClashes(A, PJSheetParts(P[I]), T.Id, P[I].Id) <> nil then Exit;
  Who := T.Sheet.WrittenBy; At := T.Sheet.WrittenAt; Q := Copy(T.Sheet.Questions);
  P.BeginChange('Completar a ficha');
  try
    Result := PJSetSheet(P, T, A, Who, Err);
    if Result then
    begin
      T.Sheet.WrittenAt := At; T.Sheet.Questions := Q;
      Print := PJSheetPrint(T); T.Sheet.ReadPrint := Print; T.Sheet.ReleasedPrint := Print;
    end;
  finally P.EndChange; end;
end;

end.
