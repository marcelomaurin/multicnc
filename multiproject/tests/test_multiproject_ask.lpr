program test_multiproject_ask;

{ MA01: a IA responde sem travar a janela, contra o servidor simulado.
  Uso: xvfb-run -a python3 tests/fake_llm_server.py tests/test_multiproject_ask [--shot prefixo]
  Mede o atraso de um temporizador durante a espera, cancela, troca de projeto,
  provoca cada falha da tabela e fecha o programa no meio de um pedido. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Process, IniFiles,
  multisuite_i18n, multisuite_controls, multiproject_types, multiproject_document, multiproject_conflicts, aiconflictlog, multiproject_main, multiproject_dpi,
  multiproject_ask, multiproject_reach, multiproject_chat, aichatview, aireferencelog, multiproject_analyst, aisurvey, multiproject_feasibility, aifeasibilitylog, aidocversions, multiproject_projectdoc, multiproject_docpanel, aitasksheet, multiproject_json, multiproject_approval, multiproject_sheet, multiproject_sheet_ai, multiproject_sheetpanel, multiproject_revpanel, multiproject_review, multiproject_servo_sample, Math, multisuite_agentmsg, multiproject_agents, multiproject_agentcards, multiproject_fake_agent, aistepbar;

type
  { bate a cada 25 ms; a maior distancia entre batidas e quanto a janela parou }
  THeart = class
    Last: QWord;
    Worst: Integer;
    procedure Beat(Sender: TObject);
    function Yes(const ATitle, AText: string): Boolean;
    procedure OnException(Sender: TObject; E: Exception);
  end;

  TScript = class
    Step: Integer;
    Mark: QWord;
    Finished: Boolean;
    procedure Advice(Sender: TObject);
  end;

const
  SECRET = 'chave-secreta-123';

var
  Passed, Failed: Integer;
  F: TMultiProjectForm;
  Heart: THeart;
  Beater: TTimer;
  ShotPrefix, Port, Config: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure THeart.Beat(Sender: TObject);
var T: QWord;
begin
  T := GetTickCount64;
  if (Last <> 0) and (T - Last > Worst) then Worst := T - Last;
  Last := T;
end;

function THeart.Yes(const ATitle, AText: string): Boolean;
begin
  Result := Pos(SECRET, AText) = 0;
end;

procedure THeart.OnException(Sender: TObject; E: Exception);
begin
  Writeln('EXCECAO NA TELA: ', E.ClassName, ': ', E.Message); DumpExceptionBackTrace(Output);
  Halt(2);
end;

procedure Pump(Ms: Integer);
var T: QWord;
begin
  T := GetTickCount64;
  repeat Application.ProcessMessages; Sleep(2); until GetTickCount64 - T >= Ms;
end;

procedure Shot(const AName: string);
var Output: string;
begin
  if ShotPrefix = '' then Exit;
  Pump(60);
  RunCommand('import', ['-window', 'root', ShotPrefix + AName + '.png'], Output);
end;

procedure Use(const AModel: string; ATimeout: Integer = 20000; const APort: string = '');
var Ini: TIniFile; P: string;
begin
  if APort = '' then P := Port else P := APort;
  DeleteFile(Config);
  if AModel = '' then Exit;
  Ini := TIniFile.Create(Config);
  try
    Ini.WriteString('LLM', 'Provider', 'OpenAI-compatible');
    Ini.WriteString('LLM', 'Model', AModel);
    Ini.WriteString('LLM', 'Token', SECRET);
    Ini.WriteString('LLM', 'URL', 'http://127.0.0.1:' + P + '/v1/chat/completions');
    Ini.WriteInteger('LLM', 'Timeout', ATimeout);
  finally
    Ini.Free;
  end;
end;

function WaitIdle(Ms: Integer): Boolean;
var T: QWord;
begin
  T := GetTickCount64;
  while F.Asker.Busy and (GetTickCount64 - T < Ms) do Pump(20);
  Result := not F.Asker.Busy;
end;

procedure TestTexts;
begin
  Check(PJWaitText(300, 'Lendo', False) = '•  •  •', 'ate 1 s, os pontos');
  Check(PJWaitText(2000, 'Lendo', False) = 'Lendo', 'ate 5 s, so a frase');
  Check(PJWaitText(12000, 'Lendo', False) = 'Lendo  (12 s)', 'depois de 5 s, o tempo');
  Check(Pos('incompleta', PJWaitText(8000, 'Lendo', True)) > 0, 'segunda tentativa');
  Check(Pos('demorando', PJWaitText(46000, 'Lendo', False)) > 0, 'depois de 45 s');
  Check(PJClassifyAsk('HTTP 401: x') = afKey, '401'); Check(PJClassifyAsk('HTTP 403: x') = afKey, '403');
  Check(PJClassifyAsk('HTTP 429: x') = afLimit, '429'); Check(PJClassifyAsk('HTTP 500: x') = afOther, '500');
  Check(PJClassifyAsk('Erro HTTP na requisicao AI: Connect to x:1 failed.') = afNetwork, 'rede');
  Check(PJClassifyAsk('Erro HTTP na requisicao AI: Host name resolution failed') = afNetwork, 'endereco errado');
end;

procedure TestFluent;
var I, N: Integer; T: QWord;
begin
  F.LoadExample;
  N := F.Doc.Count;
  Use('lento10');
  Pump(100);
  F.SideAIButton.Click;
  Check(F.Asker.Busy and F.AskPanel.Visible and (F.AskPanel.Text = '•  •  •'), 'os pontos aparecem na hora: ' + F.AskPanel.Text);
  Check(not F.SideAIButton.Enabled and not F.SideNowButton.Enabled and (F.SideAIButton.Hint = 'Aguardando a resposta'), 'o que usa a IA fica apagado, com o motivo');
  Heart.Last := 0; Heart.Worst := 0; Beater.Enabled := True;
  T := GetTickCount64;
  for I := 1 to 8 do
  begin
    { um gesto de cada vez, como a pessoa faz }
    F.ShowView(I mod 4); Pump(50);
    F.ShowStep(1 + I mod 4); Pump(50);
    F.SelectTask('T-0005'); Pump(50);
    F.Repaint; Pump(50);
  end;
  Pump(400);
  Check(F.AskPanel.Text = 'Montando as tarefas', 'uma frase verdadeira: ' + F.AskPanel.Text);
  Check(not F.AskPanel.Button(0).Visible, 'sem Cancelar no comeco');
  F.InsertClickForTest;
  Check(F.Doc.Count = N + 1, 'editar a mao continua livre');
  while GetTickCount64 - T < 6300 do Pump(50);
  Check(Pos('Montando as tarefas  (6 s)', F.AskPanel.Text) = 1, 'com o tempo: ' + F.AskPanel.Text);
  Check(F.AskPanel.Button(0).Visible and (F.AskPanel.Button(0).Caption = 'Cancelar'), 'Cancelar depois de 5 s');
  Shot('espera');
  F.ShowStep(4);
  F.ActiveControl := nil;
  Check(WaitIdle(9000), 'a resposta chega');
  Pump(100);
  Beater.Enabled := False;
  Check(Heart.Worst <= 200, Format('a janela nunca parou mais de 200 ms durante 10 s: %d ms', [Heart.Worst]));
  Check(F.Doc.Count = N + 3, Format('duas tarefas sugeridas entram: %d', [F.Doc.Count - N - 1]));
  Check(not F.AskPanel.Visible and F.SideAIButton.Enabled, 'a faixa some e os botoes voltam');
  Writeln(Format('  maior parada da janela: %d ms', [Heart.Worst]));
end;

procedure TestCancelAndSwitch;
var N: Integer; T: QWord;
begin
  F.LoadExample; N := F.Doc.Count;
  Use('lento10');
  F.SideAIButton.Click;
  Pump(5300);
  T := GetTickCount64;
  F.AskPanel.Button(0).Click;
  Check((GetTickCount64 - T < 500) and not F.Asker.Busy and F.SideAIButton.Enabled, 'Cancelar libera na hora');
  Check(F.AskPanel.Text = 'Envio cancelado.', 'linha cinza: ' + F.AskPanel.Text);
  { projeto trocado com pedido no ar }
  Use('lento2');
  F.SideAIButton.Click; Pump(200);
  F.NewProject;
  Check(not F.Asker.Busy and not F.AskPanel.Visible, 'trocar de projeto cancela');
  Pump(2600);
  Check((F.Doc.Count = 0) and (F.AskPanel.Mode = pmHidden), 'resposta atrasada nao aparece no projeto seguinte');
  F.LoadExample;
  Pump(3000);
  Check(F.Doc.Count = N, 'nem a cancelada');
  { digitando na pagina da tarefa: espera o clique }
  Use('bom');
  F.SelectTask('T-0002'); F.ShowStep(PAGE_TASK); F.TName.Text := 'Nome em curso';
  F.SideAIButton.Click;
  Check(WaitIdle(5000), 'resposta com a pagina aberta'); Pump(50);
  Check((F.TName.Text = 'Nome em curso') and (F.Doc.Count = N) and (F.AskPanel.Mode = pmReady), 'nao apaga o que esta sendo escrito');
  Shot('pronta');
  F.AskPanel.Button(0).Click; Pump(50);
  Check((F.Doc.Count = N + 2) and not F.AskPanel.Visible, 'Ver as sugestoes traz as tarefas');
end;

procedure Fault(const AModel, AText, AButton0, AButton1, AName: string; ATimeout: Integer = 20000; const APort: string = '');
var N: Integer;
begin
  F.LoadExample; N := F.Doc.Count;
  Use(AModel, ATimeout, APort);
  F.SideAIButton.Click;
  Check(WaitIdle(15000), AName + ': terminou'); Pump(50);
  Check((F.AskPanel.Mode = pmFailed) and (Pos(AText, F.AskPanel.Text) = 1), AName + ': ' + F.AskPanel.Text);
  Check(Pos('Nada mudou no projeto.', F.AskPanel.Text) > 0, AName + ' diz que nada se perdeu');
  Check((F.AskPanel.Button(0).Visible = (AButton0 <> '')) and ((AButton0 = '') or (F.AskPanel.Button(0).Caption = AButton0)), AName + ': botao ' + AButton0);
  Check((F.AskPanel.Button(1).Visible = (AButton1 <> '')) and ((AButton1 = '') or (F.AskPanel.Button(1).Caption = AButton1)), AName + ': botao ' + AButton1);
  Check(Pos(SECRET, F.AskPanel.Detail) = 0, AName + ': a chave nao aparece no detalhe: ' + F.AskPanel.Detail);
  Check(F.AskPanel.WantedHeight <= F.AskPanel.Height, AName + ': o texto cabe na faixa');
  Check((F.Doc.Count = N) and F.SideAIButton.Enabled, AName + ': projeto igual e botoes livres');
  Shot('falha_' + AName);
end;

procedure TestFaults;
var Why: string; T: QWord;
begin
  { no Windows a recusa so chegava depois do tempo limite inteiro }
  Check(PJCanReach('http://127.0.0.1:' + Port + '/v1', 5000, Why) and (Why = ''), 'IA ligada atende: ' + Why);
  T := GetTickCount64;
  Check(not PJCanReach('http://127.0.0.1:1/v1', 5000, Why) and (GetTickCount64 - T < 4000) and (PJClassifyAsk(Why) = afNetwork), Format('IA desligada: recusa em %d ms: %s', [GetTickCount64 - T, Why]));
  Check(PJCanReach('', 5000, Why), 'sem endereco, quem pergunta decide');
  Fault('', 'Nenhuma IA configurada ainda.', '', 'Configurar', 'sem_config');
  Fault('bom', 'Não consegui falar com a IA em 127.0.0.1:1.', 'Tentar de novo', 'Conferir a configuração', 'rede', 20000, '1');
  Fault('erro401', 'A chave da IA foi recusada.', '', 'Conferir a chave', 'chave');
  Check(Pos('401', F.AskPanel.Detail) > 0, 'o detalhe tecnico guarda o codigo: ' + F.AskPanel.Detail);
  Fault('erro429', 'A IA pediu para esperar um pouco.', 'Tentar de novo', '', 'limite');
  Fault('mudo', 'A IA não respondeu em 2 segundos.', 'Tentar de novo', '', 'tempo', 1000);
  Fault('erro500', 'A IA devolveu um erro.', 'Tentar de novo', '', 'servidor');
  Fault('ruim', 'A IA respondeu, mas não de um jeito que eu consiga usar.', 'Tentar de novo', '', 'contrato');
  Fault('sopensa', 'A IA gastou o limite pensando e não chegou a escrever.', 'Tentar de novo', '', 'limite_pensando');
  { tentar de novo, agora com a IA boa }
  Use('bom');
  F.AskPanel.Button(0).Click;
  Check(WaitIdle(5000), 'tentou de novo'); Pump(50);
  Check((F.AskPanel.Mode = pmReady) or (F.Doc.Count = 19), 'tentar de novo funciona');
end;

procedure TestChat;
var C: TPJChatPanel; Mark: QWord;

  function ItemText(const AId: string): string;
  var K: Integer;
  begin
    K := C.View.IndexOfId(AId);
    if K < 0 then Result := '' else Result := C.View.Item(K).Title + ' ' + C.View.Item(K).Text;
  end;

  procedure Press(const AId: string; AButton: Integer);
  begin
    C.View.PressButton(C.View.IndexOfId(AId), AButton);
  end;

begin
  C := F.Chat;
  F.NewProject(pmAssisted); F.ShowStep(0); F.ShowChat; Pump(50);
  Use('lento2');
  C.Input.Text := 'Quero um suporte de celular';
  C.SendButton.Click;
  Check((Trim(C.Input.Text) = '') and (Pos('Quero um suporte', ItemText('f0')) > 0), 'a fala entra na conversa na hora');
  Check(not F.Asker.Busy and (Pos('Nenhum arquivo', ItemText('permissao')) > 0) and C.WaitsPerson, 'pede permissao dentro da conversa: ' + ItemText('permissao'));
  Shot('analista_permissao');
  Press('permissao', 1);
  Check(not F.Asker.Busy and (Trim(C.Input.Text) = 'Quero um suporte de celular') and (C.View.IndexOfId('permissao') < 0), 'agora nao devolve o texto e nada sai');
  C.SendButton.Click;
  Press('permissao', 0);
  Check(F.Asker.Busy and (C.View.IndexOfId('espera') >= 0), 'com o sim, envia');
  Check(not C.SendButton.Enabled and C.Input.Enabled, 'so o envio fica apagado');
  C.Input.Text := 'E tem mais uma coisa';
  F.ShowStep(2); Pump(200); F.ShowStep(0); F.ShowChat;
  Check(F.Asker.Busy, 'trocar de etapa nao cancela');
  Shot('analista_espera');
  Check(WaitIdle(6000), 'resposta do analista'); Pump(50);
  Check((F.Doc.Conversation.Count = 2) and (Pos('Qual a altura', ItemText('f1')) > 0), 'resposta na conversa: ' + ItemText('f1'));
  Check(TrimRight(C.Input.Text) = 'E tem mais uma coisa', 'a proxima mensagem, digitada na espera, fica');
  Use('erro429');
  C.SendButton.Click;
  Check(not F.Asker.Busy and (C.View.IndexOfId('permissao') >= 0), 'outro modelo pede permissao de novo');
  Press('permissao', 0);
  WaitIdle(6000); Pump(50);
  Press('falha', 0);
  Check(F.Asker.Busy and (C.View.IndexOfId('permissao') < 0), 'o mesmo projeto e modelo nao pedem duas vezes');
  WaitIdle(6000); Pump(50);
  Check(Pos('Sua mensagem está guardada.', ItemText('falha')) > 0, 'falha na conversa: ' + ItemText('falha'));
  Check((TrimRight(C.Input.Text) = 'E tem mais uma coisa') and (F.Doc.Conversation.Count = 2) and C.SendButton.Enabled, 'o texto volta ao campo');
  Shot('analista_falha');
  Use('lento10');
  Press('falha', 0);                { tentar de novo }
  Press('permissao', 0);
  Check(F.Asker.Busy, 'tentar de novo envia outra vez');
  Mark := GetTickCount64;
  while GetTickCount64 - Mark < 5400 do Pump(50);
  Check(Length(C.View.Item(C.View.IndexOfId('espera')).Buttons) = 1, 'cancelar aparece na espera longa');
  Check(C.CancelWait, 'cancelar');
  Check(not F.Asker.Busy and (TrimRight(C.Input.Text) = 'E tem mais uma coisa') and C.SendButton.Enabled, 'cancelar devolve o texto inteiro');
  Check(Pos('Envio cancelado.', ItemText('nota')) > 0, 'diz que cancelou: ' + ItemText('nota'));
  C.SendButton.Click;               { deixa um pedido no ar e troca de projeto }
  Check(F.Asker.Busy, 'pedido no ar');
  F.NewProject(pmAssisted); Pump(50);
  Check(not F.Asker.Busy and (C.View.IndexOfId('espera') < 0) and (Trim(C.Input.Text) = ''), 'outro projeto cancela o pedido e limpa a conversa');
end;

{ viabilidade pedida na conversa: rascunho nao apaga o que esta sendo escrito nem grava sozinho }
procedure TestFeasibility;
var I: Integer; Why: string;
begin
  F.NewProject(pmAssisted);
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'Suporte de celular', '', 'x', -1, Now, Why);
  F.Doc.ObjectiveShort := 'Suporte de celular'; F.Doc.Survey.Confirm(Now, Why);
  Use('lento1'); F.ShowChat; F.Chat.Rebuild; Pump(50);
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('avaliar'), 0);
  Check(F.Asker.Busy, 'pedido do parecer');
  F.Chat.Input.Text := 'escrito na espera';
  Check(WaitIdle(6000), 'parecer chegou'); Pump(50);
  Check((TrimRight(F.Chat.Input.Text) = 'escrito na espera') and (F.Chat.View.IndexOfId('parecer') >= 0) and (F.Doc.Feasibility.Count = 0), 'o parecer espera a pessoa e nao apaga o que ela escreveu');
  Shot('viabilidade_pronta');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('parecer'), 0); Pump(50);
  Check((F.Doc.Feasibility.Count = 1) and (F.Doc.Feasibility[0].Reasons = 'Existe pronto') and (F.Doc.FeasibilityLock = ''), 'aceito pela pessoa');
