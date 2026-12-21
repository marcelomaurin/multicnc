unit multiarm_script;

{ MultiArm - ponte entre scripts do padrao de comandos e sequencias.

  ScriptToProgram simula o script sobre o perfil e gera passos da sequencia
  (mover, garra, esperar), que depois passam pela mesma validacao de limites
  da sequencia antes de qualquer movimento. ProgramToScript faz o inverso.
  MoveToStandard monta as linhas do padrao para um alvo de juntas, usado pelo
  driver serial (so as juntas que mudaram, como o Doctor faz: um servo por vez). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model, multiarm_catalog, multiarm_program, multiarm_protocol;

{ converte o script; False com os erros (linha a linha) }
function ScriptToProgram(const ALines: TMAScriptLines; AModel: TAIRobotModel; ASourceMmPerStep: Double;
  AProg: TMAProgram; AErrors, AWarnings: TStrings): Boolean;
function ProgramToScript(AProg: TMAProgram): string;

{ linhas do padrao que levam APrev ate ATarget (valores de junta do perfil) }
function MoveToStandard(AModel: TAIRobotModel; const APrev, ATarget: TAIRobotJointValues;
  AAllJoints: Boolean): string;
{ GARRA=pct a partir do curso da garra do perfil (Min = fechada, Max = aberta) }
function GripperToPct(AModel: TAIRobotModel; AValue: Double): Double;
function PctToGripper(AModel: TAIRobotModel; APct: Double): Double;

implementation

function GripperToPct(AModel: TAIRobotModel; AValue: Double): Double;
var R: Double;
begin
  R := AModel.Gripper.MaxValue - AModel.Gripper.MinValue;
  if R <= 0 then Exit(0);
  Result := EnsureRange((AModel.Gripper.MaxValue - AValue) / R * 100, 0, 100);
end;

function PctToGripper(AModel: TAIRobotModel; APct: Double): Double;
begin
  Result := AModel.Gripper.MaxValue - EnsureRange(APct, 0, 100) / 100 *
    (AModel.Gripper.MaxValue - AModel.Gripper.MinValue);
end;

function ArmOffset(AModel: TAIRobotModel): Integer;
begin
  if HasTrack(AModel) then Result := 1 else Result := 0;
end;

function ScriptToProgram(const ALines: TMAScriptLines; AModel: TAIRobotModel; ASourceMmPerStep: Double;
  AProg: TMAProgram; AErrors, AWarnings: TStrings): Boolean;
var
  Pose: TAIRobotJointValues;
  Off, NA, I, J, K: Integer;
  Speed: Double;
  L: TMAScriptLine;
  Ok, Track: Boolean;
  S: TMAStep;

  procedure Err(const AMsg: string);
  begin
    AErrors.Add(Format('Linha %d (%s): %s', [L.LineNo, L.Text, AMsg]));
    Ok := False;
  end;

  procedure Warn(const AMsg: string);
  begin
    if AWarnings <> nil then AWarnings.Add(Format('Linha %d (%s): %s', [L.LineNo, L.Text, AMsg]));
  end;

  procedure AddMove;
  begin
    S := Default(TMAStep);
    S.Kind := mskMove;
    S.Name := L.Text;
    S.Joints := Copy(Pose);
    S.Speed := Speed;
    AProg.Add(S);
  end;

  function NeedTrack: Boolean;
  begin
    Result := Track;
    if not Result then Err('o robo nao tem esteira (ligue na etapa Robo)');
  end;

  procedure TrackMm(AMm: Double);
  begin
    if not NeedTrack then Exit;
    Pose[0] := AMm;
    AddMove;
  end;

  function StepsToMm(ASteps: Double; out AMm: Double): Boolean;
  begin
    Result := ASourceMmPerStep > 0;
    if Result then AMm := ASteps * ASourceMmPerStep
    else Err('informe os mm por passo da esteira (etapa Robo) para usar passos');
  end;

var Mm: Double;
begin
  Ok := True;
  AProg.Clear;
  AProg.SetProfile(AModel);
  Track := HasTrack(AModel);
  Off := ArmOffset(AModel);
  NA := AModel.JointCount - Off;
  SetLength(Pose, AModel.JointCount);
  for I := 0 to AModel.JointCount - 1 do Pose[I] := AModel.Joints[I].HomeValue;
  Speed := 0.5;
  for I := 0 to High(ALines) do
  begin
    L := ALines[I];
    case L.Kind of
      ckMoveServo:
        begin
          K := Round(L.Args[0]);
          if (K <> L.Args[0]) or (K < 1) or (K > NA) then
          begin
            Err(Format('eixo %s nao existe: o braco tem %d juntas', [FormatStdNum(L.Args[0]), NA]));
            Continue;
          end;
          Pose[Off + K - 1] := StdAngleToJoint(L.Args[1]);
          AddMove;
        end;
      ckMoveJoints:
        begin
          if Length(L.Args) <> NA then
          begin
            Err(Format('o braco tem %d juntas, a linha tem %d angulos', [NA, Length(L.Args)]));
            Continue;
          end;
          for J := 0 to NA - 1 do Pose[Off + J] := StdAngleToJoint(L.Args[J]);
          AddMove;
        end;
      ckHome:
        begin
          for J := Off to AModel.JointCount - 1 do Pose[J] := AModel.Joints[J].HomeValue;
          AddMove;
        end;
      ckGripper:
        begin
          if not AModel.Gripper.Present then begin Err('o robo nao tem garra'); Continue; end;
          if (L.Args[0] < 0) or (L.Args[0] > 100) then begin Err('GARRA vai de 0 (aberta) a 100 (fechada)'); Continue; end;
          S := Default(TMAStep);
          S.Kind := mskGripper;
          S.Name := L.Text;
          S.Gripper := PctToGripper(AModel, L.Args[0]);
          AProg.Add(S);
        end;
      ckSpeed:
        if (L.Args[0] < 1) or (L.Args[0] > 100) then Err('VELOCIDADE vai de 1 a 100')
        else Speed := L.Args[0] / 100;
      ckWait:
        begin
          if (L.Args[0] < 0) or (L.Args[0] > MA_MAX_WAIT_MS) then begin Err('ESPERA fora do limite'); Continue; end;
          S := Default(TMAStep);
          S.Kind := mskWait;
          S.Name := L.Text;
          S.WaitMs := Round(L.Args[0]);
          AProg.Add(S);
        end;
      ckTrackMm: TrackMm(L.Args[0]);
      ckTrackSteps: if StepsToMm(L.Args[0], Mm) then TrackMm(Mm);
      ckTrackRight, ckTrackLeft:
        if NeedTrack and StepsToMm(L.Args[0], Mm) then
        begin
          if L.Kind = ckTrackLeft then Mm := -Mm;
          Pose[0] := Max(0, Pose[0] + Mm);
          AddMove;
        end;
      ckTrackHome, ckReset, ckBegin, ckEnd:
        if Track then TrackMm(0)
        else if L.Kind = ckTrackHome then NeedTrack;
      ckTrackCalibrate:
        if NeedTrack then
        begin
          Pose[0] := TrackLength(AModel);
          AddMove;
          Pose[0] := 0;
          AddMove;
        end;
      ckTrackEnd: if NeedTrack then TrackMm(TrackLength(AModel));
      ckStop: Warn('PARAR so tem efeito na execucao direta; na sequencia use o botao PARAR');
    else
      Warn('comando so do equipamento: nao vira passo da sequencia');
    end;
  end;
  Result := Ok;
end;

function ProgramToScript(AProg: TMAProgram): string;
var
  SL: TStringList;
  M: TAIRobotModel;
  I, Off: Integer;
  Prev: TAIRobotJointValues;
  S: TMAStep;
  Speed: Integer;
  Line: string;
begin
  SL := TStringList.Create;
  try
    M := AProg.Profile;
    Off := ArmOffset(M);
    SL.Add('# ' + AProg.Name);
    SL.Add('# Padrao MultiArm (sintaxe do Doctor). Robo: ' + M.Id + '. Angulo: 90 = centro da junta.');
    { o script comeca na posicao inicial do perfil, como ScriptToProgram }
    SetLength(Prev, M.JointCount);
    for I := 0 to M.JointCount - 1 do Prev[I] := M.Joints[I].HomeValue;
    Speed := -1;
    for I := 0 to AProg.Count - 1 do
    begin
      S := AProg[I];
      SL.Add('# ' + S.Name);
      case S.Kind of
        mskMove:
          begin
            if Round(S.Speed * 100) <> Speed then
            begin
              Speed := Max(1, Round(S.Speed * 100));
              SL.Add('VELOCIDADE=' + IntToStr(Speed));
            end;
            Line := MoveToStandard(M, Prev, S.Joints, True);
            if Line <> '' then SL.Add(TrimRight(Line));
            Prev := Copy(S.Joints);
          end;
        mskGripper: SL.Add('GARRA=' + FormatStdNum(GripperToPct(M, S.Gripper)));
        mskWait: SL.Add('ESPERA=' + IntToStr(S.WaitMs));
      end;
    end;
    Result := SL.Text;
  finally SL.Free; end;
end;

function MoveToStandard(AModel: TAIRobotModel; const APrev, ATarget: TAIRobotJointValues;
  AAllJoints: Boolean): string;
var Off, I, NA: Integer; Line: string; Changed: Boolean; SL: TStringList;
begin
  SL := TStringList.Create;
  try
    Off := ArmOffset(AModel);
    NA := Length(ATarget) - Off;
    if (Off = 1) and ((Length(APrev) <> Length(ATarget)) or not SameValue(APrev[0], ATarget[0], 1e-6)) then
      SL.Add('MOVEESTEIRA=' + FormatStdNum(ATarget[0]));
    Changed := Length(APrev) <> Length(ATarget);
    if not Changed then
      for I := Off to High(ATarget) do
        if not SameValue(APrev[I], ATarget[I], 1e-6) then Changed := True;
    if Changed and (NA > 0) then
    begin
      if AAllJoints then
      begin
        Line := 'MOVEJUNTAS=';
        for I := 0 to NA - 1 do
        begin
          if I > 0 then Line := Line + ',';
          Line := Line + FormatStdNum(JointToStdAngle(ATarget[Off + I]));
        end;
        SL.Add(Line);
      end
      else
        for I := 0 to NA - 1 do
          if (Length(APrev) <> Length(ATarget)) or not SameValue(APrev[Off + I], ATarget[Off + I], 1e-6) then
            SL.Add(Format('MOVESERVO=%d,%s', [I + 1, FormatStdNum(JointToStdAngle(ATarget[Off + I]))]));
    end;
    Result := SL.Text;
  finally SL.Free; end;
end;

end.
