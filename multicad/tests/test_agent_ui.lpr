program test_agent_ui;

{ CAD6: a faixa da peca feita por IA na janela de verdade, com uma IA de
  mentira. Uso: test_agent_ui [pasta_das_capturas] }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Graphics, Classes, SysUtils, fpjson, jsonparser, multisuite_agentmsg, multicad_types, multicad_document, multicad_occt, multicad_i18n,
  multicad_main, multicad_agentplan, multicad_agentbar, multicad_scriptpanel, multicad_textai, multicad_aiconfig, multisuite_i18n;

const
  SHEET = '{"purpose":{"text":"Esfera decorativa com suporte."},"spec":{"items":[{"name":"Diâmetro da esfera","value":"10","unit":"cm"},{"name":"Material","value":"ABS"}]}}';
  ASK = '{"perguntas":[{"pergunta":"Que tamanho tem o suporte?","medida":"Tamanho do suporte","opcoes":[{"resposta":"Diâmetro 60 mm, altura 20 mm","efeito":"Firme."},{"resposta":"Diâmetro 80 mm, altura 15 mm","efeito":"Mais baixo."}]}],"operacoes":[]}';
  LIST = '{"operacoes":[{"op":"extrudar","id":"base","nome":"Suporte","perfil":[{"forma":"circulo","diametro":"M2"}],"altura":"M3"},' +
    '{"op":"esfera","id":"bola","nome":"Esfera","diametro":"M1","altura_centro":"M1/2 + M3/2"},{"op":"filete","id":"quina","nome":"Quina de baixo","de":"base","lado":"base","raio":"M3/4/2"},{"op":"material","nome":"ABS"}],' +
    '"medidas":[{"nome":"Diâmetro da esfera","como":"diametro","de":"bola"},{"nome":"Material","como":"material"}]}';

  PROGRAM_ = '```pascal'#10'const'#10'  M1 = 100; { diâmetro }'#10'var'#10'  D, C: Integer;'#10'begin'#10'  D := EsbocoPlano(''frontal'');'#10'  Linha(0, 0, 0, M1, ''centro'');'#10 +
    '  Arco(0, M1/2, 0, 0, 0, M1);'#10'  Linha(0, M1, 0, 0);'#10'  C := Revolver(D, 360);'#10'  Renomear(C, ''Bola'');'#10'  Material(''ABS'');'#10'  Mostrar(''esfera inteira'');'#10'end.'#10'```'#10 +
    '```json'#10'{"perguntas":[],"medidas":[{"nome":"Diâmetro da esfera","como":"tamanho_x"},{"nome":"Material","como":"material"}]}'#10'```';

type
  TReply = class(TInterfacedObject, ICadPlanReply)
    FAnswer, FError: string;
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;
  TAI = class
    Next: string;
    Hold: Boolean;
    Calls: Integer;
    Said: string;
    function Ask(const ASystem, AUser: string): ICadPlanReply;
  end;

var
  Passed, Failed: Integer;
  Shots, Dir, Part, Err: string;
  F: TMainForm;
  Bar: TCadAgentBar;
  Panel: TCadScriptPanel;
  AI: TAI;
  Box: TSuiteAgentBox;
  L: TCadLang;
  Tops, N: Integer;
  S: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
end;

function TReply.Ready: Boolean; begin Result := not AI.Hold; end;
function TReply.Answer: string; begin Result := FAnswer; end;
function TReply.Error: string; begin Result := FError; end;

function TAI.Ask(const ASystem, AUser: string): ICadPlanReply;
var R: TReply;
begin
  Inc(Calls); Said := AUser; R := TReply.Create; R.FAnswer := Next; if Next = '' then R.FError := 'HTTP 503: servidor ocupado'; Result := R;
end;

procedure Wait(AState: TCadAgentState; AMax: Integer = 25000);
var T: QWord;
begin
  T := GetTickCount64;
  while (Bar.Agent.State <> AState) and (GetTickCount64 - T < AMax) do begin Application.ProcessMessages; Sleep(5); end;
  Application.ProcessMessages;
end;

