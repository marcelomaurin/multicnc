unit simucnc_halot_form;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Math, Forms, Controls, ExtCtrls, StdCtrls, Graphics,
  multisuite_controls, multisuite_icons, multisuite_i18n, simucnc_halot,
  simucnc_halot_server;
type
  THalotSimForm = class(TForm)
  private
    FServer:THalotSimServer;
    FTimer:TTimer;
    FHeader:TSuiteHeader;
    FStart,FPause:TSuiteButton;
    FSpeed,FFault:TComboBox;
    FState,FTime,FDetail:TLabel;
    FPaint:TPaintBox;
    FPreview:TBitmap;
    FPreviewLayer:Integer;
    FPreviewJobId:QWord;
    FLastTick:QWord;
    FStartError:string;
    FLastActive:Boolean;
    FLastState:THalotSimState;
    FLastFault:THalotSimFault;
    FLastReceived,FLastExpected,FLastLayer:Integer;
    FLastJobId:QWord;
    FLastElapsed,FLastLayerElapsed,FLastSpeed:Double;
    FLastReason,FLastStartError:string;
    FHasSnapshot:Boolean;
    procedure StartClick(Sender:TObject);
    procedure PauseClick(Sender:TObject);
    procedure SettingsChanged(Sender:TObject);
    procedure LanguageChanged(Sender:TObject);
    procedure Tick(Sender:TObject);
    procedure PaintScene(Sender:TObject);
    procedure UpdateText;
    procedure UpdatePreview;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
  end;
implementation
const StateNames:array[THalotSimState] of string =
  ('Esperando','Recebendo','Pronta','Imprimindo','Pausada','Conexão perdida','Arquivo recusado','Terminada');
      FaultNames:array[THalotSimFault] of string =
  ('Sem defeito','Rede lenta','Queda a 50%','Sem espaço','Ocupada','Arquivo de outro modelo');
constructor THalotSimForm.Create(AOwner:TComponent);
var Panel,Info:TPanel; L:TLabel; I:Integer;
begin
  inherited CreateNew(AOwner);
  Caption:='Simulador HALOT-R6'; Position:=poScreenCenter;
  SetBounds(0,0,Min(920,Screen.Width-30),Min(680,Screen.Height-80));
  Constraints.MinWidth:=520; Constraints.MinHeight:=430; Color:=clSuiteSurface;
  FServer:=THalotSimServer.Create; FPreview:=TBitmap.Create; FPreviewLayer:=-1; FPreviewJobId:=0;
  FHeader:=TSuiteHeader.Create(Self); FHeader.Name:='HalotHeader'; FHeader.Parent:=Self; FHeader.SetBounds(0,0,ClientWidth,72); FHeader.Align:=alTop;
  FHeader.Setup('Simulador HALOT-R6','Somente simulação local: 127.0.0.1:18188',sikCNC);
  FHeader.OnLangChange:=@LanguageChanged;
  Panel:=TPanel.Create(Self); Panel.Name:='HalotControls'; Panel.Parent:=Self;
  Panel.SetBounds(0,FHeader.Top+FHeader.Height,ClientWidth,104); Panel.Align:=alTop; Panel.Caption:='';
  Panel.BevelOuter:=bvNone; Panel.Color:=clSuiteCard;
  FStart:=TSuiteButton.Create(Self); FStart.Name:='HalotStart'; FStart.Parent:=Panel; FStart.SetBounds(12,8,132,32);
  FStart.Caption:='Iniciar TCP'; FStart.SetLook(sbsSolid,clSuiteSuccess,sikPlay); FStart.OnClick:=@StartClick;
  FPause:=TSuiteButton.Create(Self); FPause.Parent:=Panel; FPause.SetBounds(150,8,132,32);
  FPause.Caption:='Pausar'; FPause.SetLook(sbsOutline,clSuitePrimary,sikStop); FPause.OnClick:=@PauseClick;
  L:=TLabel.Create(Self); L.Parent:=Panel; L.SetBounds(12,50,100,20); L.Caption:='Velocidade';
  FSpeed:=TComboBox.Create(Self); FSpeed.Parent:=Panel; FSpeed.Style:=csDropDownList;
  FSpeed.SetBounds(12,70,100,28); FSpeed.Items.Add('1x'); FSpeed.Items.Add('10x');
  FSpeed.Items.Add('50x'); FSpeed.Items.Add('100x'); FSpeed.ItemIndex:=0; FSpeed.OnChange:=@SettingsChanged;
  L:=TLabel.Create(Self); L.Parent:=Panel; L.SetBounds(126,50,200,20); L.Caption:='Defeito simulado';
  FFault:=TComboBox.Create(Self); FFault.Parent:=Panel; FFault.SetBounds(126,70,235,28); FFault.Style:=csDropDownList;
  for I:=Ord(Low(THalotSimFault)) to Ord(High(THalotSimFault)) do FFault.Items.Add(SuiteTr(FaultNames[THalotSimFault(I)]));
  FFault.ItemIndex:=0; FFault.OnChange:=@SettingsChanged;
  Info:=TPanel.Create(Self); Info.Parent:=Self; Info.Align:=alBottom; Info.Height:=96;
  Info.BevelOuter:=bvNone; Info.Color:=clSuiteCard;
  FState:=TLabel.Create(Self); FState.Name:='HalotState'; FState.Parent:=Info; FState.Align:=alTop; FState.AutoSize:=False; FState.Height:=24;
  FState.Font.Style:=[fsBold];
  FTime:=TLabel.Create(Self); FTime.Parent:=Info; FTime.Align:=alTop; FTime.AutoSize:=False; FTime.Height:=22;
  FDetail:=TLabel.Create(Self); FDetail.Parent:=Info; FDetail.Align:=alClient; FDetail.AutoSize:=False; FDetail.WordWrap:=True;
  FPaint:=TPaintBox.Create(Self); FPaint.Name:='HalotView'; FPaint.Parent:=Self; FPaint.Align:=alClient; FPaint.OnPaint:=@PaintScene;
  FTimer:=TTimer.Create(Self); FTimer.Interval:=35; FTimer.OnTimer:=@Tick; FLastTick:=GetTickCount64;
  LanguageChanged(Self); FTimer.Enabled:=True;
