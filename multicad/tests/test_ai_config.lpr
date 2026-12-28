program test_ai_config;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Interfaces, Forms, Controls, StdCtrls, ComCtrls, ExtCtrls, Graphics, LazUTF8, fphttpserver, httpdefs, fpjson,
  multicad_text3d, multicad_textai, multicad_aiconfig, multicad_text3ddlg, multicad_generatedmesh, multicad_rig, multicad_rigai, multicad_document;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if Cond then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL: ', Msg);
  end;
end;

procedure TestTextAIProvidersAndModels;
var
  P, Parsed: TCadTextAIProvider;
  I: Integer;
begin
  Check(Ord(High(TCadTextAIProvider)) + 1 = 16, '16 provedores de IA de texto do CHATGPT');
  for P := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
  begin
    Check(CadTextAIModelCount(P) > 0, 'Provedor tem modelos: ' + CadTextAIProviderNames[P]);
    Check(CadTextAIProviderFromName(CadTextAIProviderIDs[P], Parsed) and (Parsed = P),
      'Lookup por ID: ' + CadTextAIProviderIDs[P]);
    Check(CadTextAIProviderFromName(CadTextAIProviderNames[P], Parsed) and (Parsed = P),
      'Lookup por nome: ' + CadTextAIProviderNames[P]);
    for I := 0 to CadTextAIModelCount(P) - 1 do
      Check(CadTextAIModelCompatible(P, CadTextAIModelAt(P, I)),
        'Modelo compatível: ' + CadTextAIModelAt(P, I));
  end;

  Check(CadTextAIProviderFromName('Local', Parsed) and (Parsed = ctapOllama),
    'Alias Local -> Ollama');
  Check(CadTextAIProviderFromName('Gemini', Parsed) and (Parsed = ctapGemini),
    'Alias Gemini -> Google Gemini');
  Check(CadTextAIProviderFromName('Claude', Parsed) and (Parsed = ctapClaude),
    'Alias Claude -> Anthropic Claude');
  Check(CadTextAIProviderFromName('Antigravity', Parsed) and (Parsed = ctapAntigravity),
    'Alias Antigravity -> Google Antigravity');

  Check(not CadTextAIModelCompatible(ctapOpenAI, ''), 'Modelo vazio rejeitado para OpenAI');
  Check(not CadTextAIModelCompatible(ctapOpenAI, 'modelo-inexistente'),
    'Modelo desconhecido rejeitado para OpenAI');
  Check(CadTextAIModelCompatible(ctapOllama, 'meu-modelo-local:7b'),
    'Ollama aceita modelo customizado');
  Check(CadTextAINormalizeModel(ctapOpenAI, 'modelo-inexistente') = CadTextAIDefaultModel(ctapOpenAI),
    'Normalização OpenAI cai no modelo padrão');
  Check(CadTextAINormalizeModel(ctapGemini, 'gemini-4-argon') = 'gemini-4-argon',
    'Gemini preserva modelo atualizado');
  Check(CadTextAINormalizeModel(ctapAntigravity, 'gemini-4-hydrogen-medium') = 'gemini-4-hydrogen-medium',
    'Antigravity preserva modelo atualizado');
end;

procedure Test3DModelsUpdated;
var
  Job: TCadText3DJob;
begin
  Check(CadAIModelCompatible(capMeshy, 'meshy-7.5'), 'Meshy aceita meshy-7.5');
  Check(CadAIModelCompatible(capMeshy, 'latest'), 'Meshy aceita latest');
  Check(CadAIModelCompatible(capMeshy, 'meshy-7.1'), 'Meshy aceita meshy-7.1');
  Check(CadAIModelCompatible(capTripo, 'v3.1-20260211'), 'Tripo aceita v3.1-20260211');
  Check(CadAIModelCompatible(capTripo, 'v3.1'), 'Tripo aceita v3.1');
  Check(not CadAIModelCompatible(capTripo, 'meshy-7.5'), 'Tripo rejeita meshy-7.5');

  Job := TCadText3DJob.Create('suporte', 'chave-teste', 'v3.1-20260211', 50, capMeshy);
  try
    Job.Start;
    Job.WaitFor;
    Check((Job.ErrorMessage <> '') and (Job.TakeFeature = nil),
      'Job Meshy recusa modelo da Tripo');
  finally
    Job.Free;
  end;