procedure Shot(const AName: string);
var B: TBitmap; P: TPortableNetworkGraphic; I: Integer;
begin
  if Shots = '' then Exit;
  Bar.Agent.OnChanged(nil);
  for I := 1 to 3 do begin Application.ProcessMessages; Sleep(10); end;
  B := F.GetFormImage; P := TPortableNetworkGraphic.Create;
  try P.Assign(B); P.SaveToFile(IncludeTrailingPathDelimiter(Shots) + AName + '.png'); finally P.Free; B.Free; end;
end;

procedure Send(const AKind: string; O: TJSONObject; const AReply: string = '');
var Id: string;
begin
  if AKind = SAK_REQUEST then Box.Request := '';
  Id := Box.Send(AKind, O, AReply, Err); if Id = '' then raise Exception.Create(Err);
  if AKind = SAK_REQUEST then Box.Request := Id;
end;

procedure NewBar(const ATask: string);
begin
  FreeAndNil(Bar); Bar := TCadAgentBar.CreateFor(F, Part, Dir + ATask, @AI.Ask); Application.ProcessMessages;
end;

procedure Text(const AFile, AText: string);
var T: TStringList;
begin T := TStringList.Create; T.Text := AText; T.SaveToFile(AFile); T.Free; end;

function LastId(const AKind: string): string;
var M: TSuiteAgentMessage;
begin
  Result := '';
  repeat M := Box.Next; if M = nil then Break; if M.Kind = AKind then Result := M.Id; M.Free; until False;
end;

function StepsUndone: Integer;
begin
  Result := 0; while (F.Document.Count > 4) and (Result < 20) do begin F.DoUndo; Inc(Result); end;
end;

{ uma peca vazia na janela }
procedure Blank(const AName: string);
begin
  F.Document.NewPart; F.Document.FileName := AName; F.Rebuilder.Invalidate; F.RefreshModel; F.Document.Modified := False;
end;