end;
destructor THalotSimForm.Destroy;
begin
  if Assigned(FTimer) then FTimer.Enabled:=False;
  FServer.Free; FPreview.Free; inherited Destroy;
end;
procedure THalotSimForm.StartClick(Sender:TObject);
begin
  FStartError:='';
  if FServer.Active then FServer.Stop
  else if not FServer.Start(18188) then FStartError:=FServer.LastError;
  FHasSnapshot:=False;
  UpdateText; UpdatePreview; FPaint.Invalidate;
end;
procedure THalotSimForm.PauseClick(Sender:TObject);
begin FServer.Session.TogglePause; FHasSnapshot:=False; UpdateText; FPaint.Invalidate; end;
procedure THalotSimForm.SettingsChanged(Sender:TObject);
const Speeds:array[0..3] of Double=(1,10,50,100);
begin
  if FSpeed.ItemIndex>=0 then FServer.Session.Speed:=Speeds[FSpeed.ItemIndex];
  if FFault.ItemIndex>=0 then FServer.Session.Fault:=THalotSimFault(FFault.ItemIndex);
  FHasSnapshot:=False;
  UpdateText;
end;
procedure THalotSimForm.LanguageChanged(Sender:TObject);
var I,Selected:Integer;
begin
  SuiteTranslateForm(Self);
  FHeader.Setup(SuiteTr('Simulador HALOT-R6'),'Somente simulação local: 127.0.0.1:18188',sikCNC);
  Selected:=FFault.ItemIndex;
  FFault.Items.BeginUpdate;
  try
    FFault.Items.Clear;
    for I:=Ord(Low(THalotSimFault)) to Ord(High(THalotSimFault)) do
      FFault.Items.Add(SuiteTr(FaultNames[THalotSimFault(I)]));
    FFault.ItemIndex:=Selected;
  finally FFault.Items.EndUpdate; end;
  UpdateText;
