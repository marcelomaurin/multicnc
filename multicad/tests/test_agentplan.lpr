program test_agentplan;

{ CAD6: do pedido do MultiProject a peca pronta, sem janela. A IA e de mentira:
  devolve listas prontas. O MultiProject tambem: so a caixa de mensagens dele. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Interfaces,
  Classes, SysUtils, fpjson, jsonparser, multisuite_agentmsg, multicad_types, multicad_document, multicad_rebuild, multicad_occt,
  multicad_agentops, multicad_agentplan;

const
  PLATE_SHEET = '{"spec":{"items":[{"name":"Comprimento","value":"100","unit":"mm"},{"name":"Largura","value":"60","unit":"mm"},' +
    '{"name":"Espessura","value":"5","unit":"mm"},{"name":"Diâmetro dos quatro furos","value":"4","unit":"mm"},{"name":"Material","value":"PETG"}]},' +
    '"interfaces":{"items":[{"name":"Distância entre furos","value":"80","unit":"mm","text":"no comprimento"},{"name":"Distância entre furos na largura","value":"40","unit":"mm"}]}}';
  PLATE_PLAN = '{"operacoes":[{"op":"extrudar","id":"placa","nome":"Placa","perfil":[{"forma":"retangulo","tamanho":["M1","M2"]}],"altura":"M3"},' +
    '{"op":"furo","id":"f1","nome":"Furos da direita","em":{"face":"placa","lado":"topo"},"pontos":[["M5/2","M6/2"],["M5/2","-M6/2"]],"diametro":"M4","passante":true},' +
    '{"op":"furo","id":"f2","nome":"Furos da esquerda","em":{"face":"placa","lado":"topo"},"pontos":[["-M5/2","M6/2"],["-M5/2","-M6/2"]],"diametro":"M4","passante":true},' +
    '{"op":"material","nome":"PETG"}],' +
    '"medidas":[{"nome":"Comprimento","como":"tamanho_x"},{"nome":"Largura","como":"tamanho_y"},{"nome":"Espessura","como":"altura"},{"nome":"Diâmetro dos quatro furos","como":"diametro","de":"f1"},{"nome":"Material","como":"material"}]}';
  BALL_SHEET = '{"purpose":{"text":"Esfera decorativa com suporte."},"spec":{"items":[{"name":"Diâmetro da esfera","value":"10","unit":"cm"},{"name":"Material","value":"ABS"}]}}';
  BALL_ASK = '{"perguntas":[{"pergunta":"Que tamanho tem o suporte?","medida":"Tamanho do suporte","porque":"A ficha não diz.","opcoes":[{"resposta":"Diâmetro 60 mm, altura 20 mm","efeito":"Firme."}]}],"operacoes":[]}';
  BALL_PLAN = '{"operacoes":[{"op":"extrudar","id":"base","nome":"Suporte","perfil":[{"forma":"circulo","diametro":"M2"}],"altura":"M3"},' +
    '{"op":"esfera","id":"bola","nome":"Esfera","diametro":"M1","altura_centro":"M1/2 + M3/2"},{"op":"material","nome":"ABS"}],' +
    '"medidas":[{"nome":"Diâmetro da esfera","como":"diametro","de":"bola"},{"nome":"Material","como":"material"}]}';

type
  TReply = class(TInterfacedObject, ICadPlanReply)
    FAnswer, FError: string;
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;

  { uma peca, com os dois lados }
  TBench = class
    Dir, Part: string;
    Doc: TCadDocument;
    RB: TCadRebuilder;
    Agent: TCadAgent;
    Project: TSuiteAgentBox;
    Answers: TStringList;       // o que a IA vai responder, na ordem; '!' = erro
    Prompts: TStringList;
    AI: TCadAIReady;
    Models, Scripts: Integer;
    Log: TStringList;           // o registro que a pessoa ve; '!' na frente = erro
    Got: TList;
    constructor Create(const AName: string);
    destructor Destroy; override;
    procedure Open;
    procedure Shut;
    function Ask(const ASystem, AUser: string): ICadPlanReply;
    function Ready: TCadAIReady;
    procedure ModelChanged(Sender: TObject);
    procedure Logged(const AText: string; ABad: Boolean);
    procedure NewScript(Sender: TObject);
    procedure Request(const ASheet: string; const AAdjust: string = '');
    procedure Read;
    function Last(const AKind: string): TSuiteAgentMessage;
    function CountOf(const AKind: string): Integer;
    { anda ate sair do trabalho, ou N vezes }
    procedure Run(N: Integer = 300);
    { ate ter N operacoes na peca, e nao so na conferencia }
    procedure Draw(N: Integer);
    function Measure(const AName: string): string;
  end;

var
  Passed, Failed, Rooms: Integer;
  OutBuf: array[0..0] of Char;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
end;

function TReply.Ready: Boolean; begin Result := True; end;
function TReply.Answer: string; begin Result := FAnswer; end;
function TReply.Error: string; begin Result := FError; end;

constructor TBench.Create(const AName: string);
begin
  Inc(Rooms); Dir := IncludeTrailingPathDelimiter(GetTempDir) + Format('mcad_agent_%d_%d %s', [GetProcessID, Rooms, AName]) + DirectorySeparator;
  ForceDirectories(Dir); Part := Dir + 'T-0001_peça.mcad';
  Answers := TStringList.Create; Prompts := TStringList.Create; Got := TList.Create; Log := TStringList.Create; AI := carReady;
  Project := TSuiteAgentBox.Create(SuiteAgentFolder(Part), sasProject, 'MultiProject', 'T-0001', 'A');
end;

procedure TBench.Shut;
begin
  if Agent <> nil then Agent.Close;
  FreeAndNil(Agent); FreeAndNil(RB); FreeAndNil(Doc);
end;

destructor TBench.Destroy;
var I: Integer;
begin
  Shut; Project.Free; Answers.Free; Prompts.Free; Log.Free;
  for I := 0 to Got.Count - 1 do TObject(Got[I]).Free;
  Got.Free;
  inherited Destroy;
end;

procedure TBench.Open;
var E: string;
begin
  Shut; Doc := TCadDocument.Create; Doc.NewPart; RB := TCadRebuilder.Create(Doc);
  { sem OpenCascade a esfera na malha fina demora minutos }
  if not OcctAvailable then RB.ChordTol := 4;
  if FileExists(Part) then begin if not Doc.LoadFromFile(Part, E) then raise Exception.Create(E); end else Doc.FileName := Part;
  RB.Rebuild;
  Agent := TCadAgent.Create(Doc, RB, Part, Dir + 'T-0001.task.json', 'T-0001');
  Agent.OnAsk := @Ask; Agent.OnReady := @Ready; Agent.OnModel := @ModelChanged; Agent.OnLog := @Logged; Agent.OnScript := @NewScript; Agent.Start;
end;

function TBench.Ask(const ASystem, AUser: string): ICadPlanReply;
var R: TReply;
begin
  Prompts.Add(AUser); R := TReply.Create; Result := R;
  if Answers.Count = 0 then begin R.FError := 'sem resposta preparada'; Exit; end;
  if Answers[0] = '!' then R.FError := 'HTTP 503' else R.FAnswer := Answers[0];
  Answers.Delete(0);
end;

function TBench.Ready: TCadAIReady; begin Result := AI; end;
procedure TBench.ModelChanged(Sender: TObject); begin Inc(Models); end;

procedure TBench.Logged(const AText: string; ABad: Boolean);
begin if ABad then Log.Add('!' + AText) else Log.Add(AText); end;
procedure TBench.NewScript(Sender: TObject); begin Inc(Scripts); end;

procedure TBench.Request(const ASheet, AAdjust: string);
var O: TJSONObject; E: string;
begin
  O := TJSONObject.Create(['artifact', ExtractFileName(Part), 'sheet', GetJSON(ASheet), 'sheet_sha256', StringOfChar('a', 64)]);
  if AAdjust <> '' then O.Add('adjust', AAdjust);
  Project.Request := '';
  E := '';
  Project.Request := Project.Send(SAK_REQUEST, O, '', E);
  if E <> '' then raise Exception.Create(E);
end;

procedure TBench.Read;
var M: TSuiteAgentMessage;
begin
  repeat M := Project.Next; if M <> nil then Got.Add(M); until M = nil;
end;

function TBench.Last(const AKind: string): TSuiteAgentMessage;
var I: Integer;
begin
  Read; Result := nil;
  for I := 0 to Got.Count - 1 do if TSuiteAgentMessage(Got[I]).Kind = AKind then Result := TSuiteAgentMessage(Got[I]);
end;

function TBench.CountOf(const AKind: string): Integer;
var I: Integer;
begin
  Read; Result := 0;
  for I := 0 to Got.Count - 1 do if TSuiteAgentMessage(Got[I]).Kind = AKind then Inc(Result);
end;

procedure TBench.Run(N: Integer);
var I: Integer;
begin
  Agent.Tick;
  for I := 2 to N do if Agent.Working then Agent.Tick;
end;

procedure TBench.Draw(N: Integer);
var I: Integer;
begin
  for I := 1 to 300 do if (Agent.State <> casDrawing) or (Agent.Plan.Done < N) then Agent.Tick;
end;

function TBench.Measure(const AName: string): string;
var M: TSuiteAgentMessage; A: TJSONArray; I: Integer;
begin
  Result := ''; M := Last(SAK_RESULT); if M = nil then Exit;
  A := M.Body.Arrays['measures'];
  for I := 0 to A.Count - 1 do if A.Objects[I].Get('name', '') = AName then Result := Trim(A.Objects[I].Get('value', '') + ' ' + A.Objects[I].Get('unit', ''));
end;

function Names(D: TCadDocument): string;
var I: Integer;
begin
  Result := ''; for I := 4 to D.Count - 1 do Result := Result + D.Feature(I).Name + ';';
end;

procedure TestPlate;
var B: TBench; Whole, N70: string; S: TSuiteAgentMessage;
begin
  B := TBench.Create('placa');
  try
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open; B.Run;
    Check(B.Agent.State = casDone, 'placa terminada: ' + B.Agent.Message_);
    Check((B.Measure('Comprimento') = '100 mm') and (B.Measure('Largura') = '60 mm') and (B.Measure('Espessura') = '5 mm') and (B.Measure('Diâmetro dos quatro furos') = '4 mm') and (B.Measure('Material') = 'PETG'), 'medidas da peça na resposta');
    Check((B.Last(SAK_RESULT).Refused = sarNone) and (B.Last(SAK_RESULT).Body.Arrays['files'].Objects[0].Get('role', '') = 'primary') and FileExists(B.Part), 'resposta aceita pela caixa, com o arquivo');
    S := B.Last(SAK_STATUS); Check((S.Body.Get('step', 0) = 5) and (S.Body.Get('steps', 0) = 5), 'andamento até 5 de 5');
    Check(B.Models = 4, 'um passo de desfazer por operação'); Whole := Names(B.Doc);
    Check(B.Prompts.Count = 1, 'uma consulta à IA');
    { abrir de novo nao refaz nem responde outra vez }
    B.Open; B.Run(5); Check((B.Agent.State = casDone) and (B.CountOf(SAK_RESULT) = 1) and (B.Prompts.Count = 1), 'reaberto depois de pronto fica quieto');
    { pedido novo com a ficha mudada: refaz a propria peca sem perguntar }
    N70 := StringReplace(PLATE_SHEET, '"60"', '"70"', []);
    B.Request(N70); B.Answers.Add(PLATE_PLAN); B.Run;
    Check((B.Agent.State = casDone) and (B.Measure('Largura') = '70 mm') and (Names(B.Doc) = Whole), 'ficha com 70 muda a largura medida: ' + B.Measure('Largura'));
    { ajuste: a lista anterior vai junto }
    B.Request(N70, 'furos de 5 mm'); B.Answers.Add(StringReplace(PLATE_PLAN, '"diametro":"M4"', '"diametro":"M7"', [rfReplaceAll])); B.Run;
    Check((B.Agent.State = casDone) and (B.Measure('Diâmetro dos quatro furos') = '5 mm'), 'ajuste feito: ' + B.Measure('Diâmetro dos quatro furos') + ' ' + B.Agent.Message_);
    Check((Pos('furos de 5 mm', B.Prompts[2]) > 0) and (Pos('Furos da direita', B.Prompts[2]) > 0), 'a IA recebe o ajuste e a lista da peça atual');
    { peca mexida a mao depois: nao apaga sem perguntar }
    B.Doc.AddSketch('plane:2'); B.Doc.Modified := True; Whole := Names(B.Doc);
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Run;
    Check((B.Agent.State = casKeep) and (Names(B.Doc) = Whole), 'peça mudada à mão: pergunta antes de refazer');
    B.Agent.Accept; B.Run; Check((B.Agent.State = casDone) and (B.Measure('Largura') = '60 mm'), 'com o sim, refaz');
  finally B.Free; end;
end;

{ fecha em cada passo e abre de novo }
procedure TestResume;
var B: TBench; K: Integer; Whole: string; Ok: Boolean;
begin
  Whole := 'x'; Ok := True;
  for K := 0 to 4 do
  begin
    B := TBench.Create('retomar');
    try
      B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open;
      while B.Agent.State <> casDrawing do B.Agent.Tick;
      B.Run(K); if K = 0 then Whole := '';
      while (K > 0) and (B.Agent.Plan.Done < K) do B.Agent.Tick;
      if K = 2 then DeleteFile(SuiteAgentFolder(B.Part) + DirectorySeparator + 'a-alive.json');
      B.Open; B.Run;
      if K = 0 then Whole := Names(B.Doc);
      Ok := (B.Agent.State = casDone) and (Names(B.Doc) = Whole) and (B.Prompts.Count = 1) and (B.CountOf(SAK_RESULT) = 1) and (B.Measure('Largura') = '60 mm');
      Check(Ok, Format('fechado com %d operações prontas, termina igual: %s', [K, Names(B.Doc)]));
    finally B.Free; end;
  end;
end;

procedure TestQuestion;
var B: TBench; E: string; O: TJSONObject;
begin
  B := TBench.Create('esfera');
  try
    B.Request(BALL_SHEET); B.Answers.Add(BALL_ASK); B.Open; B.Run;
    Check((B.Agent.State = casWaiting) and (B.CountOf(SAK_QUESTION) = 1) and (B.Doc.Count = 4), 'medida que falta vira pergunta, e nada é desenhado');
    Check(B.Last(SAK_QUESTION).Body.Get('subject', '') = 'Tamanho do suporte', 'a pergunta diz o assunto');
    B.Open; B.Run(3); Check((B.Agent.State = casWaiting) and (B.CountOf(SAK_QUESTION) = 1) and (B.Agent.Question.Text <> ''), 'reaberto esperando: não pergunta de novo');
    O := TJSONObject.Create(['answer', 'Diâmetro 60 mm, altura 20 mm', 'origin', 'D-0001', 'origin_kind', 'developer', 'sheet', GetJSON(BALL_SHEET)]);
    if B.Project.Send(SAK_ANSWER, O, B.Last(SAK_QUESTION).Id, E) = '' then raise Exception.Create(E);
    B.Answers.Add(BALL_ASK); B.Answers.Add(BALL_PLAN); B.Run;
    Check((B.CountOf(SAK_QUESTION) = 1) and (Pos('já perguntou', B.Prompts[2]) > 0), 'a mesma pergunta duas vezes volta para a IA, e não para a pessoa');
    Check((B.Agent.State = casDone) and (B.Measure('Diâmetro da esfera') = '10 cm') and (B.Measure('Material') = 'ABS'), 'com a resposta, a esfera sai com 10 cm: ' + B.Measure('Diâmetro da esfera') + ' ' + B.Agent.Message_);
  finally B.Free; end;
end;

procedure TestTrouble;
var B: TBench; E, Whole, Snap: string; I: Integer;
begin
  B := TBench.Create('tropecos');
  try
    B.Request(PLATE_SHEET); B.Answers.Add('Claro, aqui vai.'); B.Answers.Add(StringReplace(PLATE_PLAN, '"M3"', '"7"', []));
    B.Answers.Add(StringReplace(PLATE_PLAN, '["M1","M2"]', '["M1","M1"]', [])); B.Answers.Add(PLATE_PLAN);
    B.Open; B.Run;
    Check((B.Agent.State = casDone) and (B.Prompts.Count = 4) and (B.Models = 4), 'três listas ruins são devolvidas à IA sem tocar na peça');
    Check((Pos('RECUSADA', B.Prompts[1]) > 0) and (Pos('Largura', B.Prompts[3]) > 0), 'a IA fica sabendo do motivo: ' + Copy(B.Prompts[3], Pos('RECUSADA', B.Prompts[3]), 120));
  finally B.Free; end;
  B := TBench.Create('falha');
  try
    B.Request(PLATE_SHEET); for I := 1 to 4 do B.Answers.Add('{}'); B.Open; B.Run;
    Check((B.Agent.State = casFailed) and (B.Prompts.Count = 4) and (B.Doc.Count = 4) and (B.CountOf(SAK_RESULT) = 0), 'quatro listas ruins: para e diz por quê: ' + B.Agent.Message_);
    B.Answers.Add('!'); B.Agent.Accept; B.Run; Check((B.Agent.State = casFailed) and (Pos('503', B.Agent.Message_) > 0), 'IA fora do ar');
    B.Answers.Add(PLATE_PLAN); B.Agent.Accept; B.Run; Check(B.Agent.State = casDone, 'tentar de novo funciona');
  finally B.Free; end;
  B := TBench.Create('sem ia');
  try
    B.AI := carMissing; B.Request(PLATE_SHEET); B.Open; B.Run; Check((B.Agent.State = casNoAI) and (B.Prompts.Count = 0), 'sem IA configurada');
    B.AI := carConsent; B.Agent.Accept; B.Run; Check((B.Agent.State = casConsent) and (B.Prompts.Count = 0), 'sem permissão a ficha não sai');
    B.AI := carReady; B.Answers.Add(PLATE_PLAN); B.Agent.Accept; B.Draw(2); Snap := B.Doc.ToJSON; B.Agent.Tick;
    { a pessoa desfez a ultima operacao }
    Whole := Names(B.Doc); B.Doc.LoadFromJSON(Snap, E); B.Doc.FileName := B.Part; B.RB.Invalidate; B.RB.Rebuild; B.Agent.UserEdited; B.Run(3);
    Check((B.Agent.State = casPaused) and (B.Agent.Plan.Done = 3), 'mexeu na peça, pausa');
    B.Agent.Continue_; Check(B.Agent.Plan.Done = 2, 'o que ela desfez volta para a fila'); B.Run;
    Check((B.Agent.State = casDone) and (Names(B.Doc) = Whole) and (B.Last(SAK_RESULT).Body.Arrays['differences'].Count = 1), 'continua dali e conta que houve mudança à mão: ' + Names(B.Doc));
  finally B.Free; end;
  B := TBench.Create('cancelar');
  try
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open; B.Draw(1);
    B.Agent.Stop; B.Run(5); Check((B.Agent.State = casStopped) and not B.Agent.Cancelled and (B.Agent.Plan.Done = 1), 'Parar para na hora');
    B.Agent.Continue_; B.Agent.Tick; Check(B.Agent.Plan.Done = 2, 'e Continuar segue dali');
    B.Project.Send(SAK_CANCEL, TJSONObject.Create(['reason', 'A ficha mudou.']), '', E); B.Run(5);
    Check(B.Agent.Cancelled and (B.Agent.Plan.Done = 2) and (B.CountOf(SAK_RESULT) = 0), 'cancelado no MultiProject');
  finally B.Free; end;
  B := TBench.Create('assumir');
  try
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open; B.Draw(3);
    B.Agent.UserEdited; B.Agent.TakeOver; B.Run(5); Check((B.Agent.State = casHand) and (B.CountOf(SAK_RESULT) = 0), 'assumir a peça: o agente não mexe mais');
    B.Agent.Deliver; Check((B.Agent.State = casDone) and (B.Measure('Largura') = '60 mm'), 'entregar a peça assumida, com as medidas');
  finally B.Free; end;
  { a pessoa desenha enquanto a IA pensa }
  B := TBench.Create('enquanto pensa');
  try
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open; B.Agent.Tick; B.Doc.AddSketch('plane:2'); B.Agent.UserEdited; Whole := Names(B.Doc); B.Run;
    Check((B.Agent.State = casKeep) and (Names(B.Doc) = Whole), 'desenho feito enquanto a IA pensa não é apagado');
  finally B.Free; end;
end;

{ so --task, sem pedido }
procedure TestLocal;
var B: TBench; L: TStringList;
begin
  B := TBench.Create('local');
  try
    B.Open; Check(B.Agent.State = casIdle, 'sem tarefa nada muda');
    L := TStringList.Create;
    L.Text := '{"format":"MultiProject.Task","schema_version":1,"task":"T-0001","name":"Esfera","short":"Esfera decorativa com suporte",' +
      '"tech_spec":{"text":"","items":[{"key":"Diâmetro da esfera","value":"10","unit":"cm"},{"key":"Material","value":"ABS","unit":""}]}}';
    L.SaveToFile(B.Dir + 'T-0001.task.json'); L.Free;
    B.Open; Check((B.Agent.State = casOffer) and B.Agent.LocalMode, 'com a tarefa, oferece desenhar');
    B.Run(3); Check(B.Prompts.Count = 0, 'e não começa sozinho');
    B.Answers.Add(BALL_ASK); B.Agent.Accept; B.Run; Check(B.Agent.State = casWaiting, 'pergunta aqui mesmo');
    B.Answers.Add(BALL_PLAN); B.Agent.AnswerHere('Diâmetro 60 mm, altura 20 mm'); B.Run;
    Check((B.Agent.State = casDone) and (Names(B.Doc) <> '') and FileExists(B.Part) and not DirectoryExists(SuiteAgentFolder(B.Part)), 'desenha e salva, sem criar pasta de mensagens: ' + B.Agent.Message_);
  finally B.Free; end;
end;

const
  ROUND_SHEET = '{"purpose":{"text":"Esfera decorativa."},"spec":{"items":[{"name":"Diâmetro da esfera","value":"10","unit":"cm"},{"name":"Furo","value":"8","unit":"mm"}]}}';
  ROUND_JSON = '```json'#10'{"perguntas":[],"medidas":[{"nome":"Diâmetro da esfera","como":"tamanho_x"},{"nome":"Furo","como":"diametro","de":"Furo"}]}'#10'```';

{ ASize: a conta do diametro. AHole: a do furo }
function RoundScript(const ASize, AHole: string): string;
begin
  Result := 'const'#10'  M1 = 100;'#10'  M2 = 8;'#10'var'#10'  D, C: Integer;'#10'  T: Double;'#10'begin'#10'  T := ' + ASize + ';'#10 +
    '  D := EsbocoPlano(''frontal'');'#10'  Linha(0, 0, 0, T, ''centro'');'#10'  Arco(0, T/2, 0, 0, 0, T);'#10'  Linha(0, T, 0, 0);'#10 +
    '  C := Revolver(D, 360);'#10'  Renomear(C, ''Bola'');'#10'  EsbocoAltura(0);'#10'  Circulo(0, 0, ' + AHole + ');'#10'  C := CortarTudo;'#10'  Renomear(C, ''Furo'');'#10 +
    '  Mostrar(''furo pelo centro'');'#10'end.';
end;

function RoundAnswer(const ASize, AHole: string): string;
begin Result := '```pascal'#10 + RoundScript(ASize, AHole) + #10'```'#10 + ROUND_JSON; end;

function FileText(const AFile: string): string;
var L: TStringList;
begin L := TStringList.Create; try L.LoadFromFile(AFile); Result := L.Text; finally L.Free; end; end;

{ a peca por programa em Pascal }
procedure TestScript;
var B: TBench; F, Whole: string; A: TJSONArray; I: Integer; Ok: Boolean;
begin
  B := TBench.Create('script');
  try
    F := ChangeFileExt(B.Part, '.mcscript');
    B.Request(ROUND_SHEET);
    B.Answers.Add(RoundAnswer('M1', '37'));                                                       // medida inventada
    B.Answers.Add(StringReplace(RoundAnswer('M1', 'M2'), 'CortarTudo', 'CortaTudo', []));          // comando que nao existe
    B.Answers.Add(RoundAnswer('M1/2', 'M2'));                                                      // roda, mas sai com 50 mm
    B.Answers.Add(RoundAnswer('M1', 'M2'));
    B.Open; B.Run;
    Check(B.Agent.State = casDone, 'esfera por script terminada: ' + B.Agent.Message_);
    Check((B.Prompts.Count = 4) and (Pos('37', B.Prompts[1]) > 0) and (Pos('CortaTudo', B.Prompts[2]) > 0) and (Pos('Diâmetro da esfera', Copy(B.Prompts[3], Pos('RECUSADA', B.Prompts[3]), 400)) > 0),
      'medida inventada, erro do programa e medida errada voltam para a IA');
    Check((B.Measure('Diâmetro da esfera') = '10 cm') and (B.Measure('Furo') = '8 mm'), 'medidas do sólido: ' + B.Measure('Diâmetro da esfera') + ', ' + B.Measure('Furo'));
    Check(FileExists(F) and (Trim(FileText(F)) = Trim(AdjustLineBreaks(RoundScript('M1', 'M2')))), 'o script fica ao lado da peça, com o nome dela');
    A := B.Last(SAK_RESULT).Body.Arrays['files']; Ok := False;
    for I := 0 to A.Count - 1 do if A.Objects[I].Get('role', '') = 'script' then Ok := (A.Objects[I].Get('path', '') = ExtractFileName(F)) and (Length(A.Objects[I].Get('sha256', '')) = 64);
    Check(Ok and (B.Last(SAK_RESULT).Refused = sarNone), 'o MultiProject recebe o nome do script');
    Ok := False; for I := 0 to B.Log.Count - 1 do Ok := Ok or (Pos('furo pelo centro', B.Log[I]) > 0);
    Check(Ok and (B.Scripts = 4) and (B.Log.Count > 20), 'o registro conta cada passo: ' + IntToStr(B.Log.Count) + ' linhas');
    Whole := Names(B.Doc); Check((Pos('Bola;', Whole) > 0) and (Pos('Furo;', Whole) > 0), 'a árvore fica editável: ' + Whole);
    { ajuste: programa novo, e o anterior guardado }
    B.Request(ROUND_SHEET, 'furo de 12 mm'); B.Answers.Add(RoundAnswer('M1', 'M3')); B.Answers[0] := StringReplace(B.Answers[0], 'M2 = 8;', 'M2 = 8;'#10'  M3 = 12;', []); B.Run;
    Check((B.Agent.State = casDone) and (B.Measure('Furo') = '12 mm') and FileExists(ChangeFileExt(F, '') + ' (anterior 1).mcscript'), 'ao refazer, o script anterior é guardado: ' + B.Measure('Furo') + ' ' + B.Agent.Message_);
    Check(Pos('Revolver(D, 360)', B.Prompts[4]) > 0, 'a IA recebe o script da peça atual');
    { a pessoa muda o programa e roda, sem IA }
    I := B.Prompts.Count; B.Agent.RunHere(RoundScript('M1', 'M2*2')); B.Run;
    Check((B.Agent.State = casDone) and (B.Prompts.Count = I) and (Pos('M2*2', FileText(F)) > 0), 'o script mudado pela pessoa roda sem IA: ' + B.Agent.Message_);
    Whole := B.Doc.ToJSON; B.Agent.RunHere('begin isto nao compila end.'); B.Run;
    Check((B.Agent.State = casFailed) and (B.Doc.ToJSON = Whole) and (B.Prompts.Count = I), 'script com erro não toca na peça nem chama a IA: ' + B.Agent.Message_);
  finally B.Free; end;
  { o projeto refeito na mesma pasta, com a peca aberta }
  B := TBench.Create('pasta nova');
  try
    B.Request(PLATE_SHEET); B.Answers.Add(PLATE_PLAN); B.Open; B.Run; F := SuiteAgentFolder(B.Part);
    if not RenameFile(F, F + '.antes-1') then raise Exception.Create('renomear ' + F);
    B.Project.Free; B.Project := TSuiteAgentBox.Create(F, sasProject, 'MultiProject', 'T-0001', 'A');
    B.Request(ROUND_SHEET); B.Answers.Add(RoundAnswer('M1', 'M2')); Sleep(1100); B.Run;
    Check((B.Agent.State = casDone) and (Pos('Bola;', Names(B.Doc)) > 0) and (B.Measure('Furo') = '8 mm'), 'pasta de mensagens trocada: atende o pedido novo ' + Names(B.Doc) + B.Agent.Message_);
  finally B.Free; end;
  { a pessoa muda o texto da tarefa e gera de novo }
  B := TBench.Create('mudado aqui');
  try
    B.Request(ROUND_SHEET); B.Answers.Add(RoundAnswer('M1', 'M2')); B.Open; B.Run;
    B.Answers.Add(StringReplace(RoundAnswer('M1', 'M3'), 'M2 = 8;', 'M2 = 8;'#10'  M3 = 12;', [])); B.Agent.Extra('Furo: 12 mm'); B.Agent.Again_; B.Run;
    Check((B.Agent.State = casDone) and (B.CountOf(SAK_RESULT) = 2) and (B.Measure('Furo') = '12 mm'), 'mudança escrita no MultiCAD vale mais que a ficha: ' + B.Measure('Furo') + ' ' + B.Agent.Message_);
    Check((Pos('Furo: 12 mm', B.Prompts[1]) > 0) and (Pos('Revolver(D, 360)', B.Prompts[1]) > 0), 'e a IA recebe a mudança e o script atual');
  finally B.Free; end;
  { fechado no meio do desenho }
  B := TBench.Create('script retomado');
  try
    B.Request(ROUND_SHEET); B.Answers.Add(RoundAnswer('M1', 'M2')); B.Open; B.Draw(2); B.Open; B.Run;
    Check((B.Agent.State = casDone) and (B.Prompts.Count = 1) and (Pos('Furo;', Names(B.Doc)) > 0) and (B.Measure('Diâmetro da esfera') = '10 cm'), 'fechado no meio, continua o mesmo script: ' + Names(B.Doc) + B.Agent.Message_);
  finally B.Free; end;
end;

{ sem tarefa: a pessoa escreve o que quer }
procedure TestFree;
var B: TBench; E: string;
begin
  B := TBench.Create('livre');
  try
    B.Open; FreeAndNil(B.Agent); B.Doc.FileName := '';
    B.Agent := TCadAgent.Create(B.Doc, B.RB, '', '', '');
    B.Agent.OnAsk := @B.Ask; B.Agent.OnReady := @B.Ready; B.Agent.OnModel := @B.ModelChanged; B.Agent.OnLog := @B.Logged; B.Agent.Start;
    B.Agent.Accept; Check((B.Agent.State = casIdle) and (B.Prompts.Count = 0), 'sem descrição não há pedido');
    B.Agent.Describe('Uma esfera de 100 mm com furo de 8 mm'); B.Answers.Add(RoundAnswer('M1', 'M2')); B.Agent.Accept; B.Run;
    Check((B.Agent.State = casDone) and (Pos('Bola;', Names(B.Doc)) > 0) and (Pos('Uma esfera de 100 mm', B.Prompts[0]) > 0), 'a descrição vira peça: ' + B.Agent.Message_);
    Check(B.Agent.ScriptFile = '', 'sem nome de peça, nenhum arquivo aparece');
    if not B.Doc.SaveToFile(B.Dir + 'Minha bola.mcad', E) then raise Exception.Create(E);
    B.Agent.Saved; Check(FileExists(B.Dir + 'Minha bola.mcscript'), 'ao salvar a peça, o script vai junto');
    Check((CadScriptWish(FileText(B.Dir + 'Minha bola.mcscript')) = 'Uma esfera de 100 mm com furo de 8 mm'), 'com a descrição no começo do arquivo');
    B.Agent.RunHere(FileText(B.Dir + 'Minha bola.mcscript')); B.Run; Check(B.Agent.State = casDone, 'e o arquivo com a descrição roda: ' + B.Agent.Message_);
    B.Doc.AddSketch('plane:2'); B.Agent.UserEdited; E := Names(B.Doc); B.Agent.Again_;
    Check((B.Agent.State = casKeep) and (B.Prompts.Count = 1) and (Names(B.Doc) = E), 'gerar de novo pergunta antes de apagar o que a pessoa fez');
  finally B.Free; end;
end;

begin
  SetTextBuf(Output, OutBuf, 1);
  TestPlate; TestResume; TestQuestion; TestTrouble; TestLocal; TestScript; TestFree;
  WriteLn(Format('PASS test_agentplan: %d verificações, falhas=%d, OpenCascade=%s', [Passed + Failed, Failed, BoolToStr(OcctAvailable, True)]));
  if Failed > 0 then Halt(1);
end.