end;

procedure TestAIConfigPersistence;
var
  TempFile: string;
  Cfg, Loaded: TCadAIConfig;
begin
  TempFile := GetTempDir(False) + 'multicad_test_aiconfig_' + IntToStr(GetTickCount64) + '.ini';
  try
    Cfg := LoadCadAIConfigFrom(TempFile);
    Cfg.Provider := capTripo;
    Cfg.Models[capMeshy] := 'meshy-7.5';
    Cfg.Models[capTripo] := 'v3.1-20260211';
    Cfg.Keys[capTripo] := 'tsk_teste_3d_123456';

    Cfg.TextProvider := ctapGemini;
    Cfg.TextModels[ctapGemini] := 'gemini-3.8-flash';
    Cfg.TextKeys[ctapGemini] := 'AIza_teste_texto_789';
    Cfg.TextModels[ctapOllama] := 'qwen3:8b';
    Cfg.TextEndpoints[ctapOllama] := 'http://127.0.0.1:11434/v1/chat/completions';

    SaveCadAIConfigTo(TempFile, Cfg);
    Loaded := LoadCadAIConfigFrom(TempFile);

    Check(Loaded.Provider = capTripo, 'Persistência: provedor 3D');
    Check(Loaded.Models[capMeshy] = 'meshy-7.5', 'Persistência: modelo Meshy');
    Check(Loaded.Models[capTripo] = 'v3.1-20260211', 'Persistência: modelo Tripo');
    {$IFDEF WINDOWS}
    Check(Loaded.Keys[capTripo] = 'tsk_teste_3d_123456', 'Persistência: chave 3D DPAPI');
    Check(Loaded.TextKeys[ctapGemini] = 'AIza_teste_texto_789', 'Persistência: chave Texto DPAPI');
    {$ENDIF}
    Check(Loaded.TextProvider = ctapGemini, 'Persistência: provedor Texto');
    Check(Loaded.TextModels[ctapGemini] = 'gemini-3.8-flash', 'Persistência: modelo Gemini');
    Check(Loaded.TextModels[ctapOllama] = 'qwen3:8b', 'Persistência: modelo Ollama');
    Check(Loaded.TextEndpoints[ctapOllama] = 'http://127.0.0.1:11434/v1/chat/completions',
      'Persistência: endpoint Ollama');
  finally
    if FileExists(TempFile) then DeleteFile(TempFile);
  end;
end;