end;

{ a IA procura o que as contas nao veem: sozinha, uma vez, e so pergunta }
procedure TestCongruence;
var I, K: Integer; Why: string;
begin
  F.NewProject(pmAssisted); F.ShowChat;
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'Suporte de celular', '', 'x', -1, Now, Why);
  Use('bom'); F.Chat.Rebuild; Pump(50);
  F.Chat.Input.Text := 'pode ser pequeno'; F.Chat.Send;
  if F.Chat.View.IndexOfId('permissao') >= 0 then F.Chat.View.PressButton(F.Chat.View.IndexOfId('permissao'), 0);
  Check(F.Asker.Busy and WaitIdle(6000), 'com tudo respondido, a IA confere sozinha'); Pump(50);
  K := F.Chat.View.IndexOfId('conflito');
  Check((K >= 0) and (F.Doc.Conflicts.Count = 1) and (F.Doc.Conflicts[0].Source = acfAI) and (F.Doc.ConflictLock = '') and (F.Chat.View.IndexOfId('entendimento') >= 0), 'a suspeita pergunta e nao trava');
  if K < 0 then Exit;
  Check(Pos('Papelão', F.Chat.View.Item(K).Text) > 0, 'com o motivo: ' + F.Chat.View.Item(K).Text);
  F.Chat.View.ScrollToItem(K); Pump(50); Shot('suspeita');
  F.Chat.View.PressButton(K, 0); Pump(100);
  Check((F.Doc.Conflicts.BlockingCount = 1) and not F.Asker.Busy and (F.Chat.View.IndexOfId('entendimento') < 0), 'com o sim da pessoa trava, sem perguntar de novo');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('conflito'), High(F.Chat.View.Item(F.Chat.View.IndexOfId('conflito')).Buttons));
  F.Chat.Input.Text := 'fica na sombra'; F.Chat.Send; Pump(100);
  Check((F.Doc.Conflicts.OpenCount = 0) and not F.Asker.Busy, 'o mesmo conjunto nao e lido duas vezes');
  { falha da IA: uma linha, sem laco }
  Use('bom', 20000, '1');
  F.Chat.EditItem('sizes'); F.Chat.Input.Text := 'médio'; F.Chat.Send;
  Check(WaitIdle(9000), 'a falha termina'); Pump(200);
  Check(not F.Asker.Busy and (Pos('contas do programa', F.Chat.State.Text) > 0) and (F.Chat.View.IndexOfId('entendimento') >= 0), 'a falha nao trava nem repete: ' + F.Chat.State.Text);