end;
procedure THalotSimForm.UpdateText;
var S:THalotSimSession; L:THalotSimLayer; Phase:string;
begin
  S:=FServer.Session;
  if FServer.Active then FStart.Caption:=SuiteTr('Parar TCP') else FStart.Caption:=SuiteTr('Iniciar TCP');
  FPause.Enabled:=S.State in [hsPrinting,hsPaused];
  if S.State=hsPaused then FPause.Caption:=SuiteTr('Retomar') else FPause.Caption:=SuiteTr('Pausar');
  FState.Caption:=SuiteTr(StateNames[S.State])+'  |  '+SuiteTr('Defeito simulado')+': '+SuiteTr(FaultNames[S.Fault]);
  if S.Expected>0 then
    FTime.Caption:=Format('%s: %d / %d bytes  |  %s', [S.FileName,S.Received,S.Expected,FormatFloat('0',S.Speed)+'x'])
  else FTime.Caption:='127.0.0.1:18188';
  FDetail.Caption:=S.Reason;
  if FStartError<>'' then FDetail.Caption:=FStartError;
  if (S.Job.Count>0) and (S.State in [hsReady,hsPrinting,hsPaused,hsFinished]) then
  begin
    L:=S.Job.Layer(S.CurrentLayer);
    if S.LayerElapsed<L.Exposure then Phase:=SuiteTr('Exposição')
    else if S.LayerElapsed<L.Exposure+60*L.Lift/L.LiftSpeed then Phase:=SuiteTr('Subida')
    else if S.LayerElapsed<L.Exposure+60*L.Lift/L.LiftSpeed+60*L.Lift/L.RetractSpeed then Phase:=SuiteTr('Descida')
    else Phase:=SuiteTr('Espera');
    FDetail.Caption:=Format('%s: %d/%d  |  %s: %.1f s  |  %s: %.1f mm  |  %.1f / %.1f s',
      [SuiteTr('Camada'),S.CurrentLayer+1,S.Job.Count,SuiteTr('Exposição'),L.Exposure,
       SuiteTr('Subida'),L.Lift,S.Elapsed,S.Job.Seconds]);
    FDetail.Caption:=FDetail.Caption+'  |  '+SuiteTr('Tempo do arquivo')+': '+IntToStr(S.Job.SecondsHeader)+' s';
    if S.State in [hsPrinting,hsPaused] then FDetail.Caption:=FDetail.Caption+'  |  '+Phase;
  end;
end;
procedure THalotSimForm.UpdatePreview;
var S:THalotSimSession; Pixels:TBytes; X,Y,SX,SY,Gray,W,H:Integer;
begin
  S:=FServer.Session;
  if (S.Job.Count=0) or not (S.State in [hsReady,hsPrinting,hsPaused,hsFinished]) then
  begin FPreviewLayer:=-1; FPreviewJobId:=0; Exit; end;
  if (FPreviewJobId=S.JobId) and (FPreviewLayer=S.CurrentLayer) then Exit;
  Pixels:=S.Job.Pixels(S.CurrentLayer);
  W:=Min(96,S.Job.ResX); H:=Min(96,S.Job.ResY);
  FPreview.SetSize(W,H);
  for Y:=0 to H-1 do
    for X:=0 to W-1 do
    begin
      SX:=X*S.Job.ResX div W; SY:=Y*S.Job.ResY div H;
      Gray:=Pixels[SY*S.Job.ResX+SX];
      FPreview.Canvas.Pixels[X,Y]:=RGBToColor(Gray,Gray,Gray);
    end;
  FPreviewLayer:=S.CurrentLayer; FPreviewJobId:=S.JobId;
end;
procedure THalotSimForm.Tick(Sender:TObject);
var NowTick:QWord; S:THalotSimSession; IsNew:Boolean;
begin
  NowTick:=GetTickCount64;
  FServer.Poll; FServer.Session.Advance(Min(0.2,(NowTick-FLastTick)/1000)); FLastTick:=NowTick;
  if (not FServer.Active) and (FServer.LastError<>'') and (FStartError='') then
    FStartError:=FServer.LastError;
  S:=FServer.Session;
  IsNew:=(not FHasSnapshot) or (FLastActive<>FServer.Active) or (FLastState<>S.State) or
    (FLastFault<>S.Fault) or (FLastReceived<>S.Received) or (FLastExpected<>S.Expected) or
    (FLastLayer<>S.CurrentLayer) or (FLastJobId<>S.JobId) or
    (Abs(FLastElapsed-S.Elapsed)>1e-6) or (Abs(FLastLayerElapsed-S.LayerElapsed)>1e-6) or
    (Abs(FLastSpeed-S.Speed)>1e-6) or (FLastReason<>S.Reason) or (FLastStartError<>FStartError);
  if not IsNew then Exit;
  FLastActive:=FServer.Active; FLastState:=S.State; FLastFault:=S.Fault;
  FLastReceived:=S.Received; FLastExpected:=S.Expected; FLastLayer:=S.CurrentLayer;
  FLastJobId:=S.JobId; FLastElapsed:=S.Elapsed; FLastLayerElapsed:=S.LayerElapsed;
  FLastSpeed:=S.Speed; FLastReason:=S.Reason; FLastStartError:=FStartError;
  FHasSnapshot:=True;
  UpdateText; UpdatePreview; FPaint.Invalidate;