{ cada trabalho com a sua IA }
procedure TestChoices;
var F: string; C, L: TCadAIConfig; P: TCadTextAIProvider; M, K, E: string; T: TStringList;
begin
  F := GetTempDir(False) + 'multicad_test_aichoice_' + IntToStr(GetTickCount64) + '.ini';
  try
    C := LoadCadAIConfigFrom(F);
    Check((C.Script.Use = cauSame) and (C.Rig.Use = cauSame), 'configuração nova: tudo usa a IA de texto');
    C.TextProvider := ctapGemini; C.TextModels[ctapGemini] := 'gemini-3.8-flash'; C.TextKeys[ctapGemini] := 'g'; C.TextKeys[ctapClaude] := 'c';
    CadAIPick(C, C.Rig, P, M, K, E); Check((P = ctapGemini) and (M = 'gemini-3.8-flash') and (K = 'g'), 'a mesma da IA de texto');
    C.Rig.Use := cauOther; C.Rig.Provider := ctapClaude; C.Rig.Model := CadTextAIModelAt(ctapClaude, 0);
    CadAIPick(C, C.Rig, P, M, K, E); Check((P = ctapClaude) and (M = CadTextAIModelAt(ctapClaude, 0)) and (K = 'c') and (E = C.TextEndpoints[ctapClaude]), 'outro provedor, com a chave dele');
    C.Script.Use := cauOther; C.Script.Provider := ctapOllama; C.Script.Model := 'meu-modelo:7b';
    SaveCadAIConfigTo(F, C); L := LoadCadAIConfigFrom(F);
    Check((L.Rig.Use = cauOther) and (L.Rig.Provider = ctapClaude) and (L.Rig.Model = C.Rig.Model), 'Persistência: IA do esqueleto');
    Check((L.Script.Use = cauOther) and (L.Script.Provider = ctapOllama) and (L.Script.Model = 'meu-modelo:7b'), 'Persistência: IA do script');
    { arquivo de antes: servidor proprio preenchido }
    T := TStringList.Create; T.Text := '[Esqueleto.IA]'#10'endpoint=http://127.0.0.1:8095/v1/chat/completions'#10'modelo=meu-local'#10; T.SaveToFile(F); T.Free;
    L := LoadCadAIConfigFrom(F); Check((L.Rig.Use = cauOwn) and (L.RigModel = 'meu-local'), 'quem já tinha servidor próprio continua com ele');
    T := TStringList.Create; T.Text := '[Esqueleto.IA]'#10'endpoint=http://127.0.0.1:8095/v1/chat/completions'#10'modelo='#10; T.SaveToFile(F); T.Free;
    L := LoadCadAIConfigFrom(F); Check(L.Rig.Use = cauSame, 'sem modelo preenchido, o esqueleto passa a usar a IA de texto');
  finally DeleteFile(F); end;
end;

type
  { mexe na janela aberta, e fecha }
  TRobot = class
    Job: Integer;
    Timer: TTimer;
    Seen: string;
    procedure Tick(Sender: TObject);
    procedure Script(const AText: string);
  end;
  TRigServer = class(TThread)
    Server: TFPHTTPServer;
    Text, Asked: string;
    procedure Request(Sender: TObject; var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
    procedure Execute; override;
  end;

procedure TRobot.Script(const AText: string); begin Seen := AText; end;

procedure Shot(F: TForm; const AName: string);
var B: TBitmap; P: TPortableNetworkGraphic;
begin
  if ParamCount = 0 then Exit;
  Application.ProcessMessages; B := F.GetFormImage; P := TPortableNetworkGraphic.Create;
  try P.Assign(B); P.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + AName + '.png'); finally P.Free; B.Free; end;
end;

procedure TRobot.Tick(Sender: TObject);
var F: TForm; I, N: Integer; Use, Model: TComboBox; Key, Ep: TEdit; M: TMemo; L: TLabel; Pr: TComboBox; S: string;

  procedure Pick(C: TComboBox; K: Integer);
  begin C.ItemIndex := K; if Assigned(C.OnChange) then C.OnChange(C); end;

  function Press(const ACaption: string): TButton;
  var J: Integer;
  begin
    Result := nil; for J := 0 to F.ComponentCount - 1 do if (F.Components[J] is TButton) and (TButton(F.Components[J]).Caption = ACaption) then Result := TButton(F.Components[J]);
  end;