{ o painel de baixo: o script, o registro e como comecar }
procedure TestPanel;
var L: TCadLang; I: Integer; S: string;
begin
  FreeAndNil(Bar); Part := Dir + 'T-0004_bola.mcad'; Blank(Part); CadSetLang(slPtBR);
  Panel := TCadScriptPanel.CreateFor(F, Part, Dir + 'T-0003.task.json', @AI.Ask); Bar := Panel.Bar; Bar.ForceReady; Application.ProcessMessages;
  Check(Panel.Visible and Bar.Visible and (Bar.Agent.State = casOffer) and (Pos('Gerar script e executar', Bar.ButtonCaption(0)) > 0), 'com tarefa, o painel abre com o botão de começar: ' + Bar.Caption_);
  Check((Pos('Diâmetro da esfera: 10 cm', Panel.Ask.Text) > 0) and not Panel.Ask.ReadOnly and (Panel.LogBox.Lines.Count >= 2), 'mostra o que a tarefa pede'); Shot('12_painel');
  AI.Next := PROGRAM_; AI.Hold := True; Bar.Press(0); I := 0; while (Pos('resposta há', Bar.Caption_) = 0) and (I < 600) do begin Application.ProcessMessages; Sleep(5); Inc(I); end;
  Check((Pos('resposta há', Bar.Caption_) > 0) and not Panel.RunButton.Enabled, 'enquanto a IA pensa, conta os segundos: ' + Bar.Caption_); Shot('13_painel_ia');
  AI.Hold := False; Wait(casDone);
  Check((Bar.Agent.State = casDone) and (Pos('Revolver(D, 360)', Panel.Script.Text) > 0) and FileExists(ChangeFileExt(Part, '.mcscript')), 'o script aparece, roda e fica salvo: ' + Bar.Caption_ + ' ' + Bar.Agent.Message_);
  Check((Pos('esfera inteira', Panel.LogBox.Text) > 0) and (Pos('10 cm', Panel.LogBox.Text) > 0) and (Pos('.mcscript', Panel.LogBox.Text) > 0) and (Panel.LogBox.Lines.Count > 10), 'o registro conta os passos, as medidas e o arquivo'); Shot('14_painel_pronto');
  { a tarefa pronta: a descricao continua ali, e aceita mudanca e texto comprido }
  Panel.Open(''); Check((Pos('Diâmetro da esfera: 10 cm', Panel.Ask.Text) > 0) and (F.Document.Count > 4), 'peça pronta, menu Script: a descrição vem preenchida');
  S := ''; for I := 1 to 400 do S := S + 'Observação comprida número ' + IntToStr(I) + '.' + LineEnding;
  Panel.Ask.Lines.Add('Parede de 3 mm'); Panel.Ask.Lines.Add(S); AI.Said := ''; Bar.Press(0); Wait(casDone);
  Check((Pos('Parede de 3 mm', AI.Said) > 0) and (Pos('número 400.', AI.Said) > 0) and (Bar.Agent.State = casDone), 'o que foi acrescentado chega inteiro à IA');
  { a pessoa muda o script }
  Panel.Script.Text := StringReplace(Panel.Script.Text, 'M1 = 100', 'M1 = 60', []); I := AI.Calls; Panel.RunButton.Click; Wait(casDone);
  Check((AI.Calls = I) and (Bar.Agent.State = casDone) and (Pos('x 60 mm (', Panel.LogBox.Text) > 0), 'Executar este script roda sem IA');
  Panel.Script.Text := 'begin nada end.'; Panel.RunButton.Click; Wait(casFailed);
  Check((Bar.Agent.State = casFailed) and (Pos('ERRO', Panel.LogBox.Text) > 0), 'o erro aparece no registro: ' + Bar.Caption_); Shot('15_painel_erro');
  for L := Low(TCadLang) to High(TCadLang) do
  begin
    CadSetLang(L); Bar.Agent.OnChanged(nil); Application.ProcessMessages;
    Check((L = slPtBR) or (Panel.RunButton.Caption <> 'Executar este script'), CAD_LANG_CODES[L] + ': ' + Panel.RunButton.Caption);
    if L = slDeDE then Shot('16_painel_de');
  end;
  CadSetLang(slPtBR);
  FreeAndNil(Panel); Bar := nil; Blank('');
  { sem tarefa }
  Panel := TCadScriptPanel.CreateFor(F, '', '', @AI.Ask); Bar := Panel.Bar; Application.ProcessMessages;
  Check(not Panel.Visible, 'sem tarefa o painel fica guardado'); Panel.Open(''); Application.ProcessMessages; Bar.ForceReady;
  Check(Panel.Visible and not Panel.Ask.ReadOnly, 'e abre pelo menu Script'); Shot('17_painel_livre');
  I := AI.Calls; Bar.Press(0); Check((AI.Calls = I) and (Bar.Agent.State = casIdle) and (Pos('ERRO', Panel.LogBox.Text) > 0), 'sem descrição, diz o que falta');
  Panel.Ask.Text := 'Uma esfera de 100 mm em ABS'; AI.Next := PROGRAM_; Bar.Press(0); Wait(casDone);
  Check((Bar.Agent.State = casDone) and (F.Document.Count > 4), 'a descrição vira peça: ' + Bar.Caption_); Shot('18_livre_pronto');
  { salvar com nome: o script vai junto, e o trabalho continua o mesmo }
  F.SaveTo(Dir + 'Minha bola.mcad'); Application.ProcessMessages;
  Check(FileExists(Dir + 'Minha bola.mcad') and FileExists(Dir + 'Minha bola.mcscript') and (Bar.Agent.State = casDone), 'ao salvar a peça, o script vai junto');
  S := Dir + 'outra2.mcad'; F.Document.SaveToFile(S, Err); F.Document.FileName := Dir + 'Minha bola.mcad'; F.OpenFile(S);
  Check((Bar.Agent <> nil) and (Bar.Agent.State = casIdle) and (Panel.Script.Text = '') and Panel.Visible, 'outra peça: o painel recomeça vazio');
  for I := 1 to 80 do begin Application.ProcessMessages; Sleep(10); end;
  Check((Pos('100 mm', Panel.Ask.Text) > 0) and (Pos('Bola', Panel.Ask.Text) > 0), 'peça pronta sem tarefa: descreve o que ela tem: ' + StringReplace(Panel.Ask.Text, LineEnding, ' / ', [rfReplaceAll])); Shot('19_peca_pronta');
  F.OpenFile(Dir + 'Minha bola.mcad'); for I := 1 to 80 do begin Application.ProcessMessages; Sleep(10); end;
  Check((Panel.Ask.Text = 'Uma esfera de 100 mm em ABS') and (Pos('Revolver', Panel.Script.Text) > 0), 'peça feita por descrição: volta a descrição e o script'); Shot('20_descricao_volta');
  Panel.Ask.Text := 'meu texto'; F.OpenFile(S); for I := 1 to 80 do begin Application.ProcessMessages; Sleep(10); end;
  Check(Panel.Ask.Text = 'meu texto', 'o que a pessoa escreveu não é trocado');
  FreeAndNil(Panel); Bar := nil; F.Document.Modified := False;
