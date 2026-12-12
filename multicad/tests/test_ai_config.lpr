program test_ai_config;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Interfaces,
  multicad_text3d, multicad_textai, multicad_aiconfig;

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

begin
  Passed := 0;
  Failed := 0;
  TestTextAIProvidersAndModels;
  Test3DModelsUpdated;
  TestAIConfigPersistence;
  WriteLn(Format('test_ai_config: %d passed, %d failed', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