begin
  F := nil; for I := 0 to Screen.FormCount - 1 do if Screen.Forms[I].Visible then F := Screen.Forms[I];
  if F = nil then Exit;
  Timer.Enabled := False;
  try
    if Job = 1 then
    begin
      Use := F.FindComponent('AIRigUse') as TComboBox; Model := F.FindComponent('AIRigModel') as TComboBox;
      Key := F.FindComponent('AIRigKey') as TEdit; Ep := F.FindComponent('AIRigEndpoint') as TEdit;
      Check(Use.Items.Count = 18, 'esqueleto: a mesma, os 16 provedores e o servidor próprio');
      Check((F.FindComponent('AIScriptUse') as TComboBox).Items.Count = 17, 'script: a mesma e os 16 provedores');
      Check((Use.ItemIndex = 0) and not Model.Enabled, 'começa pela IA de texto');
      for N := 1 to 16 do begin Pick(Use, N); Check(Model.Items.Count = CadTextAIModelCount(TCadTextAIProvider(N - 1)), 'modelos de ' + Use.Text); end;
      Pick(Use, 1 + Ord(ctapClaude)); Pick(Model, Model.Items.Count - 1); Key.Text := 'chave-digitada'; S := Model.Text;
      Use := F.FindComponent('AIScriptUse') as TComboBox; Pick(Use, 1 + Ord(ctapClaude));
      Check((F.FindComponent('AIScriptKey') as TEdit).Text = 'chave-digitada', 'a chave de um provedor vale nas outras abas');
      Pick(Use, 0); Check(Model.Text = S, 'e a escolha do esqueleto continua: ' + Model.Text);
      for I := 0 to F.ComponentCount - 1 do if F.Components[I] is TPageControl then TPageControl(F.Components[I]).ActivePageIndex := 3; Shot(F, 'config_esqueleto');
      for I := 0 to F.ComponentCount - 1 do if F.Components[I] is TPageControl then TPageControl(F.Components[I]).ActivePageIndex := 2; Shot(F, 'config_script');
      Pick(F.FindComponent('AIRigUse') as TComboBox, 17); Check(Model.Enabled and (Model.Style = csDropDown) and (Ep.Text <> ''), 'servidor próprio continua disponível');
    end
    else
    begin
      M := F.FindComponent('AIPrompt') as TMemo; L := F.FindComponent('AIPromptCount') as TLabel; Pr := nil;
      for I := 0 to F.ComponentCount - 1 do if (F.Components[I] is TComboBox) and (TComboBox(F.Components[I]).Items.IndexOf('Meshy') >= 0) then Pr := TComboBox(F.Components[I]);
      if Pr = nil then for I := 0 to F.ComponentCount - 1 do if (F.Components[I] is TComboBox) and (TComboBox(F.Components[I]).Items.Count = 2) then Pr := TComboBox(F.Components[I]);
      Pick(Pr, Ord(capTripo)); N := UTF8Length(M.Text);
      Check((N > 700) and (N <= 1024) and (Pos('1024', L.Caption) > 0), 'Tripo: a ficha comprida entra encurtada: ' + L.Caption); Shot(F, 'tripo');
      Pick(Pr, Ord(capMeshy)); Check((UTF8Length(M.Text) <= 800) and (UTF8Length(M.Text) > 600), 'Meshy: encurta para 800: ' + L.Caption);
      M.Text := StringOfChar('a', 900) + '. fim'; Press('Gerar por texto').Click;
      Check((UTF8Length(M.Text) <= 800) and Press('Gerar por texto').Enabled, 'texto comprido digitado é encurtado, e nada é enviado sem a pessoa conferir'); Shot(F, 'meshy');
      M.Text := 'uma bola'; Check(F.FindComponent('AIByScript') <> nil, 'há o caminho por script');
      F.ModalResult := mrRetry; Exit;
    end;
  except on E: Exception do Check(False, E.Message); end;
  F.ModalResult := mrCancel;
end;

