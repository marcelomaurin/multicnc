unit multiarm_servocalform;

{ Tela "Calibrar servos pela camera": escolhe a junta, mostra o que o Google
  reconheceu na foto, faz o ensaio e aplica a correcao so quando o operador
  manda. A conta e a sequencia estao em multiarm_servocal; aqui ficam a camera,
  a chave (guardada, se pedido, cifrada pelo Windows) e os botoes.

  A janela nao e modal: PARAR e Esc continuam valendo nas duas telas. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, LCLType, IniFiles, base64,
  multisuite_controls, multisuite_icons, multisuite_i18n, multisuite_paths,
  airobot_model, airobot_driver, airobot_objects,
  aillmproviders, aiunifiedllm,
  multiarm_vision, multiarm_catalog, multiarm_protocol, multiarm_serialdriver, multiarm_table,
  multiarm_gemini, multiarm_servocal, multiarm_movecheck, multiarm_camview;

type
  TMACalGetDriver = function: TAIRobotDriver of object;
  TMACalGetModel = function: TAIRobotModel of object;
  TMACalAllow = function(out AReason: string): Boolean of object;
  TMACalConfirm = function(const ACaption, AMsg: string): Boolean of object;
  TMACalText = procedure(const S: string) of object;

  { o que a tela principal empresta }
  TMAServoCalHost = record
    Driver: TMACalGetDriver;
    Model: TMACalGetModel;
    Vision: TMAVisionStore;
    MayStart, MayMove: TMACalAllow;
    Confirm: TMACalConfirm;
    Log: TMACalText;
    StopClick: TNotifyEvent;
    BusyChanged: TNotifyEvent;
    ShowLive: TNotifyEvent;
    PoseChanged: TNotifyEvent;   // o programa passou a ler outro angulo no mesmo lugar
  end;

  TMAServoCalForm = class(TForm)
  private
    FHost: TMAServoCalHost;
    FCal: TMAServoCalibrator;
    FMove: TMAMoveCheck;
    FLiveImg: TAIVisionImage;
    FLiveMs: QWord;
    FLive, FMoveShown: Boolean;   // imagem ao vivo na foto; ultimo resultado foi o teste de movimento
    FSrc: TMACameraSource;
    FDepth: TAIDepthMap;
    FSensorName: string;
    FBmp: Graphics.TBitmap;
    FSrcOwned, FSimulated, FVerify, FWasBusy: Boolean;
    FRefA: TPoint;
    FRefClicks: Integer;
    FDragging: Boolean;
    FDragA, FDragB: TPoint;
    FCrop: TRect;              // pedaco enviado, em pixels da foto
    FJointMap: array of Integer;
    Photo: TPaintBox;
    JointBox, CamBox, ProviderBox, ModelBox: TComboBox;
    KeyEdit, SpanEdit, PosEdit, PhotosEdit, SpeedEdit, RefEdit: TEdit;
    RememberBox, VerifyBox: TCheckBox;
    HintLbl, StatusLbl: TLabel;
    ResultMemo: TMemo;
    PoseBtn, MoveBtn, LiveBtn, LocalBtn, ProbeBtn, StartBtn, HaltBtn, ApplyBtn, RemoveBtn: TSuiteButton;
    function Lbl(const AText: string; X, Y, W, H: Integer): TLabel;
    function Edt(const ACaption, AValue: string; X, Y, W: Integer): TEdit;
    function Btn(const AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind; AClick: TNotifyEvent): TSuiteButton;
    procedure SetInfo(const S: string; AKind: Integer = 0);
    function Num(E: TEdit; AMin, AMax: Double; out V: Double): Boolean;
    function Plan: TMAMeasurePlan;
    function OpenCamera(out AError: string): Boolean;
    procedure CloseCamera;
    procedure Launch(AProbe: Boolean; ALocal: Boolean = False);
    function ProgramAngle(out AValue: Double): Boolean;
    procedure LocalClick(Sender: TObject);
    procedure PhotoMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure PhotoUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure LoadKey;
    procedure SaveKey;
    function SelectedProviderKind: Integer;
    function CheckAIReady(const AKey, AModel: string; out AError: string): Boolean;
    procedure CalChange(Sender: TObject);
    function CalMove(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64; out AError: string): Boolean;
    function CalMoveStatus(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
    function CalGrab(AImage: TAIVisionImage): Boolean;
    function CalDepth(out ADepth: TAIDepthMap): Boolean;
    procedure DistanceInfo;
    procedure CalStopMotion(Sender: TObject);
    procedure Finished;
    procedure ShowPhoto(AImage: TAIVisionImage; ALive: Boolean = False);
    procedure BusyCheck;
    procedure MoveChange(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    procedure PhotoPaint(Sender: TObject);
    procedure PhotoDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    function FitRect: TRect;
    procedure JointChange(Sender: TObject);
    procedure ProbeClick(Sender: TObject);
    procedure StartClick(Sender: TObject);
    procedure PoseClick(Sender: TObject);
    function PoseMoved: Boolean;
    procedure PoseInfo;
    procedure ApplyPose;
    procedure ApplyClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure KeyDownUI(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CloseQueryUI(Sender: TObject; var CanClose: Boolean);
    procedure UpdateButtons;
  public
    constructor CreateFor(AOwner: TComponent; const AHost: TMAServoCalHost);
    destructor Destroy; override;
    procedure Poll;
    function Busy: Boolean;
    procedure Cancel(const AReason: string);
    { para o teste de interface }
    property Calibrator: TMAServoCalibrator read FCal;
    property KeyField: TEdit read KeyEdit;
    property JointField: TComboBox read JointBox;
    property CameraField: TComboBox read CamBox;
    property SpanField: TEdit read SpanEdit;
    property VerifyField: TCheckBox read VerifyBox;
    property RememberField: TCheckBox read RememberBox;
    property StartButton: TSuiteButton read StartBtn;
    property ProbeButton: TSuiteButton read ProbeBtn;
    property LocalButton: TSuiteButton read LocalBtn;
    property PoseButton: TSuiteButton read PoseBtn;
    property MoveButton: TSuiteButton read MoveBtn;
    property MoveCheck: TMAMoveCheck read FMove;
    property ResultText: TMemo read ResultMemo;
    property SendArea: TRect read FCrop write FCrop;
    property ApplyButton: TSuiteButton read ApplyBtn;
    property RemoveButton: TSuiteButton read RemoveBtn;
    property StatusLabel: TLabel read StatusLbl;
  end;

function ServoCalFile: string;
{ secao do arquivo: a correcao e do par perfil + protocolo }
function ServoCalSection(ADriver: TAIRobotDriver; AModel: TAIRobotModel): string;
{ correcao salva para o driver real; chamada ao conectar }
procedure ApplySavedServoCal(ADriver: TAIRobotDriver; AModel: TAIRobotModel);
{ soma as diferencas medidas na correcao guardada e liga no driver: o programa passa
  a mostrar o angulo da imagem e o braco nao se move. Devolve quantas juntas mudaram }
function ApplyPoseReadings(ADriver: TMASerialRobotDriver; AModel: TAIRobotModel;
  const AReadings: TMAPoseReadings; ALog: TMACalText): Integer;
{ tira a correcao das juntas; devolve quantas tinham }
function RemoveServoCal(ADriver: TMASerialRobotDriver; AModel: TAIRobotModel): Integer;

implementation

{$IFDEF WINDOWS}
uses Windows;

type
  TDataBlob = record
    Size: DWORD;
    Data: PByte;
  end;

function CryptProtectData(const AIn: TDataBlob; ADesc: PWideChar; AEntropy, AReserved, APrompt: Pointer;
  AFlags: DWORD; out AOut: TDataBlob): BOOL; stdcall; external 'crypt32.dll';
function CryptUnprotectData(const AIn: TDataBlob; ADesc, AEntropy, AReserved, APrompt: Pointer;
  AFlags: DWORD; out AOut: TDataBlob): BOOL; stdcall; external 'crypt32.dll';

function Protect(const S: string; ACipher: Boolean): string;
var A, B: TDataBlob; D: RawByteString; Ok: BOOL;
begin
  Result := '';
  if S = '' then Exit;
  if ACipher then D := S else D := DecodeStringBase64(S);
  if D = '' then Exit;
  A.Size := Length(D); A.Data := PByte(@D[1]);
  B := Default(TDataBlob);
  if ACipher then Ok := CryptProtectData(A, 'MultiArm', nil, nil, nil, 1, B)
  else Ok := CryptUnprotectData(A, nil, nil, nil, nil, 1, B);
  if not Ok then Exit;
  SetString(Result, PChar(B.Data), B.Size);
  LocalFree(HLOCAL(B.Data));
  if ACipher then Result := EncodeStringBase64(Result);
end;
{$ELSE}
function Protect(const S: string; ACipher: Boolean): string;
begin
  Result := '';   // sem cofre do sistema a chave nao e gravada
end;
{$ENDIF}

const
  PANEL_X = 560;

function ServoCalFile: string;
begin
  Result := SuiteConfigDir + 'multiarm_servos.ini';
end;

function ServoCalSection(ADriver: TAIRobotDriver; AModel: TAIRobotModel): string;
begin
  Result := AModel.Id;
  if ADriver is TMASerialRobotDriver then
    Result := Result + ' ' + TMASerialRobotDriver(ADriver).Dialect.Id;
end;

function ArmCount(AModel: TAIRobotModel): Integer;
begin
  Result := AModel.JointCount - Ord(HasTrack(AModel));
end;

procedure ApplySavedServoCal(ADriver: TAIRobotDriver; AModel: TAIRobotModel);
begin
  if ADriver is TMASerialRobotDriver then
    TMASerialRobotDriver(ADriver).SetServoCorrections(
      LoadServoCorrections(ServoCalFile, ServoCalSection(ADriver, AModel), ArmCount(AModel)));
end;

constructor TMAServoCalForm.CreateFor(AOwner: TComponent; const AHost: TMAServoCalHost);
var I: Integer; M: TAIRobotModel;
begin
  inherited CreateNew(AOwner, 0);
  FHost := AHost;
  FCal := TMAServoCalibrator.Create;
  FCal.OnMove := @CalMove; FCal.OnMoveStatus := @CalMoveStatus; FCal.OnGrab := @CalGrab; FCal.OnDepth := @CalDepth;
  FCal.OnStopMotion := @CalStopMotion; FCal.OnChange := @CalChange;
  FMove := TMAMoveCheck.Create;
  FMove.OnMove := @CalMove; FMove.OnMoveStatus := @CalMoveStatus; FMove.OnGrab := @CalGrab;
  FMove.OnStopMotion := @CalStopMotion; FMove.OnChange := @MoveChange;
  FLiveImg := TAIVisionImage.Create(0, 0);
  FBmp := Graphics.TBitmap.Create;
  Caption := SuiteTr('Calibrar servos pela camera');
  SetBounds(0, 0, 920, 680);
  Position := poOwnerFormCenter;
  BorderStyle := bsDialog;
  Color := clSuiteCard; Font.Name := SUITE_FONT; Font.Size := 10; Font.Color := clSuiteText;
  KeyPreview := True;
  OnKeyDown := @KeyDownUI;
  OnCloseQuery := @CloseQueryUI;

  Photo := TPaintBox.Create(Self);
  Photo.Parent := Self; Photo.SetBounds(16, 16, 528, 396);
  Photo.OnPaint := @PhotoPaint; Photo.OnMouseDown := @PhotoDown;
  Photo.OnMouseMove := @PhotoMove; Photo.OnMouseUp := @PhotoUp;
  HintLbl := Lbl('', 16, 418, 528, 38);
  ResultMemo := TMemo.Create(Self);
  ResultMemo.Parent := Self; ResultMemo.SetBounds(16, 460, 528, 148);
  ResultMemo.ReadOnly := True; ResultMemo.ScrollBars := ssAutoVertical;
  ResultMemo.Color := clSuiteCard; ResultMemo.Font.Color := clSuiteText;
  StatusLbl := Lbl('', 16, 626, 888, 38);
  StatusLbl.Font.Style := [fsBold];

  Lbl(SuiteTr('Junta'), PANEL_X, 14, 160, 18);
  JointBox := TComboBox.Create(Self);
  JointBox.Parent := Self; JointBox.Style := csDropDownList; JointBox.SetBounds(PANEL_X, 34, 164, 28);
  M := FHost.Model();
  for I := 0 to M.JointCount - 1 do
    if BuildMeasurePlan(M, I).Supported then
    begin
      SetLength(FJointMap, Length(FJointMap) + 1);
      FJointMap[High(FJointMap)] := I;
      JointBox.Items.Add(SuiteTr(M.Joints[I].Name));
    end;
  if JointBox.Items.Count > 0 then JointBox.ItemIndex := JointBox.Items.Count - 1;
  JointBox.OnChange := @JointChange;
  Lbl(SuiteTr('Camera'), PANEL_X + 180, 14, 160, 18);
  CamBox := TComboBox.Create(Self);
  CamBox.Parent := Self; CamBox.Style := csDropDownList; CamBox.SetBounds(PANEL_X + 180, 34, 164, 28);
  for I := 0 to FHost.Vision.CameraCount - 1 do CamBox.Items.Add(FHost.Vision.CameraAt(I).Name);
  if CamBox.Items.Count > 0 then CamBox.ItemIndex := 0;

  SpanEdit := Edt(SuiteTr('Curso do ensaio (graus)'), '60', PANEL_X, 72, 164);
  SpeedEdit := Edt(SuiteTr('Velocidade (%)'), '25', PANEL_X + 180, 72, 164);
  PosEdit := Edt(SuiteTr('Posicoes'), '5', PANEL_X, 130, 164);
  PhotosEdit := Edt(SuiteTr('Fotos por posicao'), '2', PANEL_X + 180, 130, 164);
  RefEdit := Edt(SuiteTr('Inclinacao da referencia na foto (graus)'), '0', PANEL_X, 188, 344);

  Lbl(SuiteTr('Provedor IA (CHATGPT)'), PANEL_X, 246, 164, 18);
  ProviderBox := TComboBox.Create(Self);
  ProviderBox.Parent := Self; ProviderBox.Style := csDropDownList;
  ProviderBox.SetBounds(PANEL_X, 266, 164, 28);
  ProviderBox.Items.Add(SuiteTr('Auto (CHATGPT)'));
  ProviderBox.Items.Add('OpenAI');
  ProviderBox.Items.Add('Google Gemini');
  ProviderBox.Items.Add('Anthropic Claude');
  ProviderBox.Items.Add('OpenRouter');
  ProviderBox.Items.Add('Ollama (local)');
  ProviderBox.Items.Add('OpenAI-compatible');
  ProviderBox.ItemIndex := 0;

  Lbl(SuiteTr('Modelo'), PANEL_X + 180, 246, 164, 18);
  ModelBox := TComboBox.Create(Self);
  ModelBox.Parent := Self; ModelBox.SetBounds(PANEL_X + 180, 266, 164, 28);
  for I := 0 to High(MA_VISION_MODELS) do ModelBox.Items.Add(MA_VISION_MODELS[I]);
  ModelBox.ItemIndex := 0;
  KeyEdit := Edt(SuiteTr('Chave da API (opcional se no CHATGPT)'), '', PANEL_X, 304, 344);
  KeyEdit.EchoMode := emPassword; KeyEdit.PasswordChar := '*';
  RememberBox := TCheckBox.Create(Self);
  RememberBox.Parent := Self; RememberBox.SetBounds(PANEL_X, 356, 344, 22);
  RememberBox.Caption := SuiteTr('Guardar a chave neste computador (cifrada)');
  VerifyBox := TCheckBox.Create(Self);
  VerifyBox.Parent := Self; VerifyBox.SetBounds(PANEL_X, 380, 344, 22);
  VerifyBox.Caption := SuiteTr('So conferir, com a correcao atual ligada');

  PoseBtn := Btn(SuiteTr('Ajustar o braco pela foto'), PANEL_X, 414, 344, sikTarget, @PoseClick);
  PoseBtn.SetLook(sbsSolid, clSuitePrimary, sikTarget);
  LocalBtn := Btn(SuiteTr('Tirar foto'), PANEL_X, 454, 168, sikEye, @LocalClick);
  ProbeBtn := Btn(SuiteTr('Testar foto'), PANEL_X + 176, 454, 168, sikEye, @ProbeClick);
  StartBtn := Btn(SuiteTr('Iniciar ensaio'), PANEL_X, 494, 168, sikPlay, @StartClick);
  HaltBtn := Btn(SuiteTr('PARAR'), PANEL_X + 176, 494, 168, sikStop, FHost.StopClick);
  HaltBtn.SetLook(sbsSolid, clSuiteDanger, sikStop);
  ApplyBtn := Btn(SuiteTr('Aplicar correcao'), PANEL_X, 534, 168, sikTarget, @ApplyClick);
  RemoveBtn := Btn(SuiteTr('Remover correcao'), PANEL_X + 176, 534, 168, sikTrash, @RemoveClick);
  MoveBtn := Btn(SuiteTr('Testar movimento'), PANEL_X, 574, 168, sikMove, @MoveClick);
  LiveBtn := Btn(SuiteTr('Ver ao vivo'), PANEL_X + 176, 574, 168, sikEye, FHost.ShowLive);
  LoadKey;
  JointChange(nil);
  SetInfo(SuiteTr('Comece por Tirar foto: nada se move e nada e enviado.'));
end;

destructor TMAServoCalForm.Destroy;
begin
  if FCal <> nil then FCal.OnChange := nil;
  if FMove <> nil then FMove.OnChange := nil;
  CloseCamera;
  FMove.Free;
  FLiveImg.Free;
  FCal.Free;
  FBmp.Free;
  inherited Destroy;
end;

function TMAServoCalForm.Lbl(const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self; Result.AutoSize := False; Result.WordWrap := True;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := AText; Result.Font.Color := clSuiteMuted;
end;

function TMAServoCalForm.Edt(const ACaption, AValue: string; X, Y, W: Integer): TEdit;
begin
  Lbl(ACaption, X, Y, W, 18);
  Result := TEdit.Create(Self);
  Result.Parent := Self; Result.SetBounds(X, Y + 20, W, 28); Result.Text := AValue;
end;

function TMAServoCalForm.Btn(const AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind;
  AClick: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := Self; Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText; Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AClick;
end;

procedure TMAServoCalForm.SetInfo(const S: string; AKind: Integer);
begin
  StatusLbl.Caption := S;
  case AKind of
    1: StatusLbl.Font.Color := clSuiteSuccess;
    2: StatusLbl.Font.Color := clSuiteDanger;
  else StatusLbl.Font.Color := clSuiteText;
  end;
end;

function TMAServoCalForm.Num(E: TEdit; AMin, AMax: Double; out V: Double): Boolean;
var F: TFormatSettings;
begin
  F := DefaultFormatSettings; F.DecimalSeparator := '.';
  Result := TryStrToFloat(StringReplace(Trim(E.Text), ',', '.', []), V, F) and (V >= AMin) and (V <= AMax);
  if Result then Exit;
  SetInfo(Format(SuiteTr('Valor invalido: use de %.0f a %.0f.'), [AMin, AMax]), 2);
  if E.CanFocus then E.SetFocus;
end;

function ApplyPoseReadings(ADriver: TMASerialRobotDriver; AModel: TAIRobotModel;
  const AReadings: TMAPoseReadings; ALog: TMACalText): Integer;
var C: TMAServoCorrections; I: Integer; R: TMAPoseReading;
begin
  Result := 0;
  C := LoadServoCorrections(ServoCalFile, ServoCalSection(ADriver, AModel), ArmCount(AModel));
  for I := 0 to High(AReadings) do
  begin
    R := AReadings[I];
    { menos de meio grau e ruido da foto }
    if not R.Found or (R.ArmIndex > High(C)) or (Abs(R.Diff) < 0.5) then Continue;
    C[R.ArmIndex] := ShiftCorrection(C[R.ArmIndex], R.Diff);
    Inc(Result);
    if Assigned(ALog) then
      ALog(Format(SuiteTr('Correcao: escala %.3f, ajuste %.1f graus.'), [C[R.ArmIndex].Scale, C[R.ArmIndex].Offset]) +
        ' (' + SuiteTr(AModel.Joints[R.JointIndex].Name) + ')');
  end;
  if Result = 0 then Exit;
  SaveServoCorrections(ServoCalFile, ServoCalSection(ADriver, AModel), C);
  ADriver.SetServoCorrections(C);
end;

function RemoveServoCal(ADriver: TMASerialRobotDriver; AModel: TAIRobotModel): Integer;
var C: TMAServoCorrections; I: Integer;
begin
  Result := 0;
  C := LoadServoCorrections(ServoCalFile, ServoCalSection(ADriver, AModel), ArmCount(AModel));
  for I := 0 to High(C) do
    if C[I].Active then begin C[I].Active := False; Inc(Result); end;
  if Result = 0 then Exit;
  SaveServoCorrections(ServoCalFile, ServoCalSection(ADriver, AModel), C);
  ADriver.SetServoCorrections(C);
end;

function TMAServoCalForm.Plan: TMAMeasurePlan;
begin
  Result := Default(TMAMeasurePlan);
  if (JointBox.ItemIndex >= 0) and (JointBox.ItemIndex <= High(FJointMap)) then
    Result := BuildMeasurePlan(FHost.Model(), FJointMap[JointBox.ItemIndex]);
end;

function TMAServoCalForm.Busy: Boolean;
begin
  Result := ((FCal <> nil) and FCal.Busy) or ((FMove <> nil) and FMove.Busy);
end;

procedure TMAServoCalForm.Cancel(const AReason: string);
begin
  if FCal <> nil then FCal.Cancel(AReason);
  if FMove <> nil then FMove.Cancel(AReason);
end;

procedure TMAServoCalForm.LoadKey;
var Ini: TIniFile; PName, MName: string; PIdx: Integer;
begin
  if FileExists(ServoCalFile) then
  begin
    Ini := TIniFile.Create(ServoCalFile);
    try
      KeyEdit.Text := Protect(Ini.ReadString('ai', 'chave_dpapi',
        Ini.ReadString('google', 'chave_dpapi', '')), False);
      RememberBox.Checked := KeyEdit.Text <> '';
      PIdx := Ini.ReadInteger('ai', 'provider_idx', 0);
      if (PIdx >= 0) and (PIdx < ProviderBox.Items.Count) then
        ProviderBox.ItemIndex := PIdx;
      MName := Trim(Ini.ReadString('ai', 'model', ''));
      if MName <> '' then ModelBox.Text := MName;
    finally Ini.Free; end;
  end;
  if ChatGPTConfigReady(PName, MName) and (ModelBox.Text = MA_VISION_MODELS[0]) and (MName <> '') then
    ModelBox.Text := MName;
end;

procedure TMAServoCalForm.SaveKey;
var Ini: TIniFile;
begin
  if not RememberBox.Checked and not FileExists(ServoCalFile) then Exit;
  ForceDirectories(ExtractFileDir(ServoCalFile));
  Ini := TIniFile.Create(ServoCalFile);
  try
    Ini.WriteInteger('ai', 'provider_idx', ProviderBox.ItemIndex);
    Ini.WriteString('ai', 'model', Trim(ModelBox.Text));
    if RememberBox.Checked then Ini.WriteString('ai', 'chave_dpapi', Protect(Trim(KeyEdit.Text), True))
    else Ini.DeleteKey('ai', 'chave_dpapi');
  finally Ini.Free; end;
end;

function TMAServoCalForm.SelectedProviderKind: Integer;
begin
  case ProviderBox.ItemIndex of
    1: Result := Ord(llmOpenAI);
    2: Result := Ord(llmGemini);
    3: Result := Ord(llmClaude);
    4: Result := Ord(llmOpenRouter);
    5: Result := Ord(llmOllama);
    6: Result := Ord(llmOpenAICompatible);
  else
    Result := -1;
  end;
end;

function TMAServoCalForm.CheckAIReady(const AKey, AModel: string; out AError: string): Boolean;
var Prov: Integer; PName, MName: string;
begin
  Result := True;
  AError := '';
  Prov := SelectedProviderKind;
  if Trim(AKey) <> '' then Exit;
  if (Prov >= 0) and (AILLMProviderAccess(TAILLMProviderKind(Prov)) = paLocal) then Exit;
  if ChatGPTConfigReady(PName, MName) then Exit;
  Result := False;
  AError := SuiteTr('Configure a IA no CHATGPT ou digite a chave da API.');
end;

function TMAServoCalForm.OpenCamera(out AError: string): Boolean;
var CamName: string; Cam: TMACameraEntry; Owned: Boolean; Src: TMACameraSource;
begin
  Result := False;
  AError := SuiteTr('Cadastre uma camera na etapa Visao.');
  CamName := CamBox.Text;
  Cam := FHost.Vision.FindCamera(CamName);
  if Cam = nil then Exit;
  AError := '';
  if (Cam.Kind = mckKinectV1) and not FHost.Confirm(SuiteTr('Kinect'),
    SuiteTr('Ao abrir o Kinect, o motor de inclinacao pode se mover. Continuar?')) then
  begin
    AError := SuiteTr('Abertura do Kinect cancelada pelo operador.');
    Exit;
  end;
  CloseCamera;
  Src := FHost.Vision.AcquireCameraSource(CamName, Owned, AError);
  if Src = nil then Exit;
  FSrc := Src; FSrcOwned := Owned;
  if not FSrc.Open then
  begin
    AError := FSrc.LastError;
    if AError = '' then AError := SuiteTr('Falha ao abrir a camera.');
    CloseCamera;
    Exit;
  end;
  Result := True;
end;

procedure TMAServoCalForm.CloseCamera;
begin
  if FSrcOwned then FSrc.Free;
  FSrc := nil;
end;

function TMAServoCalForm.ProgramAngle(out AValue: Double): Boolean;
var D: TAIRobotDriver; P: TAIRobotJointValues; I: Integer;
begin
  AValue := 0;
  D := FHost.Driver();
  I := FCal.Config.Plan.JointIndex;
  Result := (D <> nil) and (D.State = rdsEnabled) and FCal.Config.Plan.Supported;
  if not Result then Exit;
  P := D.JointPositions;
  Result := I <= High(P);
  if Result then AValue := P[I];
end;

{ a camera mede todos os segmentos com o braco parado; o programa e que se ajusta }
procedure TMAServoCalForm.PoseClick(Sender: TObject);
var C: TMACalConfig; Err: string; D: TAIRobotDriver; Real: Boolean;
begin
  if Busy then Exit;
  if not FHost.MayStart(Err) then begin SetInfo(Err, 2); Exit; end;
  C := Default(TMACalConfig);
  C.Pose := BuildPosePlan(FHost.Model());
  if Length(C.Pose.Joints) = 0 then begin SetInfo(SuiteTr('Este braco nao pode ser medido pela foto.'), 2); Exit; end;
  C.Plan := C.Pose.Joints[High(C.Pose.Joints)].Plan;
  C.ProbeOnly := True; C.Photos := 3; C.Crop := FCrop; C.SettleMs := 1000;
  C.Key := Trim(KeyEdit.Text); C.Model := Trim(ModelBox.Text);
  C.ProviderKind := SelectedProviderKind; C.UseChatGPT := True;
  if not Num(RefEdit, -180, 180, C.ReferenceDeg) then Exit;
  if not CheckAIReady(C.Key, C.Model, Err) then begin SetInfo(Err, 2); Exit; end;
  if not FHost.Confirm(SuiteTr('Ajustar o braco pela foto'),
    SuiteTr('O braco fica parado. Camera de lado, com o ombro, o cotovelo e a garra aparecendo.') + LineEnding +
    Format(SuiteTr('%d fotos da camera serao enviadas a IA (CHATGPT).'), [C.Photos]) + ' ' + SuiteTr('Continuar?')) then Exit;
  SaveKey;
  if not OpenCamera(Err) then begin SetInfo(Err, 2); Exit; end;
  D := FHost.Driver();
  { sem robo ligado a foto so informa os angulos }
  if (D <> nil) and (D.State = rdsEnabled) then C.StartPose := D.JointPositions;
  Real := (Length(C.StartPose) > 0) and not D.Simulated;
  if Real and FSrc.IsSimulated then
  begin
    CloseCamera;
    SetInfo(SuiteTr('A camera escolhida e simulada: use uma camera ao vivo com o braco real.'), 2);
    Exit;
  end;
  FSimulated := not Real;
  FMoveShown := False; FVerify := False;
  ResultMemo.Clear;
  if not FCal.Start(C, GetTickCount64, Err) then
  begin
    CloseCamera;
    SetInfo(SuiteTr(Err), 2);
  end;
  UpdateButtons;
end;

{ o robo andou, desligou ou trocou depois da foto: a medida nao vale mais }
function TMAServoCalForm.PoseMoved: Boolean;
var D: TAIRobotDriver; P: TAIRobotJointValues; I: Integer;
begin
  Result := True;
  D := FHost.Driver();
  if not (D is TMASerialRobotDriver) or (D.State <> rdsEnabled) then Exit;
  P := D.JointPositions;
  if (Length(P) = 0) or (Length(P) <> Length(FCal.Config.StartPose)) then Exit;
  for I := 0 to High(P) do if Abs(P[I] - FCal.Config.StartPose[I]) > 0.01 then Exit;
  Result := False;
end;

procedure TMAServoCalForm.PoseInfo;
var I: Integer; M: TAIRobotModel; R: TMAPoseReading; JName: string;
begin
  M := FHost.Model();
  if Length(FCal.Readings) > 0 then DistanceInfo;
  for I := 0 to High(FCal.Readings) do
  begin
    R := FCal.Readings[I];
    JName := SuiteTr(M.Joints[R.JointIndex].Name);
    if not R.Found then
      ResultMemo.Lines.Add(Format(SuiteTr('%s: nao apareceu na foto.'), [JName]))
    else if Length(FCal.Config.StartPose) = 0 then
      ResultMemo.Lines.Add(Format(SuiteTr('%s: %.1f graus na foto.'), [JName, JointToStdAngle(R.Real)]))
    else
      ResultMemo.Lines.Add(Format(SuiteTr('%s: na foto (verde) %.1f, no programa (amarelo) %.1f, diferenca %.1f graus.'),
        [JName, JointToStdAngle(R.Real), JointToStdAngle(R.Expected), R.Diff]));
  end;
  if FCal.Outcome <> coDone then
    SetInfo(SuiteTr(FCal.Message), 2 * Ord(FCal.Outcome = coFailed))
  else if FSimulated then
    SetInfo(SuiteTr('Angulos medidos. Para ajustar o programa, conecte e habilite o braco real.'), 1)
  else
    SetInfo(SuiteTr('Angulos medidos. Confira os pontos na foto e clique em Aplicar correcao: o programa se ajusta e o braco nao se move.'), 1);
end;

procedure TMAServoCalForm.ApplyPose;
var N: Integer; D: TAIRobotDriver; M: TAIRobotModel;
begin
  if PoseMoved then
  begin
    ApplyBtn.Enabled := False;
    SetInfo(SuiteTr('O braco mudou de posicao depois da foto. Repita a medida.'), 2);
    Exit;
  end;
  D := FHost.Driver(); M := FHost.Model();
  N := ApplyPoseReadings(TMASerialRobotDriver(D), M, FCal.Readings, FHost.Log);
  ApplyBtn.Enabled := False;
  if N = 0 then begin SetInfo(SuiteTr('O programa ja mostra os angulos da foto: nada para ajustar.'), 1); Exit; end;
  if Assigned(FHost.PoseChanged) then FHost.PoseChanged(Self);
  Photo.Invalidate;
  SetInfo(SuiteTr('Programa ajustado aos angulos da foto. Leve o braco a outra posicao e repita para conferir.'), 1);
end;

procedure TMAServoCalForm.LocalClick(Sender: TObject);
begin
  Launch(True, True);
end;

procedure TMAServoCalForm.Launch(AProbe: Boolean; ALocal: Boolean);
var C: TMACalConfig; V: Double; Err: string; D: TAIRobotDriver; M: TAIRobotModel; T: TMADoubleArray;
begin
  if Busy then Exit;
  D := FHost.Driver(); M := FHost.Model();
  if not FHost.MayStart(Err) then begin SetInfo(Err, 2); Exit; end;
  C := Default(TMACalConfig);
  C.Plan := Plan;
  if not C.Plan.Supported then begin SetInfo(SuiteTr('Esta junta nao pode ser medida pela foto.'), 2); Exit; end;
  C.ProbeOnly := AProbe; C.LocalOnly := ALocal; C.Crop := FCrop;
  C.Key := Trim(KeyEdit.Text); C.Model := Trim(ModelBox.Text);
  C.ProviderKind := SelectedProviderKind; C.UseChatGPT := True;
  C.SettleMs := 1000;
  if not Num(RefEdit, -180, 180, C.ReferenceDeg) then Exit;
  if not ALocal and not CheckAIReady(C.Key, C.Model, Err) then begin SetInfo(Err, 2); Exit; end;
  if not AProbe then
  begin
    if not Num(SpanEdit, 20, 180, C.SpanDeg) or not Num(SpeedEdit, 5, 100, C.Speed) then Exit;
    C.Speed := C.Speed / 100;
    if not Num(PosEdit, 3, 15, V) then Exit;
    C.Positions := Round(V);
    if not Num(PhotosEdit, 1, 5, V) then Exit;
    C.Photos := Round(V);
    if (D = nil) or (D.State <> rdsEnabled) then
    begin
      SetInfo(SuiteTr('Conecte e habilite o robo antes do ensaio.'), 2);
      Exit;
    end;
    C.StartPose := D.JointPositions;
    if Length(C.StartPose) <> M.JointCount then begin SetInfo(SuiteTr('Posicao do braco desconhecida.'), 2); Exit; end;
    C.MinValue := M.Joints[C.Plan.JointIndex].MinValue;
    C.MaxValue := M.Joints[C.Plan.JointIndex].MaxValue;
    T := CalTargets(C.StartPose[C.Plan.JointIndex], C.SpanDeg, C.MinValue, C.MaxValue, C.Positions);
    { recusado no meio, o braco ficaria parado fora do lugar }
    if not SweepAboveTable(M, C.StartPose, C.Plan.JointIndex, T[0], T[High(T)], Err) then
    begin
      SetInfo(SuiteTr('O ensaio passaria abaixo da mesa. Leve o braco a posicao inicial ou diminua o curso do ensaio.') + ' ' + Err, 2);
      Exit;
    end;
    if not FHost.Confirm(SuiteTr('Calibrar servos pela camera'),
      Format(SuiteTr('A junta %s vai se mover de %.0f a %.0f graus (servo) e voltar. As outras ficam paradas.'),
        [JointBox.Text, JointToStdAngle(T[0]), JointToStdAngle(T[High(T)])]) + LineEnding +
      Format(SuiteTr('%d fotos da camera serao enviadas a IA (CHATGPT).'), [C.Positions * C.Photos]) + LineEnding +
      SuiteTr('A area do braco esta livre e a parada de emergencia ao alcance?')) then
    begin
      SetInfo(SuiteTr('Ensaio cancelado.'));
      Exit;
    end;
  end
  else if not ALocal and not FHost.Confirm(SuiteTr('Calibrar servos pela camera'),
    Format(SuiteTr('%d fotos da camera serao enviadas a IA (CHATGPT).'), [1]) + ' ' + SuiteTr('Continuar?')) then Exit;
  if not ALocal then SaveKey;
  if not OpenCamera(Err) then begin SetInfo(Err, 2); Exit; end;
  { a confirmacao espera o operador: o robo pode ter mudado de estado }
  FSimulated := AProbe or (D = nil) or D.Simulated;
  if not AProbe and not D.Simulated and FSrc.IsSimulated then
  begin
    CloseCamera;
    SetInfo(SuiteTr('A camera escolhida e simulada: use uma camera ao vivo com o braco real.'), 2);
    Exit;
  end;
  FMoveShown := False;
  FVerify := not AProbe and VerifyBox.Checked;
  ResultMemo.Clear;
  { mede o servo como ele e, sem a correcao de antes }
  if not AProbe and not FVerify and (D is TMASerialRobotDriver) then
    TMASerialRobotDriver(D).SetServoCorrections(nil);
  if not FCal.Start(C, GetTickCount64, Err) then
  begin
    CloseCamera;
    if not AProbe then ApplySavedServoCal(D, M);
    SetInfo(SuiteTr(Err), 2);
  end;
  UpdateButtons;
end;

function TMAServoCalForm.CalMove(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64;
  out AError: string): Boolean;
var D: TAIRobotDriver; Info: TAIRobotCommandInfo;
begin
  Result := False;
  AId := 0;
  D := FHost.Driver();
  if (D = nil) or (D.State <> rdsEnabled) then begin AError := 'O robo nao esta habilitado.'; Exit; end;
  if not FHost.MayMove(AError) then Exit;
  AId := D.MoveJoints(APose, ASpeed);
  Result := D.CommandInfo(AId, Info) and not (Info.Status in [rcsRejected, rcsFailed]);
  if not Result then AError := Info.Message;
end;

function TMAServoCalForm.CalMoveStatus(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
var D: TAIRobotDriver; Info: TAIRobotCommandInfo;
begin
  AMessage := '';
  Result := rcsFailed;
  D := FHost.Driver();
  if (D = nil) or not D.CommandInfo(AId, Info) then Exit;
  Result := Info.Status; AMessage := Info.Message;
end;

function TMAServoCalForm.CalGrab(AImage: TAIVisionImage): Boolean;
begin
  Result := (FSrc <> nil) and FSrc.Grab and (FSrc.State <> mcsNoSignal) and (FSrc.FrameAgeMs < 500) and
    FSrc.ReadFrame(AImage, FDepth) and (AImage.Width > 0);
end;

function TMAServoCalForm.CalDepth(out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil;
  Result := False;
  FSensorName := '';
  if FSrc = nil then Exit;
  FSensorName := FSrc.SensorName;
  Result := FSrc.ReadDepthOnColor(ADepth);
end;

{ qual Kinect e e se ele mediu a distancia do braco }
procedure TMAServoCalForm.DistanceInfo;
var D: Double;
begin
  if (FSensorName = '') or FCal.Config.Plan.FromAbove then Exit;
  if FCal.Used3D then
    ResultMemo.Lines.Add(Format(SuiteTr('%s: braco a %.0f cm, angulo medido em 3D.'), [FSensorName, FCal.ArmDistance / 10]))
  else
  begin
    ResultMemo.Lines.Add(Format(SuiteTr('%s: sem a distancia do braco, angulo so pela foto.'), [FSensorName]));
    D := GuessDistance(FCal.Config.Plan, FCal.Points, FCal.Image.Width) / 10;
    if D > 0 then
      ResultMemo.Lines.Add(Format(SuiteTr('O braco parece estar a uns %.0f cm. Para medir em 3D, deixe a camera de 80 a 100 cm dele.'), [D]));
  end;
end;

procedure TMAServoCalForm.CalStopMotion(Sender: TObject);
var D: TAIRobotDriver;
begin
  D := FHost.Driver();
  if (D <> nil) and (D.State = rdsMoving) then D.Stop;
end;

procedure TMAServoCalForm.CalChange(Sender: TObject);
begin
  case FCal.State of
    csMove: SetInfo(Format(SuiteTr('Movendo (%d%%)...'), [FCal.Progress]));
    csLocate: begin ShowPhoto(FCal.Image); SetInfo(Format(SuiteTr('O Google esta localizando o braco (%d%%)...'), [FCal.Progress])); end;
    csReturn: SetInfo(SuiteTr('Voltando a posicao inicial...'));
    csIdle: Finished;
  end;
  BusyCheck;
end;

procedure TMAServoCalForm.BusyCheck;
begin
  if Busy = FWasBusy then Exit;
  FWasBusy := Busy;
  UpdateButtons;
  if Assigned(FHost.BusyChanged) then FHost.BusyChanged(Self);
end;

{ teste de movimento: so a camera confere, nada vai para o Google }
procedure TMAServoCalForm.MoveClick(Sender: TObject);
var P: TMAMeasurePlan; D: TAIRobotDriver; M: TAIRobotModel; Pose: TAIRobotJointValues; Target, Speed: Double; Err: string;
begin
  if Busy then Exit;
  D := FHost.Driver(); M := FHost.Model();
  if not FHost.MayStart(Err) then begin SetInfo(Err, 2); Exit; end;
  P := Plan;
  if not P.Supported then begin SetInfo(SuiteTr('Esta junta nao pode ser medida pela foto.'), 2); Exit; end;
  if (D = nil) or (D.State <> rdsEnabled) then
  begin
    SetInfo(SuiteTr('Conecte e habilite o robo antes do ensaio.'), 2);
    Exit;
  end;
  if D.Simulated then
  begin
    SetInfo(SuiteTr('O robo esta em simulacao: o braco real nao se mexe. Desmarque Simulacao e conecte na porta do braco.'), 2);
    Exit;
  end;
  if not Num(SpeedEdit, 5, 100, Speed) then Exit;
  Pose := D.JointPositions;
  if Length(Pose) <> M.JointCount then begin SetInfo(SuiteTr('Posicao do braco desconhecida.'), 2); Exit; end;
  Target := MoveCheckTarget(Pose[P.JointIndex], M.Joints[P.JointIndex].MinValue, M.Joints[P.JointIndex].MaxValue, 20);
  if not SweepAboveTable(M, Pose, P.JointIndex, Target, Target, Err) then
  begin
    SetInfo(SuiteTr('O ensaio passaria abaixo da mesa. Leve o braco a posicao inicial ou diminua o curso do ensaio.') + ' ' + Err, 2);
    Exit;
  end;
  if not FHost.Confirm(SuiteTr('Testar movimento'),
    Format(SuiteTr('A junta %s vai se mover de %.0f a %.0f graus (servo) e voltar. As outras ficam paradas.'),
      [JointBox.Text, JointToStdAngle(Pose[P.JointIndex]), JointToStdAngle(Target)]) + LineEnding +
    SuiteTr('A area do braco esta livre e a parada de emergencia ao alcance?')) then
  begin
    SetInfo(SuiteTr('Ensaio cancelado.'));
    Exit;
  end;
  if not OpenCamera(Err) then begin SetInfo(Err, 2); Exit; end;
  if FSrc.IsSimulated then
  begin
    CloseCamera;
    SetInfo(SuiteTr('A camera escolhida e simulada: use uma camera ao vivo com o braco real.'), 2);
    Exit;
  end;
  ResultMemo.Clear;
  FMoveShown := True;
  if not FMove.Start(Pose, P.JointIndex, Target, Speed / 100, FCrop, 1000, GetTickCount64, Err) then
  begin
    CloseCamera;
    SetInfo(SuiteTr(Err), 2);
  end;
  UpdateButtons;
end;

procedure TMAServoCalForm.MoveChange(Sender: TObject);
begin
  case FMove.State of
    msStill1, msStill2: SetInfo(SuiteTr('Fotografando o braco parado...'));
    msGo: SetInfo(SuiteTr('Movendo a junta...'));
    msMoved: SetInfo(SuiteTr('Fotografando o braco deslocado...'));
    msBack: SetInfo(SuiteTr('Voltando a posicao inicial...'));
    msIdle:
      begin
        CloseCamera;
        ShowPhoto(FMove.Image);
        if FMove.Verdict <> mvNone then
          ResultMemo.Lines.Add(Format(SuiteTr('%s: mudaram %d pontos da imagem; com o braco parado, %d.'),
            [JointBox.Text, FMove.Changed, FMove.Noise]));
        SetInfo(SuiteTr(FMove.Message), 2 * Ord(FMove.Outcome = coFailed) + Ord(FMove.Outcome = coDone));
        if Assigned(FHost.Log) then
          FHost.Log(SuiteTr('Testar movimento') + ' (' + JointBox.Text + '): ' + StatusLbl.Caption);
      end;
  end;
  BusyCheck;
end;

procedure TMAServoCalForm.Finished;
var I: Integer; F: TMAServoFit; S: string; A, B, Side: Double; D: TAIRobotDriver; M: TAIRobotModel;
begin
  CloseCamera;
  ShowPhoto(FCal.Image);
  if Length(FCal.Config.Pose.Joints) > 0 then
  begin
    PoseInfo;
    if Assigned(FHost.Log) then FHost.Log(SuiteTr('Ajustar o braco pela foto') + ': ' + StatusLbl.Caption);
    UpdateButtons;
    Exit;
  end;
  if not FCal.Config.ProbeOnly then
  begin
    { com qualquer desfecho volta a correcao que estava valendo }
    ApplySavedServoCal(FHost.Driver(), FHost.Model());
    F := FCal.Fit;
    ResultMemo.Lines.BeginUpdate;
    try
      DistanceInfo;
      if FCal.Misses > 0 then
        ResultMemo.Lines.Add(Format(SuiteTr('%d foto(s) sem o braco reconhecido.'), [FCal.Misses]));
      if F.Ok then
      begin
        ResultMemo.Lines.Add(Format(SuiteTr('Fotos usadas: %d de %d. Espalhamento: %.1f graus.'), [F.Used, F.Total, F.Rms]));
        ResultMemo.Lines.Add(Format(SuiteTr('Erro do servo: medio %.1f, maior %.1f graus.'), [F.MeanBefore, F.MaxBefore]));
        if not FVerify then
        begin
          ResultMemo.Lines.Add(Format(SuiteTr('Correcao: escala %.3f, ajuste %.1f graus.'), [F.Scale, F.Offset]));
          if F.Scale < 0 then
            ResultMemo.Lines.Add(SuiteTr('O servo gira ao contrario: a correcao inverte o sentido.'));
          M := FHost.Model();
          A := M.Joints[FCal.Config.Plan.JointIndex].MinValue * F.Scale + F.Offset;
          B := M.Joints[FCal.Config.Plan.JointIndex].MaxValue * F.Scale + F.Offset;
          ResultMemo.Lines.Add(Format(SuiteTr('Com a correcao, esta junta alcanca de %.0f a %.0f graus.'),
            [JointToStdAngle(Math.Min(A, B)), JointToStdAngle(Math.Max(A, B))]));
        end;
      end;
      for I := 0 to High(FCal.Commanded) do
        ResultMemo.Lines.Add(Format(SuiteTr('Pedido %.1f, angulo na foto %.1f'),
          [JointToStdAngle(FCal.Commanded[I]), FCal.Measured[I]]));
    finally ResultMemo.Lines.EndUpdate; end;
    ResultMemo.SelStart := 0;
  end
  else if FCal.Config.LocalOnly then
  begin
    if FSensorName <> '' then ResultMemo.Lines.Add(Format(SuiteTr('Camera: %s.'), [FSensorName]));
  end
  else if (FCal.Outcome = coDone) and not FCal.Config.Plan.FromAbove and
    (Angle3D(FCal.Config.Plan, FCal.Points, FCal.Depth, FCal.Image.Width, FCal.Image.Height, FCal.Config.ReferenceDeg, A, Side, B) or
     ImageAngle(FCal.Config.Plan, FCal.Points, FCal.Config.ReferenceDeg, A, Side)) then
  begin
    DistanceInfo;
    A := JointToStdAngle(SideToJoint(A, Side < 0, FCal.Config.Plan.Relative));
    D := FHost.Driver();
    if ProgramAngle(B) then
    begin
      ResultMemo.Lines.Add(Format(SuiteTr('Angulo na foto (verde): %.1f. No programa (amarelo): %.1f graus.'), [A, JointToStdAngle(B)]));
      if D.Simulated then ResultMemo.Lines.Add(SuiteTr('O robo esta em simulacao: o angulo do programa nao e o do braco real.'));
    end
    else
      ResultMemo.Lines.Add(Format(SuiteTr('Angulo na foto: %.1f graus.'), [A]));
  end;
  S := SuiteTr(FCal.Message);
  case FCal.Outcome of
    coDone:
      if FCal.Config.LocalOnly then SetInfo(SuiteTr('Foto tirada, nada foi enviado. Arraste um retangulo em volta do braco: so esse pedaco vai para o Google, ampliado. O botao direito volta para a foto inteira.'), 1)
      else if FCal.Config.ProbeOnly then SetInfo(SuiteTr('Braco reconhecido. Confira se os pontos cairam no centro das articulacoes.'), 1)
      else if FVerify then SetInfo(Format(SuiteTr('Conferido: erro medio de %.1f graus com a correcao atual.'), [FCal.Fit.MeanBefore]), 1)
      else if FSimulated then SetInfo(SuiteTr('Ensaio terminado em simulacao: nada para aplicar.'), 1)
      else SetInfo(SuiteTr('Medida pronta. Clique em Aplicar correcao para usar.'), 1);
    coFailed: SetInfo(S, 2);
    coCancelled: SetInfo(S);
  end;
  if Assigned(FHost.Log) then FHost.Log(SuiteTr('Calibrar servos pela camera') + ': ' + StatusLbl.Caption);
  UpdateButtons;
end;

procedure TMAServoCalForm.Poll;
begin
  if FCal.Busy then FCal.Poll(GetTickCount64);
  if FMove.Busy then FMove.Poll(GetTickCount64);
  { enquanto o braco anda, a foto da tela vira imagem ao vivo }
  if (FSrc <> nil) and (FMove.Moving or (FCal.State in [csMove, csSettle, csReturn])) and
    (GetTickCount64 - FLiveMs >= 80) then
  begin
    FLiveMs := GetTickCount64;
    if CalGrab(FLiveImg) then ShowPhoto(FLiveImg, True);
  end;
end;

procedure TMAServoCalForm.UpdateButtons;
var B: Boolean;
begin
  B := Busy;
  JointBox.Enabled := not B; CamBox.Enabled := not B; ModelBox.Enabled := not B; KeyEdit.Enabled := not B;
  PoseBtn.Enabled := not B; LocalBtn.Enabled := not B; ProbeBtn.Enabled := not B; StartBtn.Enabled := not B; RemoveBtn.Enabled := not B; MoveBtn.Enabled := not B;
  HaltBtn.Enabled := B;
  ApplyBtn.Enabled := not B and not FMoveShown and not FSimulated and not FVerify and (FCal.Outcome = coDone) and
    ((Length(FCal.Config.Pose.Joints) > 0) or (FCal.Fit.Ok and not FCal.Config.ProbeOnly));
end;

procedure TMAServoCalForm.ApplyClick(Sender: TObject);
var C: TMAServoCorrections; I: Integer; D: TAIRobotDriver; M: TAIRobotModel;
begin
  if not ApplyBtn.Enabled then Exit;
  if Length(FCal.Config.Pose.Joints) > 0 then begin ApplyPose; Exit; end;
  D := FHost.Driver(); M := FHost.Model();
  if not (D is TMASerialRobotDriver) then begin SetInfo(SuiteTr('Conecte e habilite o robo antes do ensaio.'), 2); Exit; end;
  C := LoadServoCorrections(ServoCalFile, ServoCalSection(D, M), ArmCount(M));
  I := FCal.Config.Plan.ArmIndex;
  if I > High(C) then Exit;
  C[I].Active := True; C[I].Scale := FCal.Fit.Scale; C[I].Offset := FCal.Fit.Offset;
  SaveServoCorrections(ServoCalFile, ServoCalSection(D, M), C);
  TMASerialRobotDriver(D).SetServoCorrections(C);
  if Assigned(FHost.PoseChanged) then FHost.PoseChanged(Self);
  ApplyBtn.Enabled := False;
  SetInfo(SuiteTr('Correcao salva: vale a partir do proximo movimento. Repita o ensaio com "So conferir" para ver o erro que sobrou.'), 1);
  if Assigned(FHost.Log) then
    FHost.Log(Format(SuiteTr('Correcao: escala %.3f, ajuste %.1f graus.'), [C[I].Scale, C[I].Offset]) + ' (' + JointBox.Text + ')');
end;

procedure TMAServoCalForm.RemoveClick(Sender: TObject);
var C: TMAServoCorrections; I: Integer; D: TAIRobotDriver; M: TAIRobotModel;
begin
  if Busy then Exit;
  D := FHost.Driver(); M := FHost.Model();
  if not (D is TMASerialRobotDriver) then begin SetInfo(SuiteTr('Desligue a simulacao para mexer na correcao do braco real.'), 2); Exit; end;
  C := LoadServoCorrections(ServoCalFile, ServoCalSection(D, M), ArmCount(M));
  I := Plan.ArmIndex;
  if (I < 0) or (I > High(C)) or not C[I].Active then
  begin
    SetInfo(SuiteTr('Esta junta nao tem correcao.'));
    Exit;
  end;
  C[I].Active := False;
  SaveServoCorrections(ServoCalFile, ServoCalSection(D, M), C);
  TMASerialRobotDriver(D).SetServoCorrections(C);
  if Assigned(FHost.PoseChanged) then FHost.PoseChanged(Self);
  SetInfo(SuiteTr('Correcao removida desta junta.'), 1);
end;

procedure TMAServoCalForm.ProbeClick(Sender: TObject);
begin
  Launch(True);
end;

procedure TMAServoCalForm.StartClick(Sender: TObject);
begin
  Launch(False);
end;

procedure TMAServoCalForm.JointChange(Sender: TObject);
var P: TMAMeasurePlan; S: string;
begin
  P := Plan;
  if not P.Supported then S := SuiteTr('Esta junta nao pode ser medida pela foto.')
  else if P.FromAbove then S := SuiteTr('Camera de cima, reta para baixo, com o braco esticado.')
  else S := SuiteTr('Camera de lado, na altura do braco e de frente para o plano em que ele dobra.');
  if P.Supported then
    S := S + ' ' + SuiteTr('Clique em dois pontos da mesa ou do trilho na foto para marcar a referencia.');
  HintLbl.Caption := S;
  { o ajuste pela foto usa a referencia com qualquer junta escolhida }
  RefEdit.Enabled := P.Supported;
  FRefClicks := 0;
  { resultado de outra junta nao pode ser aplicado nesta }
  ApplyBtn.Enabled := ApplyBtn.Enabled and ((Length(FCal.Config.Pose.Joints) > 0) or (P.JointIndex = FCal.Config.Plan.JointIndex));
  if Sender = nil then UpdateButtons;
end;

function TMAServoCalForm.FitRect: TRect;
var S: Double; W, H: Integer;
begin
  if (FBmp.Width = 0) or (FBmp.Height = 0) then Exit(Classes.Rect(0, 0, 0, 0));
  S := Math.Min(Photo.Width / FBmp.Width, Photo.Height / FBmp.Height);
  W := Round(FBmp.Width * S); H := Round(FBmp.Height * S);
  Result := Classes.Bounds((Photo.Width - W) div 2, (Photo.Height - H) div 2, W, H);
end;

procedure TMAServoCalForm.ShowPhoto(AImage: TAIVisionImage; ALive: Boolean);
begin
  FLive := ALive;
  VisionImageToBitmap(AImage, FBmp);
  Photo.Invalidate;
end;

procedure TMAServoCalForm.PhotoPaint(Sender: TObject);
var R, Z: TRect; Pts: TMAImagePoints; I: Integer; Q: array of TPoint; S, A, V, Side, L: Double;

  procedure Link(A, B: Integer);
  begin
    if (A > High(Pts)) or (B > High(Pts)) or not Pts[A].Found or not Pts[B].Found then Exit;
    Photo.Canvas.Line(Q[A].X, Q[A].Y, Q[B].X, Q[B].Y);
  end;

  { o braco inteiro como o programa acha que esta, a partir do ombro da foto }
  procedure ProgramArm;
  var K, N: Integer; D: TAIRobotDriver; P: TAIRobotJointValues; Sum, G, X, Y: Double; J: TMAPoseJoint;
  begin
    D := FHost.Driver();
    if (D = nil) or (D.State <> rdsEnabled) or (Length(FCal.Readings) = 0) then Exit;
    P := D.JointPositions;
    Sum := 0; X := 0; Y := 0;
    for K := 0 to High(FCal.Config.Pose.Joints) do
    begin
      J := FCal.Config.Pose.Joints[K];
      if (J.Points[0] > High(Pts)) or (J.Points[1] > High(Pts)) or not Pts[J.Points[0]].Found or
        not Pts[J.Points[1]].Found or (J.Plan.JointIndex > High(P)) then Exit;
      if K = 0 then begin X := Q[J.Points[0]].X; Y := Q[J.Points[0]].Y; end;
      Sum := Sum + P[J.Plan.JointIndex];
      if FCal.PoseLeft then G := 180 - Sum else G := Sum;
      G := DegToRad(G + FCal.Config.ReferenceDeg);
      N := Round(Hypot(Q[J.Points[1]].X - Q[J.Points[0]].X, Q[J.Points[1]].Y - Q[J.Points[0]].Y));
      Photo.Canvas.Line(Round(X), Round(Y), Round(X + N * Cos(G)), Round(Y - N * Sin(G)));
      X := X + N * Cos(G); Y := Y - N * Sin(G);
    end;
  end;

begin
  Photo.Canvas.Brush.Color := clSuiteSurface;
  Photo.Canvas.FillRect(Photo.ClientRect);
  R := FitRect;
  if R.Right <= R.Left then
  begin
    Photo.Canvas.Font.Color := clSuiteMuted;
    Photo.Canvas.TextOut(16, 16, SuiteTr('A foto da camera aparece aqui.'));
    Exit;
  end;
  Photo.Canvas.StretchDraw(R, FBmp);
  Pts := nil;
  if not FLive and not FMoveShown then Pts := FCal.Points;
  SetLength(Q, Length(Pts));
  S := (R.Right - R.Left) / FBmp.Width;
  for I := 0 to High(Pts) do
    Q[I] := Classes.Point(R.Left + Round(Pts[I].X * S), R.Top + Round(Pts[I].Y * S));
  Photo.Canvas.Pen.Color := clLime; Photo.Canvas.Pen.Width := 3;
  if Length(FCal.Config.Pose.Joints) = 0 then begin Link(0, 1); Link(2, 0); end
  else if Length(Pts) > 0 then
  begin
    for I := 0 to High(FCal.Config.Pose.Joints) do
      Link(FCal.Config.Pose.Joints[I].Points[0], FCal.Config.Pose.Joints[I].Points[1]);
    Photo.Canvas.Pen.Color := clYellow;
    ProgramArm;
  end;
  { onde o programa acha que o elo esta, na mesma foto }
  if (Length(Pts) > 0) and FCal.Config.ProbeOnly and (Length(FCal.Config.Pose.Joints) = 0) and not FCal.Config.Plan.FromAbove and ProgramAngle(V) and
    ImageAngle(FCal.Config.Plan, Pts, FCal.Config.ReferenceDeg, A, Side) then
  begin
    V := SideToJoint(V, Side < 0, FCal.Config.Plan.Relative);
    A := ArcTan2(Pts[0].Y - Pts[1].Y, Pts[1].X - Pts[0].X) + DegToRad(V - A);
    L := Hypot(Q[1].X - Q[0].X, Q[1].Y - Q[0].Y);
    Photo.Canvas.Pen.Color := clYellow;
    Photo.Canvas.Line(Q[0].X, Q[0].Y, Q[0].X + Round(L * Cos(A)), Q[0].Y - Round(L * Sin(A)));
  end;
  Photo.Canvas.Pen.Color := clLime;
  Photo.Canvas.Pen.Width := 2; Photo.Canvas.Brush.Color := clRed;
  for I := 0 to High(Pts) do
    if Pts[I].Found then Photo.Canvas.Ellipse(Q[I].X - 6, Q[I].Y - 6, Q[I].X + 7, Q[I].Y + 7);
  if FRefClicks = 1 then
  begin
    Photo.Canvas.Brush.Color := clYellow;
    Photo.Canvas.Ellipse(FRefA.X - 4, FRefA.Y - 4, FRefA.X + 5, FRefA.Y + 5);
  end;
  if FMoveShown and not FLive and not Busy and (FMove.Box.Right > FMove.Box.Left) then
  begin
    { onde a camera viu mudanca }
    Photo.Canvas.Brush.Style := bsClear;
    Photo.Canvas.Pen.Color := clLime; Photo.Canvas.Pen.Width := 2;
    Photo.Canvas.Rectangle(R.Left + Round(FMove.Box.Left * S), R.Top + Round(FMove.Box.Top * S),
      R.Left + Round(FMove.Box.Right * S), R.Top + Round(FMove.Box.Bottom * S));
    Photo.Canvas.Brush.Style := bsSolid;
  end;
  Z := Classes.Rect(0, 0, 0, 0);
  if FDragging then
    Z := Classes.Rect(Math.Min(FDragA.X, FDragB.X), Math.Min(FDragA.Y, FDragB.Y), Math.Max(FDragA.X, FDragB.X), Math.Max(FDragA.Y, FDragB.Y))
  else if FCrop.Right > FCrop.Left then
    Z := Classes.Rect(R.Left + Round(FCrop.Left * S), R.Top + Round(FCrop.Top * S),
      R.Left + Round(FCrop.Right * S), R.Top + Round(FCrop.Bottom * S));
  if Z.Right > Z.Left then
  begin
    Photo.Canvas.Brush.Style := bsClear;
    Photo.Canvas.Pen.Color := clAqua; Photo.Canvas.Pen.Width := 2;
    Photo.Canvas.Rectangle(Z.Left, Z.Top, Z.Right, Z.Bottom);
    Photo.Canvas.Brush.Style := bsSolid;
  end;
end;

procedure TMAServoCalForm.PhotoDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Busy or (FBmp.Width = 0) then Exit;
  if Button = mbRight then FCrop := Classes.Rect(0, 0, 0, 0)
  else if Button = mbLeft then
  begin
    FDragging := True;
    FDragA := Classes.Point(X, Y); FDragB := FDragA;
  end;
  Photo.Invalidate;
end;

procedure TMAServoCalForm.PhotoMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if not FDragging then Exit;
  FDragB := Classes.Point(X, Y);
  Photo.Invalidate;
end;

{ arrastar marca o pedaco que vai para o Google; clicar marca a referencia }
procedure TMAServoCalForm.PhotoUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var A, S: Double; F: TFormatSettings; R: TRect;
begin
  if not FDragging or (Button <> mbLeft) then Exit;
  FDragging := False;
  Photo.Invalidate;
  if Busy then Exit;
  R := FitRect;
  if (R.Right > R.Left) and (Abs(X - FDragA.X) >= 30) and (Abs(Y - FDragA.Y) >= 30) then
  begin
    S := FBmp.Width / (R.Right - R.Left);
    FCrop.Left := EnsureRange(Round((Math.Min(X, FDragA.X) - R.Left) * S), 0, FBmp.Width);
    FCrop.Right := EnsureRange(Round((Math.Max(X, FDragA.X) - R.Left) * S), 0, FBmp.Width);
    FCrop.Top := EnsureRange(Round((Math.Min(Y, FDragA.Y) - R.Top) * S), 0, FBmp.Height);
    FCrop.Bottom := EnsureRange(Round((Math.Max(Y, FDragA.Y) - R.Top) * S), 0, FBmp.Height);
    if (FCrop.Right - FCrop.Left < 32) or (FCrop.Bottom - FCrop.Top < 32) then FCrop := Classes.Rect(0, 0, 0, 0);
    Exit;
  end;
  if not RefEdit.Enabled or (Hypot(X - FDragA.X, Y - FDragA.Y) > 8) then Exit;
  if FRefClicks = 0 then
  begin
    FRefA := Classes.Point(X, Y); FRefClicks := 1;
  end
  else
  begin
    FRefClicks := 0;
    if Hypot(X - FRefA.X, Y - FRefA.Y) >= 40 then
    begin
      A := RadToDeg(ArcTan2(FRefA.Y - Y, X - FRefA.X));
      if A > 90 then A := A - 180 else if A <= -90 then A := A + 180;
      F := DefaultFormatSettings; F.DecimalSeparator := '.';
      RefEdit.Text := FormatFloat('0.0', A, F);
    end;
  end;
  Photo.Invalidate;
end;

procedure TMAServoCalForm.KeyDownUI(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  Key := 0;
  if Assigned(FHost.StopClick) then FHost.StopClick(Self);
end;

procedure TMAServoCalForm.CloseQueryUI(Sender: TObject; var CanClose: Boolean);
begin
  Cancel(SuiteTr('Ensaio cancelado.'));
  CanClose := True;
end;

end.