end;

{ MA07: a IA escreve um capitulo por vez; o recusado nao para os outros }
procedure TestProjectDoc;
var I: Integer; Why: string; Op: TAIFeasibilityOpinion; D: TPJDocPanel;

  function Chapter(const AId: string): string;
  var C: TAIDocChapters;
  begin
    C := F.Doc.Docs[F.Doc.Docs.Last].Chapters;
    Result := AIDocPlain([C[AIDocChapterIndex(C, AId)]]);
  end;

begin
  F.NewProject(pmAssisted); F.ShowChat; D := F.DocPanel; F.Doc.Author := 'Marcelo'; F.Doc.Name := 'Braço';
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'Alcance de 200 mm', '', 'x', -1, Now, Why);
  Check(PJConfirmUnderstanding(F.Doc, Why), 'entendimento: ' + Why);
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Existe pronto'; Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo'; F.Doc.AddFeasibility(Op, Why);
  Use('inventa'); F.RefreshAll; F.Chat.Rebuild; Pump(50);
  I := F.Chat.View.IndexOfId('documentar');
  Check((I >= 0) and (Length(F.Chat.View.Item(I).Buttons) = 2) and (Pos('inventa', F.Chat.View.Item(I).Detail) > 0) and not F.Asker.Busy, 'com IA configurada, diz para onde vai antes de enviar');
  if I < 0 then Exit;
  F.Chat.View.PressButton(I, 0);
  Check(D.IsVisible and D.Writing and (Pos('Escrevendo 1. O que é, 1 de 12', D.Progress) = 1) and (Length(F.Doc.Docs[0].Chapters) = 12), 'os 12 ja estao la enquanto ela escreve: ' + D.Progress);
  for I := 1 to 400 do begin Pump(50); if not D.Writing then Break; end;
  Check(not D.Writing and not F.Asker.Busy, 'terminou');
  Check((Pos('liga e explica', Chapter('what')) > 0) and (Pos('liga e explica', Chapter('done')) > 0) and (Pos('777', Chapter('build')) = 0) and (Length(PJMissingProse(F.Doc)) = 1), 'o numero inventado recusa so o capitulo dele');
  Check((Pos('Não consegui', D.View.NoteText('build')) > 0) and (F.Doc.DocumentLock <> '') and D.Side.Button(daConfirm).Visible, 'e o aviso fica nele: ' + D.View.NoteText('build'));
  D.View.ScrollToChapter('build'); Pump(50); Shot('doc_recusado');
  Use('bom'); D.View.PressNote('build');
  for I := 1 to 200 do begin Pump(50); if not D.Writing then Break; end;
  Check((Pos('liga e explica', Chapter('build')) > 0) and (D.View.NoteText('build') = '') and (Length(PJMissingProse(F.Doc)) = 0), 'tentar este de novo');
  { rede: para, diz por que e guarda o que ha }
  F.Doc.Survey.SetItem('cost', assAnswered, 'R$ 90', '', 'x', -1, Now, Why); F.Doc.Survey.SetItem('purpose', assAnswered, 'Pegar tampinhas', '', 'x', -1, Now, Why);
  F.Doc.Survey.SetItem('sequence', assAnswered, 'Desce e pega', '', 'x', -1, Now, Why); PJConfirmUnderstanding(F.Doc, Why);
  if F.Doc.FeasibilityLock <> '' then F.Doc.AddFeasibility(Op, Why);
  Use('erro500'); D.Write(True);
  for I := 1 to 200 do begin Pump(50); if not D.Writing then Break; end;
  Check((D.Side.Ask.Mode = pmFailed) and (Length(PJMissingProse(F.Doc)) = 2) and (Pos('liga e explica', Chapter('build')) > 0), 'falha da IA para e diz; so os dois que mudaram esperam: ' + D.Side.Ask.Text);
  Pump(50); Shot('doc_falha');
  { pausar e continuar }
  Use('lento2'); D.WriteTexts; Pump(100); Check(D.Writing and D.Side.Button(daPause).Visible, 'continua'); Shot('doc_escrevendo');
  D.Side.Button(daPause).Click; Pump(50); Check(not D.Writing and not F.Asker.Busy and D.Side.Button(daTexts).Visible, 'pausar');
  { mudou enquanto ela escrevia: a resposta se perde }
  D.WriteTexts; Pump(100);
  F.Doc.Survey.SetItem('cost', assAnswered, 'R$ 95', '', 'x', -1, Now, Why);
  for I := 1 to 200 do begin Pump(50); if not D.Writing then Break; end;
  Check((Length(PJMissingProse(F.Doc)) = 2) and not F.Asker.Busy, 'resposta de projeto que mudou nao entra');