procedure TestDialogs;
var R: TRobot; C, Was: TCadAIConfig; S: string; I: Integer; F: TCadGeneratedMesh;
begin
  Check(CadShortPrompt('Curto.', 800) = 'Curto.', 'texto curto não muda');
  Check(CadShortPrompt('Uma frase. Outra frase comprida.', 20) = 'Uma frase.', 'corta no fim da frase');
  Check(UTF8Length(CadShortPrompt(StringOfChar('x', 2000), 800)) = 800, 'sem espaço, corta no limite');
  R := TRobot.Create; R.Timer := TTimer.Create(nil); R.Timer.Interval := 100; R.Timer.OnTimer := @R.Tick;
  try
    C := Default(TCadAIConfig); C := LoadCadAIConfigFrom('nao existe.ini'); C.Rig.Use := cauSame; Was := C;
    R.Job := 1; R.Timer.Enabled := True;
    Check(not EditCadAIConfig(nil, C) and (C.Rig.Use = Was.Rig.Use) and (C.TextKeys[ctapClaude] = Was.TextKeys[ctapClaude]), 'Cancelar não muda nada');
    S := ''; for I := 1 to 40 do S := S + Format('Medida número %d: peça com diâmetro de %d mm. ', [I, I * 3]);
    CadMeshToScript := @R.Script; R.Job := 2; R.Timer.Enabled := True; F := GenerateCadMesh(nil, C, S);
    Check((F = nil) and (R.Seen = 'uma bola'), 'Fazer por script leva o texto: ' + R.Seen);
  finally CadMeshToScript := nil; R.Timer.Free; R.Free; end;
end;

procedure TRigServer.Request(Sender: TObject; var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
var M: TJSONObject;
begin
  Asked := ARequest.Content; M := TJSONObject.Create(['content', Text, 'role', 'assistant']);
  with TJSONObject.Create(['choices', TJSONArray.Create([TJSONObject.Create(['message', M])]), 'message', M.Clone]) do begin AResponse.Content := AsJSON; Free; end;
  AResponse.ContentType := 'application/json';
end;

procedure TRigServer.Execute; begin try Server.Active := True; except end; end;

{ o esqueleto por um provedor da lista }
procedure TestRigService;
var D: TCadDocument; Err, Path: string; S: TRigServer; J: TCadRigAIJob; R: TCadRig;
begin
  D := TCadDocument.Create; S := TRigServer.Create(True); R := nil;
  try
    Path := '../examples/robo-articulado.mcad'; if not FileExists(Path) then Path := 'multicad/examples/robo-articulado.mcad';
    if not D.LoadFromFile(Path, Err) then begin Check(False, Err); Exit; end;
    with D.Rig.ToJSON do begin S.Text := AsJSON; Free; end;
    S.Server := TFPHTTPServer.Create(nil); S.Server.Port := 18187; S.Server.OnRequest := @S.Request; S.Start; Sleep(300);
    J := TCadRigAIJob.CreateFor('{}', 'braço com três partes', ctapOllama, 'http://127.0.0.1:18187/v1/chat/completions', '', 'qwen3:8b', D.Rig);
    try J.Start; J.WaitFor; R := J.TakeRig; Check((R <> nil) and (R.Count = 3), 'esqueleto pelo provedor escolhido: ' + J.ErrorMessage); finally J.Free; end;
    Check(Pos('qwen3:8b', S.Asked) > 0, 'com o modelo escolhido');
    S.Text := 'desculpe'; J := TCadRigAIJob.CreateFor('{}', 'x', ctapOllama, 'http://127.0.0.1:18187/v1/chat/completions', '', 'qwen3:8b', D.Rig);
    try J.Start; J.WaitFor; Check((J.TakeRig = nil) and (J.ErrorMessage <> ''), 'resposta sem esqueleto vira erro: ' + J.ErrorMessage); finally J.Free; end;
    S.Server.Active := False;
  finally R.Free; D.Free; end;
end;

begin
  Application.Initialize; RequireDerivedFormResource := False;
  Passed := 0;
  Failed := 0;
  TestTextAIProvidersAndModels;
  Test3DModelsUpdated;
  TestAIConfigPersistence;
  TestChoices;
  TestDialogs;
  TestRigService;
  WriteLn(Format('test_ai_config: %d passed, %d failed', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