end;
procedure THalotSimForm.PaintScene(Sender:TObject);
var C:TCanvas; W,H,Half,TankTop,TankBottom,PlatformY,PartH,X1,X2,PreviewW:Integer; S:THalotSimSession; Lit:Boolean;
    L:THalotSimLayer; Progress,Travel:Double;
begin
  C:=FPaint.Canvas; W:=FPaint.ClientWidth; H:=FPaint.ClientHeight;
  C.Brush.Color:=clSuiteSurface; C.FillRect(Rect(0,0,W,H));
  if (W<100) or (H<80) then Exit;
  S:=FServer.Session; Half:=W div 2;
  C.Font.Color:=clSuiteText; C.Font.Style:=[fsBold]; C.Brush.Style:=bsClear;
  C.TextOut(16,8,SuiteTr('Cuba e plataforma'));
  C.TextOut(Half+16,8,SuiteTr('Camada'));
  C.Brush.Style:=bsSolid;
  TankTop:=H*3 div 4; TankBottom:=H-16; X1:=Half div 8; X2:=Half-X1;
  C.Pen.Color:=clSuiteBorder; C.Brush.Color:=RGBToColor(80,52,108);
  C.Rectangle(X1,TankTop,X2,TankBottom);
  C.Brush.Color:=RGBToColor(163,128,190); C.Rectangle(X1+4,TankTop+5,X2-4,TankBottom-4);
  Progress:=0; Travel:=0; Lit:=False;
  if (S.Job.Count>0) and (S.State in [hsReady,hsPrinting,hsPaused,hsFinished]) then
  begin
    if S.State=hsFinished then Progress:=1
    else if S.State in [hsPrinting,hsPaused] then Progress:=S.CurrentLayer/S.Job.Count;
    L:=S.Job.Layer(S.CurrentLayer);
    if S.State in [hsPrinting,hsPaused] then
    begin
      Lit:=S.LayerElapsed<L.Exposure;
      if not Lit and (L.Lift>0) then
      begin
        Travel:=EnsureRange((S.LayerElapsed-L.Exposure)/(60*L.Lift/L.LiftSpeed),0,1);
        if S.LayerElapsed>L.Exposure+60*L.Lift/L.LiftSpeed then
          Travel:=1-EnsureRange((S.LayerElapsed-L.Exposure-60*L.Lift/L.LiftSpeed)/(60*L.Lift/L.RetractSpeed),0,1);
      end;
    end;
  end;
  PartH:=Round(Progress*(TankTop-48)*0.7); PlatformY:=Max(26,TankTop-PartH-Round(Travel*22)-12);
  C.Pen.Color:=clSuiteText; C.Brush.Color:=clSuiteMuted;
  C.Rectangle(Half div 2-7,25,Half div 2+7,PlatformY);
  C.Brush.Color:=RGBToColor(128,148,164); C.Rectangle(X1+15,PlatformY,X2-15,PlatformY+10);
  if PartH>0 then begin
    C.Brush.Color:=RGBToColor(185,157,219); C.Rectangle(Half div 3,PlatformY+10,Half*2 div 3,PlatformY+10+PartH);
  end;
  if Lit then begin C.Brush.Color:=RGBToColor(218,160,255); C.Rectangle(X1+5,TankBottom-7,X2-5,TankBottom-3); end;
  if FPreviewLayer>=0 then
  begin
    PreviewW:=Min(Half-32,H-44);
    C.StretchDraw(Rect(Half+16,30,Half+16+PreviewW,30+PreviewW),FPreview);
  end;
end;
end.