end;

{ MA09: a lista, as fichas uma por vez, pausar e continuar }
procedure TestSheets;
var D: TPJSheetPanel; I, N: Integer; Why, S: string; Op: TAIFeasibilityOpinion;

  function Ended(Ms: Integer): Boolean;
  var T: QWord;
  begin
    T := GetTickCount64; while D.Running and (GetTickCount64 - T < Ms) do Pump(20);
    Result := not D.Running and not F.Asker.Busy;
  end;

  function State(const AId: string): TPJSheetState;
  begin
    Result := PJSheetState(F.Doc, F.Doc.FindTask(AId));
  end;

  function Sum: string;
  var A, B, C: Integer;
  begin
    PJSheetCount(F.Doc, A, B, C); Result := Format('%d/%d/%d', [B, A, C]);
  end;

  { o cartao da conversa: aperta o botao com esta legenda }
  function Press(const ACaption: string): Boolean;
  var K, B: Integer;
  begin
    Result := False; F.Chat.Rebuild; K := F.Chat.View.IndexOfId('fichas');
    if K < 0 then Exit;
    for B := 0 to High(F.Chat.View.Item(K).Buttons) do
      if F.Chat.View.Item(K).Buttons[B] = ACaption then begin F.Chat.View.PressButton(K, B); Exit(True); end;
  end;

begin
  F.NewProject(pmAssisted); F.ShowChat; D := F.SheetPanel; F.Doc.Author := 'Marcelo'; F.Doc.Name := 'Motor DC';
  Use('bom');
  F.Doc.Survey.AddRequirement('Diâmetro externo de até 60 mm', 'Paquímetro', 'sizes', Now);
  F.Doc.Survey.AddRequirement('Eixo de 5 mm', 'Paquímetro', 'sizes', Now);
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'Motor', '', 'x', -1, Now, Why);
  F.Doc.Survey.SetItem('materials', assEstimated, 'PETG', 'comum', '', -1, Now, Why);
  Check(PJConfirmUnderstanding(F.Doc, Why), 'entendimento: ' + Why);
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Existe pronto'; Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo'; F.Doc.AddFeasibility(Op, Why);
  F.RefreshAll; D.AskList;
  Check((F.Doc.Count = 0) and not D.Running, 'antes da documentacao aprovada nao monta a lista: ' + F.Doc.DecisionLock);
  Why := PJWriteDoc(F.Doc); Check((Why = '') and PJConfirmDoc(F.Doc, 'Marcelo', Why) and PJWaiveApproval(F.Doc, Why), 'documentacao: ' + Why);
  F.RefreshAll; Check(F.Doc.DecisionLock = '', 'liberado: ' + F.Doc.DecisionLock);
  D.AskList; Check(D.Running and (Pos('Montando', D.Progress) = 1), 'montando a lista');
  Check(Ended(20000) and (Length(PJListWaiting(F.Doc)) = 3), 'tres tarefas propostas: ' + D.Side.Ask.Text);
  D.Open(''); Pump(80); Shot('ficha_lista');
  Check(D.IsVisible and D.Side.Button(saAccept).Visible and not D.Side.Button(saWrite).Visible, 'lista espera a pessoa');
  Use('lento1'); F.ShowChat;
  Check(Press('Aceitar e escrever as fichas') and (PJListWaiting(F.Doc) = nil) and D.Running and (Pos('1 de 3', D.Progress) > 0), 'aceita e ja escreve, num clique: ' + D.Progress);
  F.Chat.Rebuild; I := F.Chat.View.IndexOfId('fichas');
  Check((I >= 0) and (Pos('Etapa 4 de 6: Tarefas', F.Chat.View.Item(I).Badge) = 1), 'o cartao diz a etapa: ' + F.Chat.View.Item(I).Badge); Pump(80); Shot('ficha_etapa');
  D.Pause; Pump(50); Check(Sum = '0/3/0', 'pausada antes da primeira: ' + Sum);
  { o que faltou nao se refaz sozinho: a pessoa escolhe, uma vez so, e cada ficha e relida }
  Use('vago'); Check(Press('Escrever as fichas') or Press('Continuar as fichas'), 'cartao oferece escrever');
  Check(D.Running and (Pos('Escrevendo a ficha de Carcaca do motor, 1 de 3', D.Progress) = 1) and F.PauseButton.Visible, 'na ordem, com pausa a vista: ' + D.Progress);
  Check(Ended(60000) and (Sum = '2/3/0') and (State('T-0001') = shMissing), 'a que faltou espera, as outras seguem: ' + Sum + ' ' + D.Side.Ask.Text);
  F.ShowChat; F.Chat.Rebuild; I := F.Chat.View.IndexOfId('fichas');
  Check((I >= 0) and (Pos('Quer refazer numa segunda revisão', F.Chat.View.Item(I).Title) > 0) and (Pos('leve', F.Chat.View.Item(I).Text) > 0) and (F.Chat.View.Item(I).Buttons[0] = 'Continuar como está'), 'pergunta dizendo o que faltou: ' + F.Chat.View.Item(I).Text);
  Pump(80); Shot('ficha_escolha');
  Check(Press('Refazer numa segunda revisão') and Ended(60000) and (Sum = '3/3/0'), 'refeita so a que faltou: ' + Sum + ' ' + D.Side.Ask.Text);
  if Sum <> '3/3/0' then for I := 0 to 2 do begin Writeln(I, ' ', PJSheetStateText(PJSheetState(F.Doc, F.Doc[I])), ' ', F.StatusLabel.Caption); for N := 0 to High(PJSheetIssues(F.Doc, F.Doc[I])) do Writeln('   ', PJSheetIssueText(PJSheetIssues(F.Doc, F.Doc[I])[N])); end;
  Check((Pos('leve', F.Doc[0].Sheet.Parts[aspPurpose].Text) = 0) and (F.Doc[0].Sheet.ReadBy <> '') and not F.PauseButton.Visible, 'a palavra vaga saiu');
  { o modelo que pensa demais ganha mais espaco, sem a pessoa saber }
  F.Doc[2].Sheet.Clear; Use('pensa'); D.Write;
  Check(Ended(30000) and (Sum = '3/3/0'), 'pensou demais e conseguiu na outra: ' + Sum + ' ' + D.Side.Ask.Text);
  F.Doc[2].Sheet.Clear; Use('sopensa'); D.Write;
  Check(Ended(30000) and (Sum = '2/3/0'), 'nao escreveu: ' + Sum);
  F.ShowChat; F.Chat.Rebuild; I := F.Chat.View.IndexOfId('fichas');
  Check((I >= 0) and (Pos('T-0003', F.Chat.View.Item(I).Text) > 0) and (F.Chat.View.Item(I).Kind = cikCard), 'a conversa diz qual ficou para tras: ' + F.Chat.View.Item(I).Text); Pump(80); Shot('ficha_faltou');
  Use('bom'); Check(Press('Continuar as fichas') and Ended(30000) and (Sum = '3/3/0'), 'e continua dali: ' + Sum);
  D.Open('T-0001'); Pump(80); Shot('ficha_pronta'); Check(D.BadgeText <> '', 'selo');
  { pedir ajuste reescreve so ela }
  S := PJSheetPrint(F.Doc[1]); Use('bom');
  D.AdjustButton.Click; F.Chat.Input.Text := 'use nylon'; F.Chat.Send; 
  Check(Ended(20000) and (Pos('use nylon', F.Doc[0].Sheet.Parts[aspContext].Text) > 0) and (PJSheetPrint(F.Doc[1]) = S), 'ajuste so nela');
  { liberar }
  Check(Press('Liberar todas as prontas') and (Sum = '3/3/3'), 'liberadas: ' + Sum);
  { pausar guarda; reabrir continua na primeira que falta }
  for I := 0 to 2 do F.Doc[I].Sheet.Clear;
  Use('lento1'); D.Write; N := 0;
  Pump(300); Shot('ficha_escrevendo');
  while D.Running and (State('T-0001') <> shReady) and (N < 500) do begin Pump(20); Inc(N); end;
  F.PauseButton.Click; Pump(50);
  Check(not D.Running and not F.Asker.Busy and (Sum = '1/3/0') and not F.PauseButton.Visible, 'pausa guarda a pronta: ' + Sum);
  S := GetTempDir + 'mp_pausa.mproj'; F.Doc.Modified := True; SaveProjectFile(F.Doc, S); F.OpenFile(S); DeleteFile(S);
  Use('bom'); Check(Press('Continuar as fichas') and (Pos('2 de 3', D.Progress) > 0), 'no dia seguinte, continua na segunda: ' + D.Progress);
  Check(Ended(40000) and (Sum = '3/3/0'), 'terminou: ' + Sum);
  { rede: para, diz e guarda }
  F.Doc[2].Sheet.Clear; Use('erro500'); D.Write;
  Check(Ended(30000) and (D.Side.Ask.Mode = pmFailed) and (Sum = '2/3/0'), 'falha da rede: ' + D.Side.Ask.Text); Pump(50); Shot('ficha_falha');
  { IA fraca: duas seguidas e ela para }
  for I := 0 to 2 do F.Doc[I].Sheet.Clear;
  D.Side.Ask.Clear; Use('raso'); D.Write;
  Check(Ended(60000) and (Sum = '0/3/0'), 'rasa nao entra: ' + Sum);
  F.Chat.Rebuild; I := F.Chat.View.IndexOfId('fichas');
  Check((I >= 0) and (Pos('não está conseguindo', F.Chat.View.Item(I).Title) > 0), 'e a conversa diz'); F.ShowChat; Pump(80); Shot('ficha_fraca');
  { duvida que so a pessoa resolve }
  Use('duvida'); D.Write;
  Check(Ended(60000) and (F.Doc.Decisions.OpenCount = 0) and (F.Doc.DecisionLock = '') and (Sum = '2/3/0') and (F.Doc[1].Sheet.WrittenAt > 0), 'a pergunta nao para o projeto: ' + Sum + ' ' + F.Doc.DecisionLock);
  F.ShowChat; F.Chat.Rebuild; I := F.Chat.View.IndexOfId('fichas');
  Check((I >= 0) and (Pos('O eixo pode ter 6 mm?', F.Chat.View.Item(I).Text) > 0) and (Pos('6 mm', F.Chat.View.Item(I).Text) > 0), 'aparece no fim, com o que a ficha usou: ' + F.Chat.View.Item(I).Text);
  Check(Press('Continuar como está') and (Sum = '3/3/3') and not D.Running, 'continuar libera tudo para a execucao: ' + Sum);
  F.Chat.Rebuild; Check(F.Chat.View.IndexOfId('ago-T-0001') >= 0, 'e a proxima coisa na conversa e a peca'); Pump(80); Shot('ficha_execucao');
