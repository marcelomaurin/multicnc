unit multiarm_cli;

{ MultiArm - conferir e simular programas .mpas sem tela (tarefa M1).
  So existe robo simulado aqui: nenhuma unit de porta serial ou de camera pode
  entrar nesta parte (o teste confere). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_pascal, multiarm_language, multiarm_vision;

const
  MA_CLI_OK = 0;
  MA_CLI_PROGRAM_ERROR = 1;
  MA_CLI_USAGE = 2;
  MA_CLI_MAX_BYTES = 4 * 1024 * 1024;

type
  TMACliWrite = procedure(const ALine: string) of object;

  TMACli = class
  private
    FWrite: TMACliWrite;
    FJson: Boolean;
    FFile, FRobot, FSceneFile: string;
    FPas: TMAPascal;
    FMaxSeconds, FLastLine: Integer;
    FLastState: TMAPasState;
    procedure Line(const S: string);
    procedure Event(AObj: TJSONObject);
    procedure Error(ALine, ACol: Integer; const AText: string);
    procedure DoLog(const S: string);
    procedure DoChange(Sender: TObject);
    function DoAsk(const S: string): Boolean;
    function Usage(const AError: string): Integer;
    function LoadSource(out ASource: string): Boolean;
    function WriteLanguage(const AFile: string): Integer;
    function CheckOrSimulate(ASimulate: Boolean): Integer;
  public
    constructor Create(AWrite: TMACliWrite);
    { devolve o codigo de saida: 0 certo, 1 erro no programa, 2 erro de uso }
    function Run(const AArgs: array of string): Integer;
  end;

implementation

const
  { nomes do canal local (docs/INTEGRACAO_IDE.md) }
  STATE_EVENTS: array[TMAPasState] of string = ('parado', 'executando', 'pausado', 'terminado', 'parado', 'erro');

constructor TMACli.Create(AWrite: TMACliWrite);
begin
  inherited Create;
  FWrite := AWrite;
end;

procedure TMACli.Line(const S: string);
begin
  FWrite(S);
end;

procedure TMACli.Event(AObj: TJSONObject);
begin
  try
    AObj.CompressedJSON := True;
    Line(AObj.AsJSON);
  finally AObj.Free; end;
end;

procedure TMACli.Error(ALine, ACol: Integer; const AText: string);
var Prefix, Text: string;
begin
  { a linha ja vai no proprio evento }
  Prefix := Format('Linha %d: ', [ALine]);
  Text := AText;
  if Pos(Prefix, Text) = 1 then Delete(Text, 1, Length(Prefix));
  if ALine < 1 then ALine := 1;
  if ACol < 1 then ACol := 1;
  if FJson then Event(TJSONObject.Create(['event', 'error', 'file', FFile, 'line', ALine, 'column', ACol, 'message', Text]))
  else Line(Format('%s:%d:%d: %s', [FFile, ALine, ACol, Text]));
end;

procedure TMACli.DoLog(const S: string);
begin
  if FJson then Event(TJSONObject.Create(['event', 'log', 'line', FPas.CurrentLine, 'text', S]))
  else Line(S);
end;

procedure TMACli.DoChange(Sender: TObject);
begin
  if not FJson then Exit;
  if FPas.State <> FLastState then
  begin
    FLastState := FPas.State;
    Event(TJSONObject.Create(['event', 'state', 'state', STATE_EVENTS[FPas.State], 'line', FPas.CurrentLine,
      'message', FPas.Message]));
  end
  else if FPas.CurrentLine <> FLastLine then
  begin
    FLastLine := FPas.CurrentLine;
    Event(TJSONObject.Create(['event', 'line', 'line', FLastLine]));
  end;
end;

function TMACli.DoAsk(const S: string): Boolean;
begin
  { sem operador: a simulacao segue pelo Sim e deixa isso escrito }
  DoLog('Pergunta: ' + S + ' (simulacao respondeu Sim)');
  Result := True;
end;

function TMACli.Usage(const AError: string): Integer;
begin
  Result := MA_CLI_USAGE;
  if FJson then
  begin
    Event(TJSONObject.Create(['event', 'usage', 'message', AError]));
    Exit;
  end;
  if AError <> '' then Line(AError);
  Line('multiarmc: confere e simula programas .mpas do MultiArm, sem robo real.');
  Line('  multiarmc --language [arquivo]    escreve ' + MA_LANGUAGE_FILE + ' ("-" = na tela)');
  Line('  multiarmc --check prog.mpas       so compila');
  Line('  multiarmc --simulate prog.mpas    executa com robo simulado');
  Line('Opcoes: --json, --robot <perfil> (padrao doctor.robo01), --max-seconds <n> (padrao 600)');
  Line('Saida: 0 = certo, 1 = erro no programa, 2 = erro de uso');
end;

function TMACli.LoadSource(out ASource: string): Boolean;
var F: TFileStream;
begin
  Result := False;
  ASource := '';
  try
    F := TFileStream.Create(FFile, fmOpenRead or fmShareDenyNone);
    try
      if F.Size > MA_CLI_MAX_BYTES then Exit;
      SetLength(ASource, F.Size);
      if F.Size > 0 then F.ReadBuffer(ASource[1], F.Size);
    finally F.Free; end;
  except
    on E: Exception do Exit;
  end;
  { marca de UTF-8 do editor nao faz parte do programa }
  if Copy(ASource, 1, 3) = #$EF#$BB#$BF then Delete(ASource, 1, 3);
  Result := True;
end;

function TMACli.WriteLanguage(const AFile: string): Integer;
var S, Name: string; F: TFileStream;
begin
  Result := MA_CLI_OK;
  S := LanguageToJSON;
  if AFile = '-' then begin Line(TrimRight(S)); Exit; end;
  Name := AFile;
  if Name = '' then Name := MA_LANGUAGE_FILE;
  try
    F := TFileStream.Create(Name, fmCreate);
    try F.WriteBuffer(S[1], Length(S)); finally F.Free; end;
  except
    on E: Exception do Exit(Usage('Nao foi possivel gravar ' + Name + ': ' + E.Message));
  end;
  if FJson then Event(TJSONObject.Create(['event', 'file', 'file', Name]))
  else Line('Gravado: ' + Name);
end;

function TMACli.CheckOrSimulate(ASimulate: Boolean): Integer;
var
  Source, Err: string;
  D: TAIRobotFakeDriver;
  I, Idx: Integer;
  Q: TAIRobotJointValues;
  A: TJSONArray;
  Scene: TMAVisionStore;
  FileSrc: TMAFileCameraSource;
begin
  if not LoadSource(Source) then
    Exit(Usage('Nao foi possivel ler (ou passa de 4 MB): ' + FFile));
  Idx := CatalogIndexOf(FRobot);
  if Idx < 0 then Exit(Usage('Perfil de robo desconhecido: ' + FRobot));
  Scene := nil;
  FileSrc := nil;
  if FSceneFile <> '' then
  begin
    if not FileExists(FSceneFile) then
      Exit(Usage('Arquivo de cena nao encontrado: ' + FSceneFile));
    Scene := TMAVisionStore.Create;
    if SameText(ExtractFileExt(FSceneFile), '.json') then
    begin
      if not Scene.LoadFromFile(FSceneFile, Err) then
      begin
        Scene.Free;
        Exit(Usage(Err));
      end;
    end
    else
    begin
      if FileExists(TMAVisionStore.DefaultFilePath) then
        Scene.LoadFromFile(TMAVisionStore.DefaultFilePath, Err);
      FileSrc := TMAFileCameraSource.Create(FSceneFile);
      if Scene.CameraCount = 0 then
        Scene.AddOrUpdateCamera('mesa', mckFile, 0, FSceneFile);
      for I := 0 to Scene.CameraCount - 1 do
        Scene.SetCameraOverride(Scene.CameraAt(I).Name, FileSrc);
    end;
  end;
  Result := MA_CLI_PROGRAM_ERROR;
  D := TAIRobotFakeDriver.Create(nil);
  FPas := TMAPascal.Create(D);
  if Scene <> nil then FPas.VisionStore := Scene;
  try
    if not FPas.Check(Source) then
    begin
      Idx := 0;
      for I := 0 to High(FPas.Messages) do
        if FPas.Messages[I].IsError then
        begin
          Error(FPas.Messages[I].Line, FPas.Messages[I].Col, FPas.Messages[I].Text);
          Inc(Idx);
        end;
      if Idx = 0 then Error(1, 1, FPas.Message);
      Exit;
    end;
    if not ASimulate then
    begin
      if FJson then Event(TJSONObject.Create(['event', 'checked', 'file', FFile, 'ok', True]))
      else Line(FFile + ': certo');
      Exit(MA_CLI_OK);
    end;
    if not BuildCatalogModel(CatalogIndexOf(FRobot), D.Model) then Exit(Usage('O perfil nao pode ser simulado: ' + FRobot));
    D.EventMode := remDirect;
    D.TimeScale := 50;      // so os movimentos; Esperar continua no tempo real
    if not D.Connect or not D.Enable then Exit(Usage('O robo simulado nao iniciou: ' + D.LastError));
    FPas.OnLog := @DoLog; FPas.OnChange := @DoChange; FPas.OnAsk := @DoAsk;
    FPas.MaxRunMs := QWord(FMaxSeconds) * 1000;
    { o Doctor move uma junta por vez }
    FPas.SequentialJoints := Pos('doctor.', FRobot) = 1;
    if FPas.Run(Source) then Result := MA_CLI_OK
    else Error(FPas.ErrorLine, FPas.ErrorCol, FPas.Message);
    Q := D.JointPositions;
    if FJson then
    begin
      A := TJSONArray.Create;
      for I := 0 to High(Q) do A.Add(Q[I]);
      Event(TJSONObject.Create(['event', 'robot', 'simulated', True, 'joints', A, 'gripper', D.GripperValue]));
    end
    else if Result = MA_CLI_OK then Line('Simulacao concluida.');
    D.Disconnect;
  finally
    FreeAndNil(FPas);
    Scene.Free;
    FileSrc.Free;
    D.Free;
  end;
end;

function TMACli.Run(const AArgs: array of string): Integer;
var I: Integer; Mode, S: string; Expect: string;
begin
  FJson := False; FFile := ''; FRobot := 'doctor.robo01'; FSceneFile := ''; FMaxSeconds := 600; FLastLine := 0; FLastState := mpsIdle;
  Mode := ''; Expect := '';
  for I := 0 to High(AArgs) do if AArgs[I] = '--json' then FJson := True;
  for I := 0 to High(AArgs) do
  begin
    S := AArgs[I];
    if S = '--json' then Continue;
    if Expect <> '' then
    begin
      if Expect = '--robot' then FRobot := S
      else if Expect = '--scene' then FSceneFile := S
      else
      begin
        FMaxSeconds := StrToIntDef(S, 0);
        if (FMaxSeconds < 1) or (FMaxSeconds > 86400) then Exit(Usage('--max-seconds aceita de 1 a 86400'));
      end;
      Expect := '';
      Continue;
    end;
    if (S = '--language') or (S = '--check') or (S = '--simulate') then
    begin
      if Mode <> '' then Exit(Usage('Escolha so uma: --language, --check ou --simulate'));
      Mode := S;
    end
    else if (S = '--robot') or (S = '--max-seconds') or (S = '--scene') then Expect := S
    else if (Copy(S, 1, 2) = '--') then Exit(Usage('Opcao desconhecida: ' + S))
    else if FFile <> '' then Exit(Usage('So um arquivo por vez: ' + S))
    else FFile := S;
  end;
  if Expect <> '' then Exit(Usage('Falta o valor de ' + Expect));
  if Mode = '' then Exit(Usage(''));
  if Mode = '--language' then Exit(WriteLanguage(FFile));
  if FFile = '' then Exit(Usage('Informe o programa .mpas'));
  Result := CheckOrSimulate(Mode = '--simulate');
end;

end.