end;

begin
  if ParamCount > 0 then Shots := ParamStr(1);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mcad_agentui_' + IntToStr(GetProcessID) + DirectorySeparator; ForceDirectories(Dir);
  Part := Dir + 'T-0003_esfera.mcad';
  Text(Dir + 'T-0003.task.json', '{"format":"MultiProject.Task","schema_version":1,"task":"T-0003","name":"Esfera","short":"Esfera decorativa com suporte","tech_spec":{"text":"","items":[{"key":"Diâmetro da esfera","value":"10","unit":"cm"},{"key":"Material","value":"ABS","unit":""}]}}');
  RequireDerivedFormResource := False; Application.Initialize; Application.CreateForm(TMainForm, F); F.Show; Application.ProcessMessages;
  { sem OpenCascade a esfera na malha fina demora minutos }
  if not OcctAvailable then F.Rebuilder.ChordTol := 4;
  F.Document.FileName := Part; CadSetLang(slPtBR); AI := TAI.Create;
  Tops := F.View3D.Top;
  { sem tarefa }
  Check(StartCadAgent(F, '') = nil, 'sem tarefa não há faixa');
  { a configuracao da IA pode existir ou nao na maquina do teste: aqui ela e nova }
  NewBar('T-0003.task.json');
  Check(Bar.Visible and (Bar.Agent.State = casOffer) and (Pos('T-0003', Bar.Caption_) > 0), 'com a tarefa, oferece: ' + Bar.Caption_); Shot('1_oferece');
  Check(F.View3D.Top > Tops, 'a faixa ocupa o lugar dela');
  Bar.Press(2); Application.ProcessMessages; Check(not Bar.Visible and (F.View3D.Top = Tops) and (AI.Calls = 0), 'Agora não: some e devolve o espaço');
  NewBar('T-0003.task.json'); AI.Next := ASK; Bar.Press(0);
  if Bar.Agent.State = casNoAI then begin Shot('2_sem_ia'); Check(AI.Calls = 0, 'sem IA configurada: ' + Bar.Caption_); end;
  { daqui em diante a IA esta pronta }
  Bar.Agent.OnReady := nil; Bar.ForceReady; Bar.Agent.Accept; Wait(casWaiting);
  Check(Bar.AnswerBox.Visible and (Bar.AnswerBox.Items.Count = 2) and (F.Document.Count = 4), 'a pergunta aparece com as respostas prontas: ' + Bar.Caption_); Shot('3_pergunta_aqui');
  AI.Next := LIST; Bar.Press(0); Wait(casDrawing); Check(Bar.Agent.State = casDrawing, 'desenhando: ' + Bar.Caption_);
  N := 0; while (Bar.Agent.Plan.Done < 1) and (N < 500) do begin Application.ProcessMessages; Sleep(5); Inc(N); end; Check(Bar.Agent.State = casDrawing, 'a janela respira entre um passo e outro: ' + Bar.Caption_); Shot('4_desenhando');
  Wait(casDone); Check((Bar.Agent.State = casDone) and FileExists(Part) and FileExists(ChangeFileExt(Part, '.png')), 'pronto, salvo e com imagem: ' + Bar.Caption_); Shot('5_pronto');
  Check(StepsUndone = 4, 'quatro operações, quatro Ctrl+Z');
  Check(not DirectoryExists(SuiteAgentFolder(Part)), 'sem MultiProject não cria pasta de mensagens');

  { com o MultiProject }
  DeleteFile(Part); Box := TSuiteAgentBox.Create(SuiteAgentFolder(Part), sasProject, 'MultiProject', 'T-0003', 'A');
  Send(SAK_REQUEST, TJSONObject.Create(['artifact', ExtractFileName(Part), 'sheet', GetJSON(SHEET), 'sheet_sha256', StringOfChar('a', 64)]));
  FreeAndNil(Bar); F.Document.NewPart; F.Document.FileName := Part; F.Rebuilder.Invalidate; F.RefreshModel;
  AI.Next := ASK; NewBar('T-0003.task.json'); Bar.ForceReady; Bar.Agent.Accept; Wait(casWaiting);
  Check((Bar.Agent.State = casWaiting) and not Bar.AnswerBox.Visible, 'espera a resposta de lá: ' + Bar.Caption_); Shot('6_espera_multiproject');
  AI.Next := LIST; Send(SAK_ANSWER, TJSONObject.Create(['answer', 'Diâmetro 60 mm, altura 20 mm', 'origin', 'D-0001', 'origin_kind', 'developer', 'sheet', GetJSON(SHEET)]), LastId(SAK_QUESTION));
  Wait(casDrawing); N := 0; while (Bar.Agent.Plan.Done < 1) and (N < 500) do begin Application.ProcessMessages; Sleep(5); Inc(N); end;
  F.MarkModified; Check(Bar.Agent.State = casPaused, 'mexeu na peça: ' + Bar.Caption_); Shot('7_pausado');
  N := Bar.Agent.Plan.Done; for Tops := 1 to 60 do begin Application.ProcessMessages; Sleep(10); end; Check(Bar.Agent.Plan.Done = N, 'pausado não anda');
  Bar.Press(0); Wait(casDone); Check((Bar.Agent.State = casDone) and (LastId(SAK_RESULT) <> ''), 'continua e entrega: ' + Bar.Caption_); Shot('8_entregue');
  { IA fora do ar, e a pessoa assume }
  AI.Next := ''; Send(SAK_REQUEST, TJSONObject.Create(['artifact', ExtractFileName(Part), 'sheet', GetJSON(SHEET), 'sheet_sha256', StringOfChar('b', 64), 'adjust', 'mais alto']));
  Wait(casFailed); Check(Bar.Agent.State = casFailed, 'falha: ' + Bar.Caption_); Shot('9_falhou');
  Bar.Press(2); Application.ProcessMessages; Check((Bar.Agent.State = casHand) and Bar.Visible, 'assumida: ' + Bar.Caption_); Shot('10_assumida');
  { os 11 idiomas cabem e tem texto }
  for L := Low(TCadLang) to High(TCadLang) do
  begin
    CadSetLang(L); Bar.Agent.OnChanged(nil); S := Bar.ButtonCaption(0);
    if L in [slEnUS, slDeDE] then Shot('11_idioma_' + CAD_LANG_CODES[L]);
    Check((S <> '') and ((L = slPtBR) or (S <> 'Entregar ao MultiProject')), CAD_LANG_CODES[L] + ': ' + S);
  end;
  CadSetLang(slPtBR);
  { outro arquivo na janela: o agente solta a peca }
  S := Dir + 'outra.mcad'; F.Document.SaveToFile(S, Err); F.OpenFile(S);
  Check((Bar.Agent = nil) and not Bar.Visible and (F.Document.FileName = S), 'outro arquivo: a faixa sai, e nada é gravado nele');
  F.MarkModified; for N := 1 to 30 do begin Application.ProcessMessages; Sleep(10); end;
  F.Document.Modified := False;
  TestPanel;
  WriteLn(Format('PASS test_agent_ui: %d verificações, falhas=%d', [Passed + Failed, Failed]));
  Box.Free; F.Free; AI.Free;
  if Failed > 0 then Halt(1);
end.