end;

{ do resumo as fichas: quantos cliques a pessoa da, e em que ordem }
procedure TestPath;
var I: Integer; Why: string; T: QWord;

  function Press(const AId, ACaption: string): Boolean;
  var K, B: Integer;
  begin
    Result := False; F.Chat.Rebuild; K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Exit;
    for B := 0 to High(F.Chat.View.Item(K).Buttons) do
      if F.Chat.View.Item(K).Buttons[B] = ACaption then begin F.Chat.View.PressButton(K, B); Exit(True); end;
  end;
  { espera o cartao aparecer sozinho }
  function Comes(const AId: string): Boolean;
  begin
    T := GetTickCount64;
    repeat Pump(20) until ((F.Chat.View.IndexOfId(AId) >= 0) and not F.Asker.Busy) or (GetTickCount64 - T > 40000);
    Result := F.Chat.View.IndexOfId(AId) >= 0;
  end;

begin
  F.NewProject(pmAssisted); F.ShowChat; F.Doc.Author := 'Marcelo'; F.Doc.Name := 'Motor DC'; Use('bom');
  F.Chat.Rebuild; F.Chat.Input.Text := 'Quero um motor'; F.Chat.Send; Pump(50);
  Press('permissao', 'Enviar'); WaitIdle(10000); Pump(50);
  F.Doc.Survey.AddRequirement('Diâmetro externo de até 60 mm', 'Paquímetro', 'sizes', Now);
  F.Doc.Survey.AddRequirement('Eixo de 5 mm', 'Paquímetro', 'sizes', Now);
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'Motor', '', 'x', -1, Now, Why);
  F.Doc.Survey.SetItem('materials', assEstimated, 'PETG', 'comum', '', -1, Now, Why);
  F.RefreshAll;
  { 1: esta certo, mesmo com a IA ainda conferindo }
  F.Chat.EditItem('looks'); F.Chat.Input.Text := 'Motor liso'; F.Chat.Send; Check(F.Asker.Busy, 'a IA confere se tudo combina');
  Check(Press('entendimento', 'Está certo') and Comes('parecer'), 'a avaliacao vem sozinha');
  { 2: aceita e a documentacao comeca }
  Check(Press('parecer', 'Aceitar e escrever a documentação') and F.DocPanel.Writing and (F.Doc.FeasibilityLock = ''), 'aceitar ja escreve a documentacao: ' + F.Doc.DecisionLock);
  T := GetTickCount64; while F.DocPanel.Writing and (GetTickCount64 - T < 40000) do Pump(20);
  { 3: a pessoa le e confirma; 4: aprovacao }
  F.DocPanel.Confirm; Pump(50); Check(F.Doc.DocumentLock = '', 'documentacao confirmada: ' + F.Doc.DocumentLock);
  Check(Press('aprovar', 'Não precisa') and F.SheetPanel.Running, 'dispensada a aprovacao, monta a lista');
  F.Chat.Rebuild; Check((F.Chat.View.IndexOfId('preparar') < 0) and (F.Chat.View.IndexOfId('fichas') >= 0), 'enquanto monta, nao oferece montar de novo');
  T := GetTickCount64; while F.SheetPanel.Running and (GetTickCount64 - T < 40000) do Pump(20);
  { 5: aceita a lista e as fichas sao escritas }
  Check(Press('fichas', 'Aceitar e escrever as fichas') and F.SheetPanel.Running, 'aceitar a lista ja escreve');
  T := GetTickCount64; while F.SheetPanel.Running and (GetTickCount64 - T < 60000) do Pump(20);
  Check(F.Doc[0].Sheet.WrittenAt > 0, 'fichas escritas');
end;

{ o assistente inteiro: quatro falas e o botao Avancar, do pedido ao projeto
  finalizado. O analista diz "Pronto" com assuntos em aberto, como a IA real faz }
