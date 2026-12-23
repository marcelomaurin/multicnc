unit multiarm_liveform;

{ Janela "Camera ao vivo": mostra a operacao enquanto ela acontece, tira foto e
  grava em video. So le a camera (compartilhada com a vigia, a calibracao e o
  programa): nada aqui move o robo, alem do botao PARAR, que o interrompe. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, StdCtrls, ExtCtrls, LCLType, LCLIntf,
  multisuite_controls, multisuite_icons, multisuite_i18n, multisuite_paths,
  airobot_model, airobot_driver, airobot_objects,
  multiarm_vision, multiarm_camview, multiarm_protocol, multiarm_video, multiarm_servocalform;

type
  TMALiveForm = class(TForm)
  private
    FHost: TMAServoCalHost;
    FSrc: TMACameraSource;
    FSrcOwned, FPolling: Boolean;
    FImage: TAIVisionImage;
    FBmp: Graphics.TBitmap;
    FVideo: TMAVideoRecorder;
    FLastTry, FLastFrame, FRecSince: QWord;
    View: TPaintBox;
    CamBox: TComboBox;
    PowerBtn, PhotoBtn, RecBtn, FolderBtn, HaltBtn: TSuiteButton;
    StatusLbl: TLabel;
    function Btn(const AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind; AClick: TNotifyEvent): TSuiteButton;
    procedure SetInfo(const S: string; AKind: Integer = 0);
    procedure UpdateButtons;
    procedure Stamp(ANow: QWord);
    procedure PowerClick(Sender: TObject);
    procedure PhotoClick(Sender: TObject);
    procedure RecClick(Sender: TObject);
    procedure FolderClick(Sender: TObject);
    procedure ViewPaint(Sender: TObject);
    procedure KeyDownUI(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CloseUI(Sender: TObject; var CloseAction: TCloseAction);
    function NewFile(const AExt: string): string;
  public
    constructor CreateFor(AOwner: TComponent; const AHost: TMAServoCalHost);
    destructor Destroy; override;
    procedure Poll;
    procedure TurnOn(const ACamera: string = '');
    procedure TurnOff;
    procedure StopVideo;
    function Live: Boolean;
    function Recording: Boolean;
    property CameraField: TComboBox read CamBox;
    property PowerButton: TSuiteButton read PowerBtn;
    property PhotoButton: TSuiteButton read PhotoBtn;
    property RecordButton: TSuiteButton read RecBtn;
    property StatusLabel: TLabel read StatusLbl;
  end;

var
  { outra pasta para fotos e videos (testes); vazio = Videos\MultiArm do usuario }
  MALiveFolder: string = '';

function LiveFolder: string;

implementation

{$IFDEF WINDOWS}
uses windirs;
{$ENDIF}

const
  LIVE_FPS = 10;
  LOST_MS = 3000;

function LiveFolder: string;
begin
  Result := MALiveFolder;
  {$IFDEF WINDOWS}
  if Result = '' then Result := GetWindowsSpecialDir(CSIDL_MYVIDEO, False);
  {$ENDIF}
  if Result = '' then Result := SuiteConfigDir;
  Result := IncludeTrailingPathDelimiter(Result);
  if MALiveFolder = '' then Result := Result + 'MultiArm' + PathDelim;
end;

constructor TMALiveForm.CreateFor(AOwner: TComponent; const AHost: TMAServoCalHost);
var I: Integer;
begin
  inherited CreateNew(AOwner, 0);
  FHost := AHost;
  FImage := TAIVisionImage.Create(0, 0);
  FBmp := Graphics.TBitmap.Create;
  Caption := SuiteTr('Camera ao vivo');
  SetBounds(0, 0, 672, 620);
  Constraints.MinWidth := 660; Constraints.MinHeight := 420;
  Position := poDesigned;
  Left := Max(0, Screen.WorkAreaRect.Right - 700); Top := Screen.WorkAreaRect.Top + 40;
  FormStyle := fsStayOnTop;      // continua visivel com o clique na tela principal
  Color := clSuiteCard; Font.Name := SUITE_FONT; Font.Size := 10; Font.Color := clSuiteText;
  KeyPreview := True;
  OnKeyDown := @KeyDownUI;
  OnClose := @CloseUI;

  CamBox := TComboBox.Create(Self);
  CamBox.Parent := Self; CamBox.Style := csDropDownList; CamBox.SetBounds(16, 15, 190, 28);
  for I := 0 to FHost.Vision.CameraCount - 1 do CamBox.Items.Add(FHost.Vision.CameraAt(I).Name);
  if CamBox.Items.Count > 0 then CamBox.ItemIndex := 0;
  PowerBtn := Btn('', 216, 12, 104, sikEye, @PowerClick);
  PhotoBtn := Btn(SuiteTr('Tirar foto'), 328, 12, 104, sikImage, @PhotoClick);
  RecBtn := Btn('', 440, 12, 104, sikCircle, @RecClick);
  HaltBtn := Btn(SuiteTr('PARAR'), 552, 12, 104, sikStop, FHost.StopClick);
  HaltBtn.SetLook(sbsSolid, clSuiteDanger, sikStop);

  View := TPaintBox.Create(Self);
  View.Parent := Self; View.SetBounds(16, 56, 640, 480);
  View.Anchors := [akLeft, akTop, akRight, akBottom];
  View.OnPaint := @ViewPaint;
  StatusLbl := TLabel.Create(Self);
  StatusLbl.Parent := Self; StatusLbl.AutoSize := False; StatusLbl.WordWrap := True;
  StatusLbl.SetBounds(16, 548, 500, 56);
  StatusLbl.Anchors := [akLeft, akRight, akBottom];
  FolderBtn := Btn(SuiteTr('Abrir pasta'), 528, 548, 128, sikFolder, @FolderClick);
  FolderBtn.Anchors := [akRight, akBottom];
  UpdateButtons;
  SetInfo(SuiteTr('Escolha a camera e clique em Ligar.'));
end;

destructor TMALiveForm.Destroy;
begin
  if FVideo <> nil then FVideo.Finish;
  FVideo.Free;
  if FSrcOwned then FSrc.Free;
  FBmp.Free;
  FImage.Free;
  inherited Destroy;
end;

function TMALiveForm.Btn(const AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind;
  AClick: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := Self; Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText; Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AClick;
end;

procedure TMALiveForm.SetInfo(const S: string; AKind: Integer);
begin
  StatusLbl.Caption := S;
  case AKind of
    1: StatusLbl.Font.Color := clSuiteSuccess;
    2: StatusLbl.Font.Color := clSuiteDanger;
  else StatusLbl.Font.Color := clSuiteText;
  end;
end;

procedure TMALiveForm.UpdateButtons;
begin
  if Live then PowerBtn.Caption := SuiteTr('Desligar') else PowerBtn.Caption := SuiteTr('Ligar');
  if Recording then
  begin
    RecBtn.Caption := SuiteTr('Parar video');
    RecBtn.SetLook(sbsSolid, clSuiteDanger, sikStop);
  end
  else
  begin
    RecBtn.Caption := SuiteTr('Gravar');
    RecBtn.SetLook(sbsSoft, clSuiteDanger, sikCircle);
  end;
  CamBox.Enabled := not Live;
  PhotoBtn.Enabled := Live and (FLastFrame > 0);
  RecBtn.Enabled := PhotoBtn.Enabled;
end;

function TMALiveForm.Live: Boolean;
begin
  Result := FSrc <> nil;
end;

function TMALiveForm.Recording: Boolean;
begin
  Result := FVideo <> nil;
end;

procedure TMALiveForm.TurnOn(const ACamera: string);
var Src: TMACameraSource; Err: string;
begin
  if Live then Exit;
  if CamBox.Items.IndexOf(ACamera) >= 0 then CamBox.ItemIndex := CamBox.Items.IndexOf(ACamera);
  if CamBox.Text = '' then begin SetInfo(SuiteTr('Cadastre uma camera na etapa Visao.'), 2); Exit; end;
  Err := '';
  Src := FHost.Vision.AcquireCameraSource(CamBox.Text, FSrcOwned, Err);
  if Src = nil then begin SetInfo(SuiteTr(Err), 2); Exit; end;
  if not Src.Open then
  begin
    Err := Src.LastError;
    if Err = '' then Err := 'Falha ao abrir a camera.';
    if FSrcOwned then Src.Free;
    FSrcOwned := False;
    SetInfo(SuiteTr(Err), 2);
    Exit;
  end;
  FSrc := Src;
  FLastTry := 0; FLastFrame := 0;
  UpdateButtons;
  SetInfo(SuiteTr('Esperando a imagem da camera...'));
end;

procedure TMALiveForm.TurnOff;
begin
  StopVideo;
  if FSrcOwned then FSrc.Free;
  FSrc := nil; FSrcOwned := False;
  FLastFrame := 0;
  FBmp.SetSize(0, 0);
  UpdateButtons;
  View.Invalidate;
end;

function TMALiveForm.NewFile(const AExt: string): string;
var Base: string; N: Integer;
begin
  ForceDirectories(LiveFolder);
  Base := LiveFolder + 'multiarm_' + FormatDateTime('yyyy-mm-dd_hhnnss', Now);
  Result := Base + AExt;
  N := 2;
  while FileExists(Result) do begin Result := Base + '_' + IntToStr(N) + AExt; Inc(N); end;
end;

{ hora e angulos pedidos pelo programa, escritos na propria imagem: vao junto no video }
procedure TMALiveForm.Stamp(ANow: QWord);
var D: TAIRobotDriver; M: TAIRobotModel; P: TAIRobotJointValues; S: string; I, H: Integer;
begin
  D := FHost.Driver(); M := FHost.Model();
  S := FormatDateTime('hh:nn:ss', Now) + '   ';
  if (D = nil) or not (D.State in [rdsEnabled, rdsMoving]) then S := S + SuiteTr('robo desabilitado')
  else
  begin
    if D.Simulated then S := S + SuiteTr('SIMULACAO') + '   ';
    P := D.JointPositions;
    for I := 0 to Min(High(P), M.JointCount - 1) do
      if M.Joints[I].Kind = jkPrismatic then S := S + Format('%s %.0f mm   ', [SuiteTr(M.Joints[I].Name), P[I]])
      else S := S + Format('%s %.0f°   ', [SuiteTr(M.Joints[I].Name), JointToStdAngle(P[I])]);
  end;
  with FBmp.Canvas do
  begin
    Font.Name := SUITE_FONT; Font.Height := -Max(12, FBmp.Height div 32); Font.Color := clWhite;
    H := TextHeight('Ag') + 6;
    Brush.Style := bsSolid; Brush.Color := clBlack;
    FillRect(Rect(0, FBmp.Height - H, FBmp.Width, FBmp.Height));
    TextOut(8, FBmp.Height - H + 3, Trim(S));
  end;
end;

procedure TMALiveForm.Poll;
var T: QWord; D: TAIDepthMap; Img: TAIVisionImage;
begin
  if FPolling or (FSrc = nil) then Exit;
  T := GetTickCount64;
  if T - FLastTry < 1000 div LIVE_FPS - 20 then Exit;
  if FLastTry = 0 then FRecSince := T;
  FLastTry := T;
  FPolling := True;
  try
    if FSrc.Grab and (FSrc.State <> mcsNoSignal) and FSrc.ReadFrame(FImage, D) and (FImage.Width > 0) then
    begin
      VisionImageToBitmap(FImage, FBmp);
      Stamp(T);
      if FLastFrame = 0 then
      begin
        FLastFrame := T;
        UpdateButtons;
      end;
      FLastFrame := T;
      if Recording then
      begin
        Img := TAIVisionImage.Create(0, 0);
        try
          BitmapToVisionImage(FBmp, Img);
          FVideo.AddFrame(Img, T);
        finally Img.Free; end;
      end;
      View.Invalidate;
      if Recording then SetInfo(Format(SuiteTr('Gravando: %d s'), [(T - FRecSince) div 1000]), 2)
      else if Pos('multiarm_', StatusLbl.Caption) = 0 then SetInfo(SuiteTr('Ao vivo.'), 1);
    end;
    if Recording and FVideo.Broken then StopVideo;
    if (T - Max(FLastFrame, FRecSince) > LOST_MS) and (FLastFrame > 0) or
      ((FLastFrame = 0) and (T - FRecSince > 8000)) then
    begin
      { sem imagem o video pararia no ultimo quadro: fecha o que ja foi gravado }
      TurnOff;
      SetInfo(SuiteTr('A camera nao mandou imagem nova.'), 2);
    end;
  finally FPolling := False; end;
end;

procedure TMALiveForm.PowerClick(Sender: TObject);
begin
  if Live then begin TurnOff; SetInfo(SuiteTr('Camera desligada.')); end
  else TurnOn;
end;

procedure TMALiveForm.PhotoClick(Sender: TObject);
var P: TPortableNetworkGraphic; F: string;
begin
  if not Live or (FBmp.Width = 0) then Exit;
  P := TPortableNetworkGraphic.Create;
  try
    try
      F := NewFile('.png');
      P.Assign(FBmp);
      P.SaveToFile(F);
      SetInfo(Format(SuiteTr('Foto salva: %s'), [F]), 1);
    except
      on E: Exception do SetInfo(E.Message, 2);
    end;
  finally P.Free; end;
end;

procedure TMALiveForm.RecClick(Sender: TObject);
begin
  if Recording then begin StopVideo; Exit; end;
  if not Live or (FBmp.Width = 0) then Exit;
  FRecSince := GetTickCount64;
  try
    FVideo := TMAVideoRecorder.Create(NewFile('.avi'), FBmp.Width, FBmp.Height, LIVE_FPS, FRecSince);
  except
    on E: Exception do begin FVideo := nil; SetInfo(E.Message, 2); end;
  end;
  UpdateButtons;
end;

procedure TMALiveForm.StopVideo;
var S: string; V: TMAVideoRecorder;
begin
  if FVideo = nil then Exit;
  V := FVideo;
  FVideo := nil;
  try
    V.Finish;
    if V.Frames = 0 then SetInfo(SuiteTr(V.LastError), 2)
    else
    begin
      S := Format(SuiteTr('Video salvo (%d s): %s'), [V.Frames div V.Fps, V.FileName]);
      if V.LastError <> '' then S := SuiteTr(V.LastError) + ' ' + S;
      SetInfo(S, 1 + Ord(V.LastError <> ''));
      if Assigned(FHost.Log) then FHost.Log(S);
    end;
  finally V.Free; end;
  UpdateButtons;
end;

procedure TMALiveForm.FolderClick(Sender: TObject);
begin
  ForceDirectories(LiveFolder);
  OpenDocument(LiveFolder);
end;

procedure TMALiveForm.ViewPaint(Sender: TObject);
var S: Double; W, H: Integer; R: TRect;
begin
  View.Canvas.Brush.Color := clSuiteSurface;
  View.Canvas.FillRect(View.ClientRect);
  if (FBmp.Width = 0) or (FBmp.Height = 0) then
  begin
    View.Canvas.Font.Color := clSuiteMuted;
    View.Canvas.TextOut(16, 16, SuiteTr('A imagem ao vivo aparece aqui.'));
    Exit;
  end;
  S := Min(View.Width / FBmp.Width, View.Height / FBmp.Height);
  W := Round(FBmp.Width * S); H := Round(FBmp.Height * S);
  R := Bounds((View.Width - W) div 2, (View.Height - H) div 2, W, H);
  View.Canvas.StretchDraw(R, FBmp);
  if Recording then
  begin
    View.Canvas.Brush.Color := clRed; View.Canvas.Pen.Color := clWhite;
    View.Canvas.Ellipse(R.Right - 32, R.Top + 12, R.Right - 12, R.Top + 32);
  end;
end;

procedure TMALiveForm.KeyDownUI(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  Key := 0;
  if Assigned(FHost.StopClick) then FHost.StopClick(Self);
end;

procedure TMALiveForm.CloseUI(Sender: TObject; var CloseAction: TCloseAction);
begin
  TurnOff;
  CloseAction := caHide;
end;

end.
