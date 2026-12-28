unit multiproject_sheet;

{ Ficha detalhada da tarefa (MA09): o que um agente, ou uma pessoa, precisa para
  fazer a tarefa certa so lendo.

  As 14 partes e a conferencia generica sao da CHATGPT (TAITaskSheet). Aqui:
  - valores e criterios continuam em tech_spec e func_spec, sem copia: a ficha
    guarda so tolerancia, origem e como medir, e PJSheetParts junta tudo;
  - o que cada tipo de tarefa nao pode deixar de dizer, e as palavras vagas;
  - comparar com as fichas vizinhas;
  - liberar: so sem pendencia e depois da segunda leitura.

  Sem tela e sem IA. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aitasksheet, aidocversions, multiproject_types, multiproject_document, multiproject_lang;

type
  TPJSheetState = (
    shNone,        // ainda sem ficha
    shMissing,     // falta algo
    shUnread,      // conferida pelo programa, falta a segunda leitura
    shReady,       // pronta para liberar
    shReleased,
    shOutdated);   // o projeto mudou depois dela

{ a ficha inteira, com os valores e criterios da tarefa }
function PJSheetParts(T: TPJTask): TAISheetParts;
{ grava num passo de desfazer: valores e criterios vao para os campos da tarefa.
  Criterio com o mesmo texto guarda a situacao e a evidencia. False = o motivo }
function PJSetSheet(P: TPJProject; T: TPJTask; const AParts: TAISheetParts; const AWho: string; out Err: string): Boolean;
{ impressao do conteudo, e dos registros usados }
function PJSheetPrint(T: TPJTask): string;
function PJSheetSource(P: TPJProject; T: TPJTask; AWhole: Boolean = False): string;

{ resumo, marco e tarefa cancelada ou sugerida nao tem ficha }
function PJNeedsSheet(T: TPJTask): Boolean;
function PJSheetState(P: TPJProject; T: TPJTask): TPJSheetState;
function PJSheetStateText(S: TPJSheetState): string;
{ tudo que falta, menos o que a pessoa ja aceitou }
function PJSheetIssues(P: TPJProject; T: TPJTask): TAISheetIssues;
{ so a conferencia do proprio texto, para uma ficha que ainda nao entrou }
function PJCheckParts(P: TPJProject; T: TPJTask; const AParts: TAISheetParts): TAISheetIssues;
function PJSheetIssueText(const X: TAISheetIssue): string;
{ as tres mais importantes; o que impede de trabalhar vem antes do estilo }
function PJTopIssues(const L: TAISheetIssues; AMax: Integer = 3): TAISheetIssues;
function PJPartTitle(APart: TAISheetPart): string;
{ quantas das 14 partes estao sem pendencia }
function PJGoodParts(const L: TAISheetIssues): Integer;

function PJAcceptIssue(P: TPJProject; T: TPJTask; const X: TAISheetIssue; const AReason, AWho: string): Boolean;
{ responde a pergunta I da segunda leitura: a frase entra na parte certa }
function PJAnswerQuestion(P: TPJProject; T: TPJTask; I: Integer; const AAnswer, AWho: string): Boolean;
{ a pessoa completa uma parte pela conversa: a frase, ou os RQ dos requisitos }
function PJAddToPart(P: TPJProject; T: TPJTask; APart: TAISheetPart; const AText, AWho: string; out Err: string): Boolean;
{ a pessoa troca a frase que o ponto aponta }
function PJReplaceSentence(P: TPJProject; T: TPJTask; const X: TAISheetIssue; const AText, AWho: string; out Err: string): Boolean;
{ comeca a ficha sem IA, com o que a tarefa ja tem }
function PJStartSheet(P: TPJProject; T: TPJTask; const AWho: string; out Err: string): Boolean;
{ a segunda leitura terminou: AQuestions vazio = nada a perguntar }
procedure PJSheetRead(P: TPJProject; T: TPJTask; const AQuestions: TAISheetQuestions; const AWho: string);
{ sem IA: a pessoa leu a ficha como se fosse executar }
function PJReadByPerson(P: TPJProject; T: TPJTask; const AWho: string): Boolean;
function PJReleaseSheet(P: TPJProject; T: TPJTask; const AWho: string; out Err: string): Boolean;
{ "Continuar como esta": o que falta e o que mudou depois ficam aceitos nas fichas
  escritas, com o nome de quem decidiu, e nao se pergunta de novo. Devolve quantas }
{ AOnlyOld: so o que mudou depois; o que falta ainda vai ser perguntado }
function PJKeepSheets(P: TPJProject; const AWho: string; AOnlyOld: Boolean = False): Integer;
{ todas as prontas, num passo de desfazer; devolve quantas }
function PJReleaseReady(P: TPJProject; const AWho: string): Integer;

{ requisitos em vigor que nenhuma tarefa cita }
function PJLooseRequirements(P: TPJProject): TPJStrings;
{ tarefas na ordem das dependencias }
function PJSheetOrder(P: TPJProject): TPJStrings;
{ quantas precisam de ficha, e quantas estao prontas ou liberadas }
procedure PJSheetCount(P: TPJProject; out ATotal, AReady, AReleased: Integer);
{ escolhas do analista que a pessoa ainda pode conferir: "T-0003: ..." }
function PJAnalystChoices(P: TPJProject): TPJStrings;

{ para a folha de leitura e o Word }
function PJSheetChapters(P: TPJProject; T: TPJTask): TAIDocChapters;
{ "Peca, MultiCAD. Depende de T-0002. Atende RQ-01 e RQ-02." }
function PJSheetLine(P: TPJProject; T: TPJTask): string;
{ o que este tipo pede, para o pedido a IA }
function PJTopicsText(AKind: TPJTaskKind): string;
{ arquivo da pessoa com mais palavras vagas, uma por linha }
function PJVagueFile: string;

const
  { origem das escolhas que nao estavam nos registros }
  PJ_ANALYST = 'analista';

implementation

uses
  fpjson, aisurvey, aireferencelog, aidecisionlog, aiconflictlog, aiquantity, aisha256, multisuite_paths, multiproject_kinds;

const
  {$I multiproject_vague.inc}

  { assunto | comecos de palavra que o mostram, sem acento }
  TOPICS_PART: array[0..5] of string = ('Material|material', 'Espessura ou parede|espessura,parede,macic,thick,wall', 'Tolerância|toleranc,folga,ajuste',
    'Furos e roscas|furo,rosca,sem furo,hole,thread,agujero,taladr', 'Fabricação e orientação|impress,usinag,corte,torno,fabric,print,machin,orienta', 'Massa máxima|massa,peso,mass,weight');
  TOPICS_PCB: array[0..6] of string = ('Alimentação|aliment,tensao,supply,voltag', 'Corrente por trilha|corrent,current', 'Componentes com valor e encapsulamento|encapsul,component,package',
    'Pinagem|pin', 'Conectores|conector,connector,borne', 'Tamanho e furos da placa|placa,board', 'Isolação e calor|isola,calor,temperatura,dissip,insulat,heat');
  TOPICS_ASSEMBLY: array[0..4] of string = ('Ordem de montagem|ordem,primeiro,sequencia,order,first', 'Vínculos entre as peças|vincul,encaix,apoia,alinha,mate,fit', 'Folgas|folga,clearance,holgura',
    'Parafusos e torque|parafus,torque,aperto,cola,screw,tornillo', 'Movimento permitido|movimento,gira,desliza,fixo,motion,rotat');
  TOPICS_VALIDATION: array[0..4] of string = ('O que se quer provar|prova,verific,confirma,prove,verify', 'Cargas e condições|carga,forca,condic,load,force', 'Material|material',
    'Limites|limite,maximo,minimo,limit,maximum', 'O que a simulação não cobre|nao cobre,fora da simulac,not cover,no cubre');
  TOPICS_PRINT: array[0..5] of string = ('Impressora e bico|impressora,bico,printer,nozzle', 'Material|material,pla,petg,abs,tpu,resina,resin', 'Temperaturas|temperatura,temperature', 'Camadas e preenchimento|camada,preench,layer,infill',
    'Suportes|suporte,support,soporte', 'Orientação|orienta,deitad,em pe');
  TOPICS_CUT: array[0..5] of string = ('Máquina|maquina,router,laser,torno,machine', 'Material e espessura|espessura,diametro,thick,diameter', 'Fixação e zero|fixa,zero,morsa,grampo,clamp', 'Ferramenta|ferramenta,fresa,bico,lente,tool,bit,herramienta',
    'Avanço, rotação ou potência|avanco,rotac,potencia,velocidade,feed,speed,power', 'Segurança|seguranc,oculos,protec,safety');
  TOPICS_PCBFAB: array[0..3] of string = ('Camadas|camada,face,layer', 'Furos por broca|broca,furo,drill,hole', 'Isolação|isola', 'Teste elétrico|teste,continuidade,test');
  TOPICS_BUY: array[0..3] of string = ('Quantidade|quantidade,unidade,quantity,cantidad', 'Equivalentes aceitos|equivalent,substitut', 'Prazo|prazo,entrega,dias,deliver,plazo', 'O que conferir ao receber|receb,chegar,receiv,recib');

function PJVagueFile: string;
begin
  Result := SuiteConfigDir + 'multiproject_palavras_vagas.txt';
end;

procedure Put(var L: TPJStrings; const S: string);
begin
  SetLength(L, Length(L) + 1); L[High(L)] := S;
end;

procedure PutS(var L: TAISheetStrings; const S: string);
begin
  SetLength(L, Length(L) + 1); L[High(L)] := S;
end;

function Cut(var S: string; const ASep: string): string;
var K: Integer;
begin
  K := Pos(ASep, S);
  if K = 0 then begin Result := S; S := ''; end
  else begin Result := Copy(S, 1, K - 1); Delete(S, 1, K + Length(ASep) - 1); end;
end;

function Topics(AKind: TPJTaskKind): TAISheetTopics;

  procedure Load(const A: array of string);
  var I: Integer; S: string;
  begin
    SetLength(Result, Length(A));
    for I := 0 to High(A) do
    begin
      S := A[I]; Result[I].Name := Cut(S, '|'); Result[I].Words := nil;
      while S <> '' do PutS(Result[I].Words, Cut(S, ','));
    end;
  end;

begin
  Result := nil;
  case AKind of
    tkPart: Load(TOPICS_PART);
    tkElectronics: Load(TOPICS_PCB);
    tkAssembly, tkPhysicalAssembly: Load(TOPICS_ASSEMBLY);
    tkValidation: Load(TOPICS_VALIDATION);
    tkPrint3D: Load(TOPICS_PRINT);
    tkRouter, tkLaserCut, tkLaserArt, tkLathe: Load(TOPICS_CUT);
    tkPCBFab: Load(TOPICS_PCBFAB);
    tkPurchase: Load(TOPICS_BUY);
  end;
end;

function PJTopicsText(AKind: TPJTaskKind): string;
var X: TAISheetTopic;
begin
  Result := '';
  for X in Topics(AKind) do begin if Result <> '' then Result := Result + '; '; Result := Result + X.Name; end;
end;

var
  VagueList: TAISheetStrings;
  VagueAge: LongInt = -2;

{ le o arquivo da pessoa so quando ele muda }
function Vague: TAISheetStrings;
var L: TStringList; S: string; A: LongInt;
begin
  A := FileAge(PJVagueFile);
  if (VagueList = nil) or (A <> VagueAge) then
  begin
    VagueList := nil; VagueAge := A;
    for S in PJ_VAGUE do PutS(VagueList, AIFold(S));
    if A <> -1 then
    begin
      L := TStringList.Create;
      try
        try L.LoadFromFile(PJVagueFile); except on E: EStreamError do L.Clear; end;
        for S in L do if (Trim(S) <> '') and (Trim(S)[1] <> '#') then PutS(VagueList, AIFold(Trim(S)));
      finally L.Free; end;
    end;
  end;
  Result := VagueList;
end;

function Rules(P: TPJProject; T: TPJTask): TAISheetRules;
var I: Integer;
begin
  Result := Default(TAISheetRules);
  Result.Vague := Vague; Result.Topics := Topics(T.Kind);
  for I := 0 to High(PJ_ID_PREFIXES) do PutS(Result.Prefixes, PJ_ID_PREFIXES[I]);
  for I := 0 to P.Count - 1 do if P[I].State <> tsCancelled then PutS(Result.Known, P[I].Id);
  for I := 0 to P.Survey.RequirementCount - 1 do if P.Survey.InForce(I) then PutS(Result.Known, P.Survey.Requirements[I].Id);
  for I := 0 to P.Decisions.Count - 1 do PutS(Result.Known, P.Decisions[I].Id);
  for I := 0 to P.Refs.Count - 1 do if P.Refs.InUse(I) then PutS(Result.Known, P.Refs[I].Id);
  for I := 0 to P.Conflicts.Count - 1 do PutS(Result.Known, P.Conflicts[I].Id);
  for I := 0 to P.Feasibility.Count - 1 do PutS(Result.Known, P.Feasibility[I].Id);
  for I := 0 to P.ResourceCount - 1 do PutS(Result.Known, P.Resources[I].Id);
end;

{ ---------------- as 14 partes ---------------- }

function PJSheetParts(T: TPJTask): TAISheetParts;
var I, K, N: Integer; S: TAISheetPartData; X: TAISheetItem;
begin
  Result := T.Sheet.Parts;
  { valores: chave, valor e unidade sao da tarefa }
  S := T.Sheet.Parts[aspSpec]; Result[aspSpec].Items := nil;
  Result[aspSpec].Text := T.TechText;
  if S.NotApplicable and (T.TechItems = nil) and (T.TechText = '') then Result[aspSpec].Text := S.Text
  else Result[aspSpec].NotApplicable := False;
  for I := 0 to High(T.TechItems) do
  begin
    X := Default(TAISheetItem);
    for K := 0 to High(S.Items) do if SameText(S.Items[K].Name, T.TechItems[I].Key) then X := S.Items[K];
    X.Name := T.TechItems[I].Key; X.Value := T.TechItems[I].Value; X.UnitName := T.TechItems[I].UnitName;
    AISheetAdd(Result[aspSpec], X);
  end;
  { criterios: o texto e a situacao sao da tarefa; Ref liga pelo ID }
  S := T.Sheet.Parts[aspAcceptance]; Result[aspAcceptance].Items := nil;
  if T.FuncSpec <> nil then Result[aspAcceptance].NotApplicable := False;
  for I := 0 to High(T.FuncSpec) do
  begin
    X := Default(TAISheetItem); N := -1;
    for K := 0 to High(S.Items) do if S.Items[K].Ref = T.FuncSpec[I].Id then N := K;
    if N >= 0 then X := S.Items[N];
    X.Ref := ''; X.Text := T.FuncSpec[I].Text;
    if X.Name = '' then X.Name := T.FuncSpec[I].Id;
    AISheetAdd(Result[aspAcceptance], X);
  end;
end;

function PJSetSheet(P: TPJProject; T: TPJTask; const AParts: TAISheetParts; const AWho: string; out Err: string): Boolean;
var N: TAISheetParts; I, K, Next: Integer; X: TAISheetItem; Old: TPJCriteria; Id: string; L: TStringList;
begin
  Result := False; Err := '';
  L := TStringList.Create;
  try
    L.CaseSensitive := False;
    for X in AParts[aspSpec].Items do
    begin
      if Trim(X.Name) = '' then begin Err := PJT('Na especificação, toda linha precisa do nome da medida.'); Exit; end;
      if L.IndexOf(Trim(X.Name)) >= 0 then begin Err := Format(PJT('Na especificação, "%s" aparece duas vezes.'), [Trim(X.Name)]); Exit; end;
      L.Add(Trim(X.Name));
    end;
    for X in AParts[aspAcceptance].Items do
      if Trim(X.Name + X.Text + X.Value) = '' then begin Err := PJT('Nos critérios de aceite há uma linha vazia.'); Exit; end;
  finally L.Free; end;
  N := AParts;
  P.BeginChange('Escrever a ficha');
  try
    T.TechItems := nil; T.TechText := '';
    N[aspSpec].Items := nil;
    if not N[aspSpec].NotApplicable then begin T.TechText := N[aspSpec].Text; N[aspSpec].Text := ''; end;
    for X in AParts[aspSpec].Items do
    begin
      T.AddTechItem(Trim(X.Name), X.Value, X.UnitName);
      AISheetAdd(N[aspSpec], X);
      with N[aspSpec].Items[High(N[aspSpec].Items)] do begin Name := Trim(X.Name); Value := ''; UnitName := ''; end;
    end;
    Old := Copy(T.FuncSpec); T.FuncSpec := nil; N[aspAcceptance].Items := nil; Next := 0;
    for I := 0 to High(Old) do
      if (Copy(Old[I].Id, 1, 3) = 'CA-') and (StrToIntDef(Copy(Old[I].Id, 4, 9), 0) > Next) then Next := StrToIntDef(Copy(Old[I].Id, 4, 9), 0);
    for X in AParts[aspAcceptance].Items do
    begin
      { texto igual e o mesmo criterio: o que ja foi conferido continua }
      Id := X.Text; if Id = '' then Id := Trim(X.Name + ' ' + X.Value + ' ' + X.UnitName + ' ' + X.Tolerance);
      K := High(Old);
      while (K >= 0) and (Old[K].Text <> Id) do Dec(K);
      if K >= 0 then begin SetLength(T.FuncSpec, Length(T.FuncSpec) + 1); T.FuncSpec[High(T.FuncSpec)] := Old[K]; Old[K].Text := ''; end
      else begin Inc(Next); T.AddCriterion('CA-' + IntToStr(Next), Id); end;
      AISheetAdd(N[aspAcceptance], X);
      with N[aspAcceptance].Items[High(N[aspAcceptance].Items)] do begin Ref := T.FuncSpec[High(T.FuncSpec)].Id; Text := ''; if Name = Ref then Name := ''; end;
    end;
    T.Sheet.Parts := N; T.Sheet.Questions := nil;
    T.Sheet.WrittenBy := AWho; T.Sheet.WrittenAt := Now; T.Sheet.Source := PJSheetSource(P, T);
    Result := True;
  finally P.EndChange; end;
end;

function PJSheetPrint(T: TPJTask): string;
var S: string; I: Integer;
begin
  S := T.TechText;
  for I := 0 to High(T.TechItems) do S := S + #10 + T.TechItems[I].Key + #9 + T.TechItems[I].Value + #9 + T.TechItems[I].UnitName;
  for I := 0 to High(T.FuncSpec) do S := S + #10 + T.FuncSpec[I].Id + #9 + T.FuncSpec[I].Text;
  Result := T.Sheet.Print(S);
end;

{ so o que esta ficha usa: os registros que ela cita e, do levantamento, as
  respostas ligadas a eles. Resposta sem requisito vale para todas, menos a que so
  conta a historia do projeto: reescrever a frase do pedido nao envelhece as
  fichas. AWhole = a conta antiga, com todas as respostas, para reconhecer ficha
  gravada antes }
function PJSheetSource(P: TPJProject; T: TPJTask; AWhole: Boolean): string;
const STORY = '|result|purpose|users|similar|deadline|cost|done_when|';
var S, F: string; O: TJSONObject; I: Integer;

  function Uses_(const AItem: string): Boolean;
  var K: Integer; Linked: Boolean;
  begin
    if AWhole then Exit(True);
    if Pos('|' + LowerCase(AItem) + '|', STORY) > 0 then Exit(False);
    Result := False; Linked := False;
    for K := 0 to P.Survey.RequirementCount - 1 do
      if P.Survey.InForce(K) and SameText(P.Survey.Requirements[K].Item, AItem) then
      begin Linked := True; Result := Result or (Pos(P.Survey.Requirements[K].Id, F) > 0); end;
    if not Linked then Result := True;
  end;

  procedure Put(const AId, AText: string);
  begin
    if (AId = '') or (Pos(AId, F) > 0) then S := S + IntToStr(Length(AId + AText)) + ':' + AId + AText + #10;
  end;

begin
  S := ''; O := AISheetPartsToJSON(PJSheetParts(T));
  try F := O.AsJSON; finally O.Free; end;
  for I := 0 to P.Survey.Count - 1 do if P.Survey.Resolved(I) and Uses_(P.Survey[I].Id) then Put('', P.Survey[I].Id + '=' + P.Survey[I].Value + '/' + P.Survey[I].Basis);
  for I := 0 to P.Survey.RequirementCount - 1 do
    if P.Survey.InForce(I) then Put(P.Survey.Requirements[I].Id, P.Survey.Requirements[I].Text + '/' + P.Survey.Requirements[I].Check);
  for I := 0 to P.Decisions.Count - 1 do Put(P.Decisions[I].Id, P.Decisions[I].Answer);
  for I := 0 to P.Refs.Count - 1 do Put(P.Refs[I].Id, P.Refs[I].Note + '/' + P.Refs[I].Hash);
  for I := 0 to P.Conflicts.Count - 1 do Put(P.Conflicts[I].Id, P.Conflicts[I].Resolution);
  Result := AISha256Text(S);
end;

{ ---------------- situacao ---------------- }

function PJNeedsSheet(T: TPJTask): Boolean;
begin
  Result := (T <> nil) and not (T.Kind in [tkSummary, tkMilestone]) and not (T.State in [tsCancelled, tsSuggested]);
end;

function PJCheckParts(P: TPJProject; T: TPJTask; const AParts: TAISheetParts): TAISheetIssues;
var I, N: Integer; L: TAISheetIssues; X: TAISheetItem; Tol: Boolean;
begin
  L := AISheetCheck(AParts, Rules(P, T)); Result := nil;
  Tol := False; for X in AParts[aspSpec].Items do Tol := Tol or (X.Tolerance <> '');
  N := 0; for I := 0 to P.Survey.RequirementCount - 1 do if P.Survey.InForce(I) then Inc(N);
  for I := 0 to High(L) do
  begin
    { projeto sem requisito numerado nao tem o que citar }
    if (N = 0) and (L[I].Part = aspRequirements) and (L[I].Code <> 'bad_ref') then Continue;
    { a coluna preenchida ja diz a tolerancia }
    if Tol and (L[I].Code = 'topic') and (L[I].Quote = 'Tolerância') then Continue;
    SetLength(Result, Length(Result) + 1); Result[High(Result)] := L[I];
  end;
end;

function PJSheetIssues(P: TPJProject; T: TPJTask): TAISheetIssues;
var R: TAISheetIssues; A, B: TAISheetParts; I: Integer; X: TAISheetIssue; Q: TAISheetPart;

  procedure Add(const Y: TAISheetIssue);
  begin
    if T.Sheet.IsAccepted(Y) then Exit;
    SetLength(R, Length(R) + 1); R[High(R)] := Y;
  end;

begin
  R := nil; A := PJSheetParts(T);
  for X in PJCheckParts(P, T, A) do Add(X);
  for I := 0 to P.Count - 1 do
  begin
    if (P[I] = T) or (P[I].Sheet.WrittenAt = 0) or (P[I].State = tsCancelled) then Continue;
    B := PJSheetParts(P[I]);
    for X in AISheetClashes(A, B, T.Id, P[I].Id) do Add(X);
    if (P[I].Kind = T.Kind) and AISheetCopied(A, B, T.Name, P[I].Name, Q) then
    begin X := Default(TAISheetIssue); X.Part := Q; X.Item := -1; X.Code := 'copied'; X.Quote := P[I].Id; Add(X); end;
  end;
  for I := 0 to High(T.Sheet.Questions) do
    if T.Sheet.Questions[I].Answer = '' then
    begin
      X := Default(TAISheetIssue); X.Part := T.Sheet.Questions[I].Part; X.Item := I; X.Code := 'question';
      X.Quote := T.Sheet.Questions[I].Question; X.Sentence := T.Sheet.Questions[I].Suggestion; Add(X);
    end;
  Result := R;
end;

function PJSheetState(P: TPJProject; T: TPJTask): TPJSheetState;
var S: string;
begin
  if T.Sheet.WrittenAt = 0 then Exit(shNone);
  if (T.Sheet.Source <> PJSheetSource(P, T)) and (T.Sheet.Source <> PJSheetSource(P, T, True)) then Exit(shOutdated);
  if PJSheetIssues(P, T) <> nil then Exit(shMissing);
  S := PJSheetPrint(T);
  if T.Sheet.ReleasedPrint = S then Exit(shReleased);
  if T.Sheet.ReadPrint = S then Result := shReady else Result := shUnread;
end;

function PJSheetStateText(S: TPJSheetState): string;
const NAMES: array[TPJSheetState] of string = ('Sem ficha', 'Falta algo na ficha', 'Falta a segunda leitura', 'Ficha pronta', 'Liberada', 'Ficha desatualizada');
begin
  Result := PJT(NAMES[S]);
end;

function PJPartTitle(APart: TAISheetPart): string;
const NAMES: array[TAISheetPart] of string = ('Contexto', 'Finalidade', 'Requisitos atendidos', 'Entradas', 'Especificação', 'Interfaces', 'Procedimento',
  'Decisões e alternativas', 'Restrições e proibições', 'Riscos e erros comuns', 'Resultado esperado', 'Critérios de aceite', 'Quando parar e perguntar', 'Referências');
begin
  Result := IntToStr(Ord(APart) + 1) + '. ' + PJT(NAMES[APart]);
end;

function PJSheetIssueText(const X: TAISheetIssue): string;
begin
  case X.Code of
    'empty': Result := PJT('Está em branco. Se não se aplica, diga o motivo.');
    'na_reason': Result := PJT('Diz que não se aplica, mas falta o motivo.');
    'na_never': Result := PJT('Esta parte se aplica a toda tarefa.');
    'no_requirement': Result := PJT('Não cita nenhum requisito do projeto.');
    'no_unit': Result := Format(PJT('"%s" está sem unidade.'), [X.Quote]);
    'no_source': Result := Format(PJT('Falta dizer de onde veio o valor de "%s".'), [X.Quote]);
    'no_origin': Result := Format(PJT('Falta dizer de onde vem a entrada "%s".'), [X.Quote]);
    'no_measure': Result := Format(PJT('Falta dizer como medir "%s", e com o quê.'), [X.Quote]);
    'vague': Result := Format(PJT('"%s" não diz quanto. Falta um número: "%s"'), [X.Quote, X.Sentence]);
    'bad_ref': Result := Format(PJT('%s não existe, ou não vale mais neste projeto.'), [X.Quote]);
    'topic': Result := Format(PJT('Para este tipo de tarefa falta dizer: %s.'), [PJT(X.Quote)]);
    'clash': Result := Format(PJT('"%s" está com outro valor na ficha vizinha: %s.'), [X.Quote, X.Sentence]);
    'copied': Result := Format(PJT('O texto é o mesmo da %s, com o nome trocado.'), [X.Quote]);
    'question': Result := X.Quote;
    else Result := X.Code;
  end;
end;

function PJTopIssues(const L: TAISheetIssues; AMax: Integer): TAISheetIssues;
const ORDER: array[0..13] of string = ('question', 'clash', 'no_requirement', 'bad_ref', 'no_unit', 'no_measure', 'vague', 'topic', 'no_source', 'no_origin', 'empty', 'copied', 'na_never', 'na_reason');
var S: string; X: TAISheetIssue;
begin
  Result := nil;
  for S in ORDER do
    for X in L do
      if (X.Code = S) and (Length(Result) < AMax) then begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := X; end;
end;

function PJGoodParts(const L: TAISheetIssues): Integer;
var X: TAISheetIssue; B: set of TAISheetPart; Q: TAISheetPart;
begin
  B := []; for X in L do Include(B, X.Part);
  Result := 0; for Q := Low(Q) to High(Q) do if not (Q in B) then Inc(Result);
end;

{ ---------------- o que a pessoa faz ---------------- }

function PJAcceptIssue(P: TPJProject; T: TPJTask; const X: TAISheetIssue; const AReason, AWho: string): Boolean;
begin
  Result := False;
  { medida diferente e ID que nao existe nao sao gosto: corrigem-se }
  if (Trim(AReason) = '') or (X.Code = 'clash') or (X.Code = 'bad_ref') or (X.Code = 'question') then Exit;
  P.BeginChange('Aceitar ponto da ficha');
  try T.Sheet.Accept(X, AReason, AWho, Now); finally P.EndChange; end;
  Result := True;
end;

procedure PutText(var APart: TAISheetPartData; AIsTable: Boolean; const AText, AWho: string);
var X: TAISheetItem;
begin
  if APart.NotApplicable then APart := Default(TAISheetPartData);
  if AIsTable or (APart.Items = nil) then
  begin
    if APart.Text <> '' then APart.Text := APart.Text + LineEnding;
    APart.Text := APart.Text + Trim(AText);
    Exit;
  end;
  X := Default(TAISheetItem); X.Text := Trim(AText); X.Source := AWho; AISheetAdd(APart, X);
end;

function PJAddToPart(P: TPJProject; T: TPJTask; APart: TAISheetPart; const AText, AWho: string; out Err: string): Boolean;
var A: TAISheetParts; I: Integer; X: TAISheetItem; S: string;
begin
  Result := False; Err := '';
  if Trim(AText) = '' then Exit;
  A := PJSheetParts(T); X := Default(TAISheetItem);
  if APart = aspRequirements then
  begin
    S := UpperCase(AText);
    for I := 0 to P.Survey.RequirementCount - 1 do
      if P.Survey.InForce(I) and (Pos(P.Survey.Requirements[I].Id, S) > 0) then begin X.Ref := P.Survey.Requirements[I].Id; AISheetAdd(A[APart], X); end;
    if X.Ref = '' then begin Err := PJT('Escreva o ID do requisito, como RQ-01.'); Exit; end;
  end
  else if APart = aspAcceptance then begin X.Text := Trim(AText); X.How := ''; I := Pos('|', AText); if I > 0 then begin X.Text := Trim(Copy(AText, 1, I - 1)); X.How := Trim(Copy(AText, I + 1, MaxInt)); end; AISheetAdd(A[APart], X); end
  else if (APart = aspOutputs) and (A[APart].Items = nil) then begin X.Text := Trim(AText); AISheetAdd(A[APart], X); end
  else PutText(A[APart], APart = aspSpec, AText, AWho);
  Result := PJSetSheet(P, T, A, AWho, Err);
end;

function PJReplaceSentence(P: TPJProject; T: TPJTask; const X: TAISheetIssue; const AText, AWho: string; out Err: string): Boolean;
var A: TAISheetParts; I: Integer;

  procedure Change(var S: string);
  begin
    S := StringReplace(S, Trim(X.Sentence), Trim(AText), []);
  end;

begin
  Result := False; Err := '';
  if (Trim(AText) = '') or (Trim(X.Sentence) = '') then Exit;
  A := PJSheetParts(T);
  if X.Item < 0 then Change(A[X.Part].Text)
  else
  begin
    I := X.Item; if I > High(A[X.Part].Items) then Exit;
    SetLength(A[X.Part].Items, Length(A[X.Part].Items));
    Change(A[X.Part].Items[I].Name); Change(A[X.Part].Items[I].Value); Change(A[X.Part].Items[I].Text); Change(A[X.Part].Items[I].How);
  end;
  Result := PJSetSheet(P, T, A, AWho, Err);
end;

function PJStartSheet(P: TPJProject; T: TPJTask; const AWho: string; out Err: string): Boolean;
var A: TAISheetParts;
begin
  A := PJSheetParts(T);
  if A[aspContext].Text = '' then A[aspContext].Text := Trim(P.ObjectiveShort + LineEnding + T.LongDesc);
  if A[aspPurpose].Text = '' then A[aspPurpose].Text := T.ShortDesc;
  Result := PJSetSheet(P, T, A, AWho, Err);
end;

function PJAnswerQuestion(P: TPJProject; T: TPJTask; I: Integer; const AAnswer, AWho: string): Boolean;
var A: TAISheetParts; Q: TAISheetQuestions; Err, W, Src: string; At: TDateTime; R: string;
begin
  Result := False;
  if (I < 0) or (I > High(T.Sheet.Questions)) or (Trim(AAnswer) = '') then Exit;
  Q := Copy(T.Sheet.Questions); A := PJSheetParts(T); W := T.Sheet.WrittenBy; At := T.Sheet.WrittenAt; Src := T.Sheet.Source; R := T.Sheet.ReadPrint;
  if R <> PJSheetPrint(T) then R := '';
  { em tabela o texto entra como observacao da parte, abaixo dela }
  PutText(A[Q[I].Part], Q[I].Part in [aspSpec, aspAcceptance], AAnswer, AWho);
  Q[I].Answer := Trim(AAnswer);
  P.BeginChange('Responder pergunta da ficha');
  try
    Result := PJSetSheet(P, T, A, W, Err);
    if Result then
    begin
      T.Sheet.Questions := Q; T.Sheet.WrittenAt := At; T.Sheet.Source := Src;
      { respondida a ultima pergunta de uma ficha ja lida, ela nao volta a fila }
      if R <> '' then T.Sheet.ReadPrint := PJSheetPrint(T);
    end;
  finally P.EndChange; end;
end;

procedure PJSheetRead(P: TPJProject; T: TPJTask; const AQuestions: TAISheetQuestions; const AWho: string);
var Q: TAISheetQuestions; X: TAISheetQuestion;
begin
  P.BeginChange('Reler a ficha');
  try
    { as perguntas de quem escreveu continuam, ate a pessoa decidir }
    Q := Copy(T.Sheet.Questions);
    for X in AQuestions do begin SetLength(Q, Length(Q) + 1); Q[High(Q)] := X; end;
    T.Sheet.Questions := Q; T.Sheet.ReadBy := AWho; T.Sheet.ReadPrint := PJSheetPrint(T);
  finally P.EndChange; end;
end;

function PJReadByPerson(P: TPJProject; T: TPJTask; const AWho: string): Boolean;
begin
  Result := PJSheetState(P, T) = shUnread;
  if Result then PJSheetRead(P, T, nil, AWho);
end;

function PJReleaseSheet(P: TPJProject; T: TPJTask; const AWho: string; out Err: string): Boolean;
var S: TPJSheetState;
begin
  Result := False; Err := P.DecisionLock;
  if Err <> '' then Exit;
  S := PJSheetState(P, T);
  if S = shReleased then Exit(True);
  if S <> shReady then begin Err := T.Id + ': ' + PJSheetStateText(S); Exit; end;
  P.BeginChange('Liberar a ficha');
  try T.Sheet.ReleasedPrint := PJSheetPrint(T); T.Sheet.ReleasedBy := AWho; T.Sheet.ReleasedAt := Now; finally P.EndChange; end;
  Result := True;
end;

function PJKeepSheets(P: TPJProject; const AWho: string; AOnlyOld: Boolean): Integer;
var I: Integer; T: TPJTask; X: TAISheetIssue;
begin
  Result := 0;
  if (P.DecisionLock <> '') and not AOnlyOld then Exit;
  P.BeginChange('Continuar com as fichas como estão');
  try
    for I := 0 to P.Count - 1 do
    begin
      T := P[I];
      if not PJNeedsSheet(T) or not (PJSheetState(P, T) in [shMissing, shOutdated]) then Continue;
      if AOnlyOld and (PJSheetState(P, T) <> shOutdated) then Continue;
      T.Sheet.Source := PJSheetSource(P, T); Inc(Result);
      if AOnlyOld then Continue;
      for X in PJSheetIssues(P, T) do T.Sheet.Accept(X, PJT('Escolhi continuar como está.'), AWho, Now);
      T.Sheet.ReadBy := AWho; T.Sheet.ReadPrint := PJSheetPrint(T);
    end;
  finally P.EndChange; end;
end;

function PJReleaseReady(P: TPJProject; const AWho: string): Integer;
var I: Integer; Err: string;
begin
  Result := 0;
  if P.DecisionLock <> '' then Exit;
  P.BeginChange('Liberar as fichas prontas');
  try
    for I := 0 to P.Count - 1 do
      if PJNeedsSheet(P[I]) and (PJSheetState(P, P[I]) = shReady) and PJReleaseSheet(P, P[I], AWho, Err) then Inc(Result);
  finally P.EndChange; end;
end;

{ ---------------- o projeto inteiro ---------------- }

function PJLooseRequirements(P: TPJProject): TPJStrings;
var I, K: Integer; X: TAISheetItem; Ok: Boolean;
begin
  Result := nil;
  for I := 0 to P.Survey.RequirementCount - 1 do
  begin
    if not P.Survey.InForce(I) then Continue;
    Ok := False;
    for K := 0 to P.Count - 1 do
      if P[K].State <> tsCancelled then
        for X in P[K].Sheet.Parts[aspRequirements].Items do if X.Ref = P.Survey.Requirements[I].Id then Ok := True;
    if not Ok then Put(Result, P.Survey.Requirements[I].Id);
  end;
end;

function PJSheetOrder(P: TPJProject): TPJStrings;
var Done: TStringList; I, K: Integer; Moved, Ready: Boolean; T: TPJTask;
begin
  Result := nil; Done := TStringList.Create;
  try
    repeat
      Moved := False;
      for I := 0 to P.Count - 1 do
      begin
        if not PJNeedsSheet(P[I]) or (Done.IndexOf(P[I].Id) >= 0) then Continue;
        Ready := True;
        for K := 0 to P.LinkCount - 1 do
          if P.Links[K].ToId = P[I].Id then
          begin
            T := P.FindTask(P.Links[K].FromId);
            if PJNeedsSheet(T) and (Done.IndexOf(T.Id) < 0) then Ready := False;
          end;
        if Ready then begin Done.Add(P[I].Id); Put(Result, P[I].Id); Moved := True; end;
      end;
    until not Moved;
    { ciclo nao deveria existir; se existir, ninguem fica de fora }
    for I := 0 to P.Count - 1 do if PJNeedsSheet(P[I]) and (Done.IndexOf(P[I].Id) < 0) then Put(Result, P[I].Id);
  finally Done.Free; end;
end;

procedure PJSheetCount(P: TPJProject; out ATotal, AReady, AReleased: Integer);
var I: Integer;
begin
  ATotal := 0; AReady := 0; AReleased := 0;
  for I := 0 to P.Count - 1 do
  begin
    if not PJNeedsSheet(P[I]) then Continue;
    Inc(ATotal);
    case PJSheetState(P, P[I]) of shReady: Inc(AReady); shReleased: begin Inc(AReady); Inc(AReleased); end; end;
  end;
end;

function PJAnalystChoices(P: TPJProject): TPJStrings;
var I: Integer; X: TAISheetItem; S: string;
begin
  Result := nil;
  for I := 0 to P.Count - 1 do
    if PJNeedsSheet(P[I]) then
      for X in P[I].Sheet.Parts[aspDecisions].Items do
        if SameText(Trim(X.Source), PJ_ANALYST) then
        begin
          S := Trim(X.Name); if X.Value <> '' then S := Trim(S + ' ' + X.Value + ' ' + X.UnitName);
          if X.Text <> '' then begin if S <> '' then S := S + '. '; S := S + X.Text; end;
          Put(Result, P[I].Id + ': ' + S);
        end;
end;

{ ---------------- leitura ---------------- }

function Joined(const A, B, ASep: string): string;
begin
  if A = '' then Result := B else if B = '' then Result := A else Result := A + ASep + B;
end;

function Origin(const S: string): string;
begin
  if SameText(S, PJ_ANALYST) then Result := PJT('escolha do analista') else Result := S;
end;

function PJSheetChapters(P: TPJProject; T: TPJTask): TAIDocChapters;
var Q: TAISheetPart; A: TAISheetParts; C: TAIDocChapter; B: TAIDocBlock; X: TAISheetItem; S, V: string; K: Integer; N: Integer; Tol, Src: Boolean;
begin
  Result := nil;
  if T.Sheet.WrittenAt = 0 then Exit;
  A := PJSheetParts(T);
  for Q := Low(Q) to High(Q) do
  begin
    C := Default(TAIDocChapter); C.Id := AI_SHEET_PARTS[Q]; C.Title := PJPartTitle(Q);
    if A[Q].NotApplicable then AIDocAdd(C, AIDocText(Format(PJT('Não se aplica: %s'), [A[Q].Text])))
    else
    begin
      if (A[Q].Text <> '') and not (Q in [aspSpec, aspAcceptance]) then AIDocAdd(C, AIDocText(A[Q].Text));
      case Q of
        aspRequirements:
          for X in A[Q].Items do
          begin
            S := X.Text;
            for K := 0 to P.Survey.RequirementCount - 1 do if P.Survey.Requirements[K].Id = X.Ref then S := P.Survey.Requirements[K].Text;
            AIDocAdd(C, AIDocText(Joined(X.Ref, S, ': '), X.Ref));
          end;
        aspSpec, aspInterfaces, aspInputs:
          if A[Q].Items <> nil then
          begin
            Tol := False; Src := False; for X in A[Q].Items do begin Tol := Tol or (X.Tolerance <> ''); Src := Src or (X.Source + X.Ref <> ''); end;
            if Q = aspSpec then S := PJT('Medida') else if Q = aspInputs then S := PJT('Entrada') else S := PJT('O que encaixa ou liga');
            S := S + #9 + PJT('Valor'); if Tol then S := S + #9 + PJT('Tolerância'); if Src then S := S + #9 + PJT('Origem');
            B := AIDocTable(S);
            for X in A[Q].Items do
            begin
              V := Joined(X.Value, X.UnitName, ' '); if X.Text <> '' then V := Joined(V, X.Text, '; ');
              S := X.Name; if S = '' then begin S := V; V := ''; end;
              S := StringReplace(S, #9, ' ', [rfReplaceAll]) + #9 + StringReplace(V, #9, ' ', [rfReplaceAll]);
              if Tol then S := S + #9 + X.Tolerance;
              if Src then S := S + #9 + Joined(X.Ref, Origin(X.Source), ', ');
              SetLength(B.Rows, Length(B.Rows) + 1); B.Rows[High(B.Rows)] := StringReplace(StringReplace(S, #13, '', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
              SetLength(B.Refs, Length(B.Rows)); B.Refs[High(B.Refs)] := X.Ref;
            end;
            AIDocAdd(C, B);
          end;
        aspAcceptance:
          if A[Q].Items <> nil then
          begin
            B := AIDocTable('ID' + #9 + PJT('Critério') + #9 + PJT('Como medir'));
            for N := 0 to High(A[Q].Items) do
            begin
              X := A[Q].Items[N]; S := T.FuncSpec[N].Id; V := X.Text; if (X.Name <> '') and (X.Name <> S) and (Pos(X.Name, V) = 0) then V := X.Name + ': ' + V;
              AIDocRow(B, [S, V, X.How], S);
            end;
            AIDocAdd(C, B);
          end;
        else
          for N := 0 to High(A[Q].Items) do
          begin
            X := A[Q].Items[N]; S := Joined(X.Name, Joined(X.Value, X.UnitName, ' '), ': '); S := Joined(S, X.Text, ': ');
            if X.How <> '' then S := Joined(S, X.How, ' ');
            if Joined(X.Ref, X.Source, ', ') <> '' then S := S + ' (' + Joined(X.Ref, Origin(X.Source), ', ') + ')';
            if Q = aspProcedure then S := IntToStr(N + 1) + ') ' + S else S := '• ' + S;
            AIDocAdd(C, AIDocText(S, X.Ref));
          end;
      end;
      if (A[Q].Text <> '') and (Q in [aspSpec, aspAcceptance]) then AIDocAdd(C, AIDocText(A[Q].Text));
      if C.Blocks = nil then AIDocAdd(C, AIDocText(PJT('Em branco.')));
    end;
    SetLength(Result, Length(Result) + 1); Result[High(Result)] := C;
  end;
end;

function PJSheetLine(P: TPJProject; T: TPJTask): string;
var I: Integer; S: string; X: TAISheetItem;
begin
  Result := KindCaption(T.Kind);
  if PJKindInfo(T.Kind).ToolName <> '' then Result := Result + ' • ' + PJKindInfo(T.Kind).ToolName;
  S := '';
  for I := 0 to P.LinkCount - 1 do if P.Links[I].ToId = T.Id then S := Joined(S, P.Links[I].FromId, ', ');
  if S <> '' then Result := Result + ' • ' + Format(PJT('depende de %s'), [S]);
  S := ''; for X in T.Sheet.Parts[aspRequirements].Items do S := Joined(S, X.Ref, ', ');
  if S <> '' then Result := Result + ' • ' + Format(PJT('atende %s'), [S]);
end;

end.