type
  TWizardHost = class
    A: TFakeAgent; Exe: string;
    function Program_(T: TPJTask): string;
    function Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
  end;

function TWizardHost.Program_(T: TPJTask): string;
begin
  if T.Kind = tkPart then Result := Exe else Result := '';
end;

function TWizardHost.Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
begin
  AErr := ''; A := TFakeAgent.Create(AArtifact, T.Id); Result := True;
end;

procedure TestWizard;
const SAID: array[0..2] of string = ('quero criar um cubo de 10cm de lado na impressora 3D.', 'Enfeite, oco', 'quero que seja impresso em PETG azul');
var S, Base, Seen: string; I, K, Clicks: Integer; H: TWizardHost; L: TStringList; T: QWord; Prog: TPJAgentProgram; Launch: TPJLaunchAgent;

  procedure Idle;
  begin
    T := GetTickCount64;
    repeat Pump(20) until not (F.Asker.Busy or F.DocPanel.Writing or F.SheetPanel.Running) or (GetTickCount64 - T > 60000);
    Pump(60);
  end;
  function Card(const AId: string): string;
  begin
    F.Chat.Rebuild; I := F.Chat.View.IndexOfId(AId); Result := '';
    if I >= 0 then Result := F.Chat.View.Item(I).Title + '|' + F.Chat.View.Item(I).Text;
  end;
  procedure Next;
  begin
    Inc(Clicks); Seen := Seen + LineEnding + '  ' + F.InfoLabel.Caption; F.NextButton.Click; Idle;
  end;

begin
  F.Doc.Modified := False; F.NewProject(pmAssisted); F.ShowChat; F.Doc.Author := 'Marcelo'; F.Doc.Name := 'Cubo'; Clicks := 0; Seen := '';
  Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_assistente_' + IntToStr(GetTickCount64) + DirectorySeparator; ForceDirectories(Base);
  H := TWizardHost.Create; H.Exe := Base + 'multicad'; L := TStringList.Create; L.Text := 'um programa com ' + SUITE_AGENT_FORMAT; L.SaveToFile(H.Exe); L.Free;
  Prog := F.Agents.OnProgram; Launch := F.Agents.Desk.OnLaunch; F.Agents.OnProgram := @H.Program_; F.Agents.Desk.OnLaunch := @H.Launch;
  SaveProjectFile(F.Doc, Base + 'cubo.mproj'); F.OpenFile(Base + 'cubo.mproj'); F.ShowChat; Use('cubo'); F.RefreshAll; Pump(50);
  Check(F.NextButton.Visible and F.BackButton.Visible and not F.BackButton.Enabled and (Pos('Etapa 1 de 6: Entender', F.InfoLabel.Caption) = 1), 'comeca na etapa 1: ' + F.InfoLabel.Caption); Shot('passo_1');
  for S in SAID do
  begin
    F.Chat.Input.Text := S; F.Chat.Send; Pump(60);
    if F.Chat.View.IndexOfId('permissao') >= 0 then begin F.NextButton.Click; Pump(30); Check(not F.Asker.Busy, 'avancar nao da a permissao de envio'); F.Chat.View.PressButton(F.Chat.View.IndexOfId('permissao'), 0); end;
    Idle;
  end;
  K := 0; for I := 0 to F.Chat.View.Count - 1 do if Pos('espera-', F.Chat.View.Item(I).Id) = 1 then Inc(K);
  Check((K = 0) and (Pos('PETG azul', Card('entendimento')) > 0) and (Pos('Não se aplica', Card('entendimento')) = 0), 'depois do Pronto, o resumo esta na tela: ' + Card('entendimento')); Shot('passo_2');
  Check(Pos('impresso', F.Doc.Survey[F.Doc.Survey.IndexOf('done_when')].Value) > 0, 'pronto quando continua sendo a peca impressa');
  { a pessoa manda seguir: vale como o clique, sem pergunta nova }
  F.Chat.Input.Text := 'pode implementar para mim?'; F.Chat.Send; Idle;
  Check(F.Doc.Survey.Confirmed and (F.Doc.Survey.IndexOf('wall_thickness') < 0) and (Card('parecer') <> ''), 'pode implementar confirma o resumo e segue: ' + F.InfoLabel.Caption); Shot('passo_3');
  Next; Check(Pos('Etapa 2 de 6', F.InfoLabel.Caption) = 1, 'documentacao escrita: ' + F.InfoLabel.Caption); Shot('passo_4');
  { voltar mostra a etapa anterior sem desfazer nada }
  F.BackButton.Click; Pump(50); Check((Pos('Etapa 1 de 6', F.InfoLabel.Caption) = 1) and (Pos('PETG azul', Card('entendimento')) > 0) and F.Doc.Survey.Confirmed, 'voltar: ' + F.InfoLabel.Caption); Shot('passo_voltar');
  F.NextButton.Click; Pump(50); Check(F.DocPanel.IsVisible, 'e avancar traz de volta');
  Next; Check((F.Doc.DocumentLock = '') and (Card('aprovar') <> ''), 'confirmada, falta dizer se precisa aprovar: ' + F.InfoLabel.Caption); Shot('passo_5');
  Next; Check(F.Doc.ApprovalLock <> '', 'avancar nao dispensa a aprovacao pela pessoa');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('aprovar'), 0); Idle;
  Check((Pos('Etapa 4 de 6', F.InfoLabel.Caption) = 1) and (Pos('Proponho 2 tarefas', Card('fichas')) > 0), 'tarefas propostas: ' + F.InfoLabel.Caption); Shot('passo_6');
  Next; Check(Pos('Etapa 4 de 6', F.InfoLabel.Caption) = 1, 'fichas escritas: ' + F.InfoLabel.Caption + ' ' + Card('fichas')); Shot('passo_7');
  if Pos('Continuar como está', F.Chat.View.Item(Max(0, F.Chat.View.IndexOfId('fichas'))).Buttons[0]) > 0 then begin F.Chat.View.PressButton(F.Chat.View.IndexOfId('fichas'), 0); Idle; end else Next;
  Check((Pos('Etapa 5 de 6: Executar', F.InfoLabel.Caption) = 1) and (Pos('Pedir ao MultiCAD', F.InfoLabel.Caption) > 0), 'execucao: ' + F.InfoLabel.Caption); Shot('passo_8');
  Next; Check(H.A <> nil, 'o MultiCAD foi chamado: ' + F.StatusText + Seen);
  if H.A <> nil then
  begin
    for I := 1 to 9 do begin H.A.Tick; F.Agents.Look; end; Pump(50);
    Check(Pos('terminou', Card('ag-T-0001')) > 0, 'a peca voltou: ' + Card('ag-T-0001')); F.RefreshAll; Shot('passo_9');
    if F.Agents.Desk[0].State = jsDone then begin F.Chat.View.PressButton(F.Chat.View.IndexOfId('ag-T-0001'), 0); Idle; end;
    if F.Agents.Desk[0].State = jsDone then Writeln('   ', Card('ag-T-0001'));
  end;
  { imprimir vem antes de conferir, e termina com um arquivo }
  Check((F.Doc.FindTask('T-0001').State = tsDone) and (Pos('Tarefa 2 de 3: T-0003 Imprimir', Card('executar')) > 0) and (Pos('Abrir no MultiSlicer', F.InfoLabel.Caption) > 0), 'aceita, vem a impressao: ' + Card('executar') + ' ' + F.InfoLabel.Caption); Shot('passo_10');
  F.Doc.FindTask('T-0003').Artifact.Path := 'x.mslice'; F.Doc.FindTask('T-0003').Artifact.Hash := 'x'; F.Doc.FindTask('T-0003').Artifact.Status := 'valid'; F.RefreshAll;
  Check(Pos('Conferi, concluir', F.InfoLabel.Caption) > 0, 'com o arquivo, falta conferir: ' + F.InfoLabel.Caption);
  Next; Check((F.Doc.FindTask('T-0003').State = tsDone) and (Pos('Tarefa 3 de 3: T-0002', Card('executar')) > 0), 'concluida, vem a proxima: ' + Card('executar') + F.StatusText + Card('nota'));
  Next; Check((F.Doc.FindTask('T-0002').State = tsDone) and (Pos('Etapa 6 de 6: Finalizar', F.InfoLabel.Caption) = 1), 'tudo feito: ' + F.InfoLabel.Caption + ' ' + Card('executar')); Shot('passo_11');
  Next; Check((F.Doc.FinishedAt > 0) and (F.Doc.FinishedBy = 'Marcelo') and not F.NextButton.Enabled and (F.StepBar.Step(5).State = aistepbar.assDone) and (Pos('finalizado', Card('finalizar')) > 0), 'finalizado: ' + F.InfoLabel.Caption); Shot('passo_12');
  Check((F.Doc.ObjectiveSuccess[0].State = csPassed) and (Pos('Marcelo', F.Doc.ObjectiveSuccess[0].Evidence) > 0), 'os criterios ficam com quem conferiu');
  SaveProjectFile(F.Doc, Base + 'cubo.mproj'); F.Doc.Modified := False; F.OpenFile(Base + 'cubo.mproj'); F.ShowChat;
  Check((F.Doc.FinishedAt > 0) and (Card('finalizar') <> ''), 'reaberto do arquivo, continua finalizado');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('finalizar'), 0); Pump(50); Check((F.Doc.FinishedAt = 0) and F.NextButton.Enabled, 'da para reabrir');
  Check(Clicks <= 10, Format('poucos cliques: %d%s', [Clicks, Seen]));
  F.Doc.Modified := False; F.Agents.OnProgram := Prog; F.Agents.Desk.OnLaunch := Launch; H.A.Free; H.Free;
  { projeto salvo por uma versao que parava no "Pronto" com assunto em aberto }
  F.NewProject(pmAssisted); F.ShowChat;
  PJAddAnalystTurn(F.Doc, 'Quero um cubo', 'Pronto, confira o resumo.');
  F.Doc.Survey.SetItem('result', assAnswered, 'Cubo', '', 'um cubo', 0, Now, S); F.Doc.Survey.SetItem('purpose', assAnswered, 'Enfeite', '', 'x', 0, Now, S); F.RefreshAll; Pump(50);
  Check((Card('fechar') <> '') and (Pos('Ver o resumo', F.InfoLabel.Caption) > 0), 'projeto parado mostra por onde seguir: ' + F.InfoLabel.Caption);
  F.NextButton.Click; Pump(50); Check((Card('entendimento') <> '') and F.Doc.Survey.Complete and (Card('fechar') = ''), 'e o resumo aparece'); F.Doc.Modified := False;
  Use('');
end;

{ MA10: propor, discordar e refazer uma, falha, resposta incompleta, nada muda }
procedure TestReview;
var R: TPJReviewPanel; S: string; N, Undo: Integer;

  function Ended(Ms: Integer): Boolean;
  var T: QWord;
  begin
    T := GetTickCount64; while R.Running and (GetTickCount64 - T < Ms) do Pump(20);
    Result := not R.Running and not F.Asker.Busy; Pump(60);
  end;

  function Card: string;
  var K: Integer;
  begin
    F.Chat.Rebuild; K := F.Chat.View.IndexOfId('revisao');
    if K < 0 then Result := '' else Result := F.Chat.View.Item(K).Title + ' ' + F.Chat.View.Item(K).Text + ' ' + F.Chat.View.Item(K).Detail;
  end;

  function Press(const ACaption: string): Boolean;
  var K, B: Integer;
  begin
    Result := False; F.Chat.Rebuild; K := F.Chat.View.IndexOfId('revisao');
    if K < 0 then Exit;
    for B := 0 to High(F.Chat.View.Item(K).Buttons) do
      if F.Chat.View.Item(K).Buttons[B] = ACaption then begin F.Chat.View.PressButton(K, B); Exit(True); end;
  end;

begin
  F.Doc.Modified := False; F.NewProject(pmAssisted); R := F.ReviewPanel; BuildServoArm(F.Doc); AnswerServo(F.Doc);
  Use('lento5'); F.RefreshAll; F.ShowChat; Pump(60);
  Check((Pos('lento5', Card) > 0) and not F.Asker.Busy, 'diz para onde vai antes de enviar: ' + Card);
  Check(Press('Preparar a revisão') and R.Running and R.IsVisible and not R.CanAct, 'um pedido so, com o andamento a vista'); Pump(300); Shot('revisao_preparando');
  { cancelar nao deixa nada pela metade }
  Check(Press('Cancelar') and not R.Running and not F.Asker.Busy and (Length(F.Doc.Reviews[0].Proposals) = 0), 'cancelar');
  Use('bom'); Undo := Length(F.Doc.Reviews[0].Items); R.Propose;
  Check(Ended(20000) and (Length(F.Doc.Reviews[0].Proposals) = 9) and (Pos('Isso atinge 3 de 9', Card) > 0), 'as nove propostas: ' + F.StatusText + Card);
  Check((Length(F.Doc.Reviews[0].Items) = Undo) and (F.Doc.FindTask('T-0002').TechValue('Alojamento') = '12,4'), 'proposta nao decide nem muda o projeto'); Shot('revisao_proposta');
  R.Accept; R.Accept; Check(R.Current = 'T-0003', 'duas aceitas');
  { discordar: refaz so esta, com o que a pessoa disse }
  R.Button(raDisagree).Click; F.Chat.Input.Text := 'Quero 19 mm, com folga no servo.'; F.Chat.Send; Pump(60);
  Check(R.Button(raRedo).Visible and R.Button(raKeep).Visible, 'com IA oferece refazer'); Shot('revisao_discordo');
  R.Button(raRedo).Click; Check(R.Running, 'refazendo');
  Check(Ended(20000) and (R.Current = 'T-0003') and (Pos('*19 mm*', R.RowText(2)) > 0) and (Pos('com folga no servo', R.RowText(2)) > 0) and R.Button(raProject).Visible, 'proposta nova so dela: ' + R.RowText(2));
  Check((Length(F.Doc.Reviews[0].Items) = 2) and (Pos('*20,2 mm*', R.RowText(3)) = 0), 'o resto fica'); Shot('revisao_refeita');
  { duvida nova: as decididas voltam como proposta, as outras pedem de novo }
  F.Doc.AddDecision('E o parafuso?', 'Marcelo', 'T-0005', S); F.Doc.ResolveDecision('D-0002', 'O mesmo', '', 'Marcelo', S); F.RefreshAll;
  { a rede falha, e a resposta incompleta nao entra }
  Use('erro500'); R.Propose; Check(Ended(30000) and (R.Side.Ask.Mode = pmFailed) and (Pos('guardado', R.Side.Ask.Text) > 0), 'falha diz e guarda: ' + R.Side.Ask.Text); Shot('revisao_falha');
  Check(Pos('500', Card) + Length(Card) > 10, 'a conversa mostra a falha'); N := Length(F.Doc.Reviews[1].Proposals);
  Use('esquece'); R.Side.Ask.Clear; R.Propose; Check(Ended(40000) and (Length(F.Doc.Reviews[1].Proposals) = N) and (R.Side.Ask.Mode = pmFailed), 'faltando uma, nao entra nenhuma: ' + R.Side.Ask.Text);
  { nada muda: mesmo assim uma a uma ou as seguidas, nunca sem olhar }
  Use('nada'); R.Side.Ask.Clear; R.Propose; Check(Ended(20000) and (Pos('Nenhuma das 9', Card) > 0) and (R.Current = 'T-0001'), 'nada muda: ' + Card); Shot('revisao_nada');
  Use('');
end;

procedure TScript.Advice(Sender: TObject);
var D: TCustomForm; I: Integer;
begin
  D := nil;
  for I := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[I] <> F) and Screen.CustomForms[I].Visible then D := Screen.CustomForms[I];
  if D = nil then Exit;
  for I := 0 to D.ComponentCount - 1 do
    if D.Components[I] is TMemo then
      Check(Pos('Comece pela peca', TMemo(D.Components[I]).Text) > 0, 'orientacao da IA na janela');
  Finished := True;
  TTimer(Sender).Enabled := False;
  D.ModalResult := mrCancel;
end;

procedure TestDialogs;
var S: TScript; T: TTimer;
begin
  S := TScript.Create; T := TTimer.Create(nil); T.Interval := 60;
  try
    F.LoadExample; Use('bom');
    F.SideNowButton.Click;
    Check(WaitIdle(5000), 'orientacao chegou'); Pump(50);
    Check((F.AskPanel.Mode = pmReady) and (Screen.CustomFormCount = 1), 'nenhuma janela abre sozinha');
    S.Finished := False; T.OnTimer := @S.Advice; T.Enabled := True;
    F.AskPanel.Button(0).Click;
    Check(S.Finished, 'ver a orientacao');
  finally
    T.Free; S.Free;
  end;
end;

{ MA05: desenho das opcoes, so com o clique, sem travar }
procedure TestDraw;
var R: TPJAnalystReply; U: TPJSurveyUpdates; Ini: TIniFile;

  procedure Offer(const A, B: string);
  begin
    F.NewProject(pmAssisted); F.Doc.ObjectiveShort := 'Pegar tampinhas'; F.ShowChat;
    R := Default(TPJAnalystReply); R.Message := 'Qual?'; SetLength(R.Choices, 2);
    R.Choices[0].Title := A; R.Choices[1].Title := B;
    PJApplyAnalystTurn(F.Doc, 'e a forma?', R, U); F.Chat.Rebuild; Pump(50);
  end;

  function Card: TAIChatItem;
  begin
    Check(F.Chat.View.IndexOfId('escolha') >= 0, 'cartao de escolha aberto');
    Result := F.Chat.View.Item(F.Chat.View.IndexOfId('escolha'));
  end;

  procedure Draw;
  begin F.Chat.View.PressButton(F.Chat.View.IndexOfId('escolha'), 4); end;

  procedure WaitDraw(Ms: Integer);
  var T: QWord;
  begin
    T := GetTickCount64;
    while (F.Chat.State.Mode = pmWaiting) and (GetTickCount64 - T < Ms) do Pump(10);
    Pump(50);
  end;

begin
  Use('bom'); Offer('Pinça', 'Concha');
  Check(Length(Card.Buttons) = 4, 'provedor sem desenho nao oferece');
  Ini := TIniFile.Create(Config);
  try Ini.WriteString('LLM', 'Provider', 'OpenAI'); Ini.UpdateFile; finally Ini.Free; end;
  F.Chat.Rebuild; Pump(50);
  Check((Length(Card.Buttons) = 5) and (Pos('cobra por imagem', Card.Detail) > 0), 'com chave da OpenAI oferece e avisa que cobra: ' + Card.Detail);
  Draw;
  Check((F.Chat.State.Mode = pmWaiting) and (F.Doc.Refs[0].Kind = arkIdea), 'espera sem mudar o projeto');
  WaitDraw(5000);
  Check((F.Doc.Refs[0].Kind = arkImage) and (F.Doc.Refs[1].Kind = arkImage) and (F.Doc.Refs[0].Source = arfAI) and F.Doc.Refs[0].Illustrative and
    (F.Doc.Refs[0].State = arsShown), 'as duas desenhadas, ainda sem escolha: ' + F.Chat.State.Text);
  Check((Length(Card.Images) = 2) and (Card.Images[0].Picture <> nil) and (Pos('Desenho feito por IA', Card.Images[1].Caption) > 0) and (Length(Card.Buttons) = 4), 'com etiqueta, e nao oferece de novo');
  Shot('67_desenhos');
  F.Doc.Undo; Check((F.Doc.Refs[0].Kind = arkIdea) and (F.Doc.Refs[1].Kind = arkIdea) and (F.Doc.Refs.Count = 2), 'um passo de desfazer');
  { falha da primeira: nada muda, a chave nao aparece }
  Offer('Opção recusada', 'Concha'); Draw; WaitDraw(5000);
  Check((F.Chat.State.Mode = pmFailed) and (Pos('por escrito', F.Chat.State.Text) > 0) and (Pos(SECRET, F.Chat.State.Text + F.Chat.State.Detail) = 0) and
    (F.Doc.Refs[0].Kind = arkIdea), 'falhou e a conversa segue: ' + F.Chat.State.Text + ' / ' + F.Chat.State.Detail);
  { falha da segunda: a primeira fica }
  Offer('Pinça', 'Opção recusada'); Draw; WaitDraw(5000);
  Check((F.Doc.Refs[0].Kind = arkImage) and (F.Doc.Refs[1].Kind = arkIdea) and (Pos('Nem todos', F.Chat.State.Text) > 0), 'aproveita o que ficou pronto: ' + F.Chat.State.Text);
  { cancelar e decidir antes }
  Offer('Opção demorada', 'Concha'); Draw;
  Check(F.Chat.CancelWait and (Pos('cancelado', F.Chat.State.Text) > 0), 'Esc cancela: ' + F.Chat.State.Text);
  Offer('Opção demorada', 'Concha'); Draw;
  F.Chat.Input.Text := '2'; F.Chat.Send; Pump(100);
  Check((F.Doc.Refs[1].State = arsConfirmed) and (F.Doc.Refs[1].Kind = arkIdea), 'escolher nao espera o desenho');
  F.Chat.CancelWait; WaitIdle(5000);
  { trocar de projeto no meio }
  Offer('Opção demorada', 'Concha'); Draw; F.LoadExample; Pump(100);
  Check(F.Doc.Refs.Count = 0, 'desenho atrasado nao cai em outro projeto');
end;

procedure TestLanguage;
begin
  F.LoadExample; Use('erro401');
  F.SideAIButton.Click; WaitIdle(5000); Pump(50);
  SuiteSetLang(slDeDE, False); F.AskPanel.Relabel;
  Check((Pos('Schlüssel', F.AskPanel.Text) > 0) and (Pos('chave', F.AskPanel.Text) = 0), 'a falha acompanha o idioma: ' + F.AskPanel.Text);
  SuiteSetLang(slPtBR, False); F.AskPanel.Relabel;
end;

var I: Integer; T: QWord;
begin
  Passed := 0; Failed := 0; ShotPrefix := '';
  for I := 1 to ParamCount - 1 do if ParamStr(I) = '--shot' then ShotPrefix := ParamStr(I + 1);
  Port := GetEnvironmentVariable('MP_FAKE_LLM'); Config := GetEnvironmentVariable('MULTIPROJECT_AI_CONFIG');
  if (Port = '') or (Config = '') then begin Writeln('FAIL: rode com tests/fake_llm_server.py'); Halt(1); end;
  SuiteSetLang(slPtBR, False);
  Heart := THeart.Create;
  Application.Initialize;
  Application.OnException := @Heart.OnException;
  Application.CreateForm(TMultiProjectForm, F);
  F.OnConsent := @Heart.Yes;
  F.SetBounds(0, 0, PJPx(1360), PJPx(820));
  F.Show; Pump(100);
  Beater := TTimer.Create(nil); Beater.Enabled := False; Beater.Interval := 25; Beater.OnTimer := @Heart.Beat;
  TestTexts;
  TestFluent;
  TestCancelAndSwitch;
  TestFaults;
  TestChat;
  TestFeasibility;
  TestCongruence;
  TestProjectDoc;
  TestPath;
  TestWizard;
  TestSheets;
  TestReview;
  TestDialogs;
  TestDraw;
  TestLanguage;
  { fechar no meio de um pedido }
  F.LoadExample; Use('lento10');
  F.SideAIButton.Click; Pump(300);
  F.Doc.Modified := False;
  T := GetTickCount64;
  F.Close; Pump(50);
  FreeAndNil(F);
  Check(GetTickCount64 - T < 3000, Format('fechar no meio espera pouco: %d ms', [GetTickCount64 - T]));
  Beater.Free; Heart.Free;
  if Failed = 0 then Writeln(Format('PASS: %d checks (espera sem travar, cancelar, trocar de projeto, falhas, conversa, viabilidade, fechar)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
