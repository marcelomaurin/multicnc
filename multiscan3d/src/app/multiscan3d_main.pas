unit multiscan3d_main;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Forms,Controls,Graphics,Dialogs,StdCtrls,ExtCtrls,Process,
  multisuite_controls,multisuite_icons,multisuite_i18n,airgbdscan,aikinect360,multiscan3d_job,multiscan3d_tape,multiscan3d_view;
type
  TMultiScanForm=class(TForm)
  private
    Header:TSuiteHeader; Home,Setup,Workspace:TPanel;
    Cameras,RangeChoice,DirectionChoice:TComboBox;
    Ed:array[0..7] of TEdit;
    Marker:TCheckBox;
    NewBtn,OpenBtn,DetectBtn,NextBtn,BackgroundBtn,StartBtn,RecalcBtn,CancelBtn,FolderBtn,MeshBtn,RGBBtn:TSuiteButton;
    Status,ProjectLabel,PreviewLabel,WizardTitle,WizardHelp,RangeLabel,CameraLabel:TLabel; DetailLabels:array[0..7] of TLabel;
    HandBox:TCheckBox; TapeBtn,JoinBtn,CadBtn:TSuiteButton; JoinFolder:string; View:TMeshView;
    Log:TMemo; Preview:TImage; Poll:TTimer; Worker,PreviewWorker:TProcess; PreviewFolder:string;
    CurrentFolder,Job,LastFrame:string;
    ShowingMesh,FStage1Confirmed:Boolean;
    Started,LastProgress:QWord; LastLogLen:Integer;
    procedure NewClick(Sender:TObject);
    procedure OpenClick(Sender:TObject);
    procedure DetectClick(Sender:TObject);
    procedure NextClick(Sender:TObject);
    procedure CameraChanged(Sender:TObject);
    procedure StopPreview;
    procedure StopJob;
    procedure StopProcess(var P:TProcess; const StopFile:string);
    procedure ShowCalibration;
    procedure BackgroundClick(Sender:TObject);
    procedure StartClick(Sender:TObject);
    procedure RecalcClick(Sender:TObject);
    procedure TapeClick(Sender:TObject);
    procedure JoinClick(Sender:TObject);
    procedure CadClick(Sender:TObject);
    procedure LangChanged(Sender:TObject);
    procedure ShowMeshView(Yes:Boolean);
    procedure FillRanges;
    procedure CancelClick(Sender:TObject);
    procedure FolderClick(Sender:TObject);
    procedure MeshClick(Sender:TObject);
    procedure RGBClick(Sender:TObject);
    procedure Tick(Sender:TObject);
    procedure CloseCheck(Sender:TObject; var CanClose:Boolean);
    procedure StartJob(const Command:string);
    procedure UpdateButtons;
    procedure UpdateWizard;
    procedure DrawPreview(const FileName:string);
    procedure DrawMesh(const FileName:string);
    procedure ReadLog;
    function LastErrorMessage:string;
    function HandTurnProject:Boolean;
    function Btn(AParent:TWinControl; const S:string; X,Y,W:Integer; AIcon:TSuiteIconKind; Handler:TNotifyEvent):TSuiteButton;
    function LabelAt(AParent:TWinControl; const S:string; X,Y,W:Integer):TLabel;
    function Settings:TScanSettings;
    function SelectedDeviceIndex:Integer;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure CaptureUI(const FileName:string);
    procedure OpenExisting(const Folder:string);
  end;
implementation
uses LCLIntf,Math,fpjson,jsonparser;
{$ifdef windows}
{ As capturas entram num grupo que o Windows encerra junto com esta janela, mesmo
  que ela feche por erro. Uma captura orfa deixaria o Kinect ocupado. }
type
  TJobLimits=record
    PerProcessTime,PerJobTime:Int64; LimitFlags:LongWord; MinSet,MaxSet:PtrUInt; ActiveLimit:LongWord; Affinity:PtrUInt; Priority,Scheduling:LongWord;
    IoCounters:array[0..5] of QWord; ProcessMemory,JobMemory,PeakProcess,PeakJob:PtrUInt;
  end;
function CreateJobObjectW(Security:Pointer; Name:PWideChar):THandle; stdcall; external 'kernel32.dll';
function SetInformationJobObject(Job:THandle; InfoClass:LongInt; Info:Pointer; Size:LongWord):LongBool; stdcall; external 'kernel32.dll';
function AssignProcessToJobObject(Job,Process:THandle):LongBool; stdcall; external 'kernel32.dll';
var GJob:THandle=0;
procedure BindToWindow(P:TProcess);
const KILL_ON_CLOSE=$2000; EXTENDED_LIMITS=9;
var L:TJobLimits;
begin
  if GJob=0 then begin
    GJob:=CreateJobObjectW(nil,nil); if GJob=0 then Exit;
    L:=Default(TJobLimits); L.LimitFlags:=KILL_ON_CLOSE; SetInformationJobObject(GJob,EXTENDED_LIMITS,@L,SizeOf(L));
  end;
  AssignProcessToJobObject(GJob,P.ProcessHandle);
end;
{$else}
procedure BindToWindow(P:TProcess); begin end;
{$endif}
function TMultiScanForm.Btn(AParent:TWinControl; const S:string; X,Y,W:Integer; AIcon:TSuiteIconKind; Handler:TNotifyEvent):TSuiteButton;
begin Result:=TSuiteButton.Create(Self); Result.Parent:=AParent; Result.SetBounds(X,Y,W,36);
  Result.Caption:=SuiteTr(S); Result.SetLook(sbsSoft,clSuitePrimary,AIcon); Result.OnClick:=Handler; end;
function TMultiScanForm.LabelAt(AParent:TWinControl; const S:string; X,Y,W:Integer):TLabel;
begin Result:=TLabel.Create(Self); Result.Parent:=AParent; Result.AutoSize:=False; Result.SetBounds(X,Y,W,22); Result.Caption:=SuiteTr(S); end;
constructor TMultiScanForm.Create(AOwner:TComponent);
const Fields:array[0..7] of string=('fx (px)','fy (px)','cx (px)','cy (px)','Eixo X (mm)','Eixo Y (mm)','Eixo Z (mm)','Voxel (mm)');
var I,X,Y:Integer; L:TLabel;
begin
  inherited CreateNew(AOwner);
  Caption:='MultiScan3D'; Position:=poScreenCenter; SetBounds(0,0,1100,820); Constraints.MinWidth:=990; Constraints.MinHeight:=790;
  Color:=clSuiteSurface;
  Header:=TSuiteHeader.Create(Self); Header.Parent:=Self; Header.Align:=alTop; Header.Height:=72;
  Header.Setup('MultiScan3D',SuiteTr('Digitalização 3D e engenharia reversa'),sikSearch);
  Header.OnLangChange:=@LangChanged;
  Home:=TPanel.Create(Self); Home.Parent:=Self; Home.Align:=alTop; Home.Height:=62; Home.BevelOuter:=bvNone; Home.Color:=clSuiteCard;
  NewBtn:=Btn(Home,'Novo Scan',16,12,150,sikNew,@NewClick); NewBtn.SetLook(sbsSolid,clSuitePrimary,sikNew);
  OpenBtn:=Btn(Home,'Abrir Scan',176,12,150,sikFolder,@OpenClick);
  FolderBtn:=Btn(Home,'Abrir pasta',336,12,138,sikFolder,@FolderClick);
  CancelBtn:=Btn(Home,'Cancelar',484,12,130,sikClose,@CancelClick);
  MeshBtn:=Btn(Home,'Malha 3D',624,12,115,sikSearch,@MeshClick);
  RGBBtn:=Btn(Home,'RGB-D',749,12,100,sikFile,@RGBClick);
  Status:=LabelAt(Home,'Pronto',862,20,220);
  Setup:=TPanel.Create(Self); Setup.Parent:=Self; Setup.Align:=alLeft; Setup.Width:=350;
  Setup.BevelOuter:=bvNone; Setup.Color:=clSuiteCard;
  WizardTitle:=LabelAt(Setup,'1 / 5 - Conectar Kinect',16,12,320); WizardTitle.Font.Style:=[fsBold]; WizardTitle.Font.Size:=13;
  CameraLabel:=LabelAt(Setup,'Câmera Kinect (360 / One)',16,44,320);
  Cameras:=TComboBox.Create(Self); Cameras.Parent:=Setup; Cameras.SetBounds(16,68,190,28); Cameras.Style:=csDropDownList; Cameras.OnChange:=@CameraChanged;
  DetectBtn:=Btn(Setup,'Detectar',214,64,118,sikSearch,@DetectClick);
  WizardHelp:=LabelAt(Setup,'Selecione o Kinect para iniciar o vídeo.',16,110,316); WizardHelp.Height:=140; WizardHelp.WordWrap:=True; WizardHelp.Font.Size:=11;
  for I:=0 to 7 do begin X:=16+(I mod 2)*164; Y:=270+(I div 2)*54; DetailLabels[I]:=LabelAt(Setup,Fields[I],X,Y,154);
    Ed[I]:=TEdit.Create(Self); Ed[I].Parent:=Setup; Ed[I].SetBounds(X,Y+22,154,28); Ed[I].ReadOnly:=True; Ed[I].Text:=SuiteTr('Automático'); end;

  RangeLabel:=LabelAt(Setup,'Limite de distância permitido',16,260,320);
  RangeChoice:=TComboBox.Create(Self); RangeChoice.Parent:=Setup; RangeChoice.SetBounds(16,284,316,28);
  RangeChoice.Style:=csDropDownList; FillRanges;

  DirectionChoice:=TComboBox.Create(Self); DirectionChoice.Parent:=Setup; DirectionChoice.SetBounds(16,494,316,28);
  DirectionChoice.Style:=csDropDownList; DirectionChoice.Items.Add(SuiteTr('Horário')); DirectionChoice.Items.Add(SuiteTr('Anti-horário')); DirectionChoice.Items.Insert(0,SuiteTr('Automático')); DirectionChoice.ItemIndex:=0; DirectionChoice.Enabled:=False;
  Marker:=TCheckBox.Create(Self); Marker.Parent:=Setup; Marker.SetBounds(16,475,320,26);
  Marker.Caption:='';
  Marker.Enabled:=False; Marker.Visible:=False;
  NextBtn:=Btn(Setup,'Próximo',16,260,316,sikArrowRight,@NextClick);
  NextBtn.SetLook(sbsSolid,clSuitePrimary,sikArrowRight);
  BackgroundBtn:=Btn(Setup,'Continuar: capturar fundo',16,350,316,sikSearch,@BackgroundClick);
  StartBtn:=Btn(Setup,'Iniciar digitalização',16,350,316,sikArrowRight,@StartClick);
  StartBtn.SetLook(sbsSolid,clSuitePrimary,sikArrowRight);
  RecalcBtn:=Btn(Setup,'Recalcular scan gravado',16,532,316,sikArrowRight,@RecalcClick);
  HandBox:=TCheckBox.Create(Self); HandBox.Parent:=Setup; HandBox.SetBounds(16,398,320,26); HandBox.Caption:=SuiteTr('Girar a mesa à mão, parando');
  TapeBtn:=Btn(Setup,'Fita da mesa (PDF)',16,432,316,sikFile,@TapeClick);
  JoinBtn:=Btn(Setup,'Juntar com outra posição',16,574,316,sikNew,@JoinClick);
  CadBtn:=Btn(Setup,'Abrir no MultiCAD',16,616,316,sikExport,@CadClick);
  Workspace:=TPanel.Create(Self); Workspace.Parent:=Self; Workspace.Align:=alClient; Workspace.BevelOuter:=bvNone;
  ProjectLabel:=TLabel.Create(Self); ProjectLabel.Parent:=Workspace; ProjectLabel.Align:=alTop; ProjectLabel.Height:=28; ProjectLabel.AutoSize:=False; ProjectLabel.Caption:=SuiteTr('Nenhum scan aberto');
  PreviewLabel:=TLabel.Create(Self); PreviewLabel.Parent:=Workspace; PreviewLabel.Align:=alTop; PreviewLabel.Height:=26; PreviewLabel.AutoSize:=False; PreviewLabel.Caption:=SuiteTr('Aguardando imagem do Kinect');
  Log:=TMemo.Create(Self); Log.Parent:=Workspace; Log.Align:=alBottom; Log.Height:=104; Log.ScrollBars:=ssBoth; Log.ReadOnly:=True; Log.WordWrap:=True;
  Preview:=TImage.Create(Self); Preview.Parent:=Workspace; Preview.Align:=alClient; Preview.Stretch:=True; Preview.Proportional:=True; Preview.Center:=True;
  View:=TMeshView.Create(Self); View.Parent:=Workspace; View.Align:=alClient; View.Color:=clSuiteCard; View.Visible:=False;
  Poll:=TTimer.Create(Self); Poll.Enabled:=False; Poll.Interval:=150; Poll.OnTimer:=@Tick;
  DisableAlign; Header.Top:=0; Home.Top:=Header.Height; EnableAlign;
  Workspace.DisableAlign; ProjectLabel.Top:=0; PreviewLabel.Top:=ProjectLabel.Height; Workspace.EnableAlign;
  OnCloseQuery:=@CloseCheck; Setup.Visible:=False; UpdateButtons;
  Log.Text:=SuiteTr('Novo Scan: selecione o Kinect e capture o fundo sem a peça.');
end;
destructor TMultiScanForm.Destroy;
begin
  if Poll<>nil then Poll.Enabled:=False;
  { nada pode sair daqui: a janela ja esta sendo destruida, e o grupo de processos encerra o que sobrar }
  try StopPreview; except end;
  try StopJob; except end;
  inherited Destroy;
end;
{ traduz a parte fixa do erro; o detalhe entre parenteses fica como veio }
function TranslateError(const S:string):string;
var P:Integer;
begin
  Result:=SuiteTr(S); if Result<>S then Exit; P:=Pos(' (',S); if P=0 then P:=Pos('; ',S); if P=0 then P:=Pos(': ',S);
  if P>1 then Result:=SuiteTr(Copy(S,1,P-1))+Copy(S,P,MaxInt);
end;
{ so a faixa que o sensor le: o Kinect One comeca em 500 mm; o 360, em 800 }
procedure TMultiScanForm.FillRanges;
  procedure Add(Lo,Hi:Integer);
  begin RangeChoice.Items.AddObject(Format('%d - %d mm',[Lo,Hi]),TObject(PtrInt(Lo*10000+Hi))); end;
begin
  RangeChoice.Items.Clear; Add(800,1000); Add(800,1200);
  if SelectedDeviceIndex=KINECT_ONE_INDEX then Add(500,800);
  RangeChoice.ItemIndex:=0;
end;
procedure TMultiScanForm.UpdateButtons;
var Busy:Boolean;
begin Busy:=Worker<>nil; NewBtn.Enabled:=not Busy; OpenBtn.Enabled:=not Busy; DetectBtn.Enabled:=not Busy and (CurrentFolder='');
  NextBtn.Enabled:=not Busy and Setup.Visible and (CurrentFolder='') and (Cameras.ItemIndex>=0);
  BackgroundBtn.Enabled:=not Busy and Setup.Visible and (CurrentFolder='') and (Cameras.ItemIndex>=0);
  StartBtn.Enabled:=not Busy and Setup.Visible and (CurrentFolder<>'') and
    FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd') and not DirectoryExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas');
  CancelBtn.Enabled:=Busy; FolderBtn.Enabled:=CurrentFolder<>'';
  MeshBtn.Enabled:=(CurrentFolder<>'') and not Busy and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'resultado.json');
  RGBBtn.Enabled:=(CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd');
  Cameras.Enabled:=not Busy and (CurrentFolder=''); RangeChoice.Enabled:=Cameras.Enabled; DirectionChoice.Enabled:=False; Marker.Enabled:=False; UpdateWizard;
end;
procedure TMultiScanForm.UpdateWizard;
var Stage,I:Integer; Finished:Boolean;
begin
  Finished:=(CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'resultado.json');
  if Finished then Stage:=5
  else if Worker<>nil then begin if Job='--background' then Stage:=2 else Stage:=4; end
  else if (CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd') then begin
    if DirectoryExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas') then Stage:=4 else Stage:=3;
  end else if (CurrentFolder<>'') or FStage1Confirmed or ((PreviewWorker<>nil) and (LastFrame<>'')) then Stage:=2 else Stage:=1;
  CameraLabel.Visible:=Stage<=2; Cameras.Visible:=Stage<=2; DetectBtn.Visible:=Stage<=2;
  NextBtn.Visible:=(Stage=1) and (Worker=nil) and (CurrentFolder='');
  RangeLabel.Visible:=(Stage=2) and (Worker=nil); RangeChoice.Visible:=RangeLabel.Visible;
  HandBox.Visible:=RangeLabel.Visible and (CurrentFolder=''); TapeBtn.Visible:=RangeLabel.Visible; CadBtn.Visible:=Finished and (Worker=nil) and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'modelo.mcad'); JoinBtn.Visible:=Finished and (Worker=nil) and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas'+PathDelim+'frame-0000.rgbd');
  BackgroundBtn.Visible:=(Stage=2) and (Worker=nil) and (CurrentFolder='');
  StartBtn.Visible:=(Stage=3); RecalcBtn.Visible:=(Worker=nil) and (CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas'+PathDelim+'frame-0000.rgbd'); DirectionChoice.Visible:=Finished;
  for I:=0 to 7 do begin DetailLabels[I].Visible:=Finished; Ed[I].Visible:=Finished; end;
  case Stage of
    1:begin WizardTitle.Caption:=SuiteTr('1 / 5 - Conectar Kinect'); WizardHelp.Caption:=SuiteTr('Conecte o Kinect, clique em Detectar e selecione o sensor. Aguarde a imagem ao vivo.'); end;
    2:begin WizardTitle.Caption:=SuiteTr('2 / 5 - Preparar a cena');
      if Worker<>nil then WizardHelp.Caption:=SuiteTr('Capturando o fundo vazio. Mantenha a câmera e a plataforma imóveis.')
      else if CurrentFolder<>'' then begin
        if LastErrorMessage<>'' then WizardHelp.Caption:=SuiteTr('Falha ao capturar o fundo: ')+LastErrorMessage
        else WizardHelp.Caption:=SuiteTr('A captura do fundo falhou. Use Novo Scan para tentar novamente.');
      end
      else WizardHelp.Caption:=SuiteTr('Posicione a câmera nivelada, com a mesa vazia no lugar, e não mexa mais nela. Com a fita de marcadores em volta da mesa, o scan aceita qualquer peça e qualquer velocidade. Depois capture o fundo.'); end;
    3:begin WizardTitle.Caption:=SuiteTr('3 / 5 - Posicionar a peça');
      if HandTurnProject then WizardHelp.Caption:=SuiteTr('Coloque a peça na mesa. Depois de iniciar, gire a mesa de 10 a 15 graus por vez, pare e tire a mão. O registro avisa quando cada posição foi gravada.')
      else WizardHelp.Caption:=SuiteTr('Coloque a peça na mesa, confira a máscara verde na imagem e inicie o giro. Sem a fita na mesa, o giro precisa ser constante e a peça não pode ser igual de todos os lados. Ao continuar, aguarde 5 segundos.'); end;
    4:begin WizardTitle.Caption:=SuiteTr('4 / 5 - Digitalizar');
      if Worker<>nil then WizardHelp.Caption:=SuiteTr('Acompanhe o registro e a máscara na imagem. O scan termina sozinho quando a volta se completa e o modelo é reconstruído.')
      else if LastErrorMessage<>'' then WizardHelp.Caption:=SuiteTr('Falha na digitalização: ')+LastErrorMessage
      else WizardHelp.Caption:=SuiteTr('Digitalização interrompida ou sem confiança suficiente. Confira o registro e inicie um novo scan.'); end;
    5:begin WizardTitle.Caption:=SuiteTr('5 / 5 - Conferir resultado'); WizardHelp.Caption:=SuiteTr('Arraste o modelo para girar e use a roda do mouse para aproximar. Os valores são estimados. Abrir pasta mostra os arquivos STL, OBJ e texturas.'); end;
  end;
end;
procedure TMultiScanForm.NewClick(Sender:TObject);
var I:Integer;
begin if Worker<>nil then Exit; StopPreview; FStage1Confirmed:=False; CurrentFolder:=''; LastFrame:=''; ShowMeshView(False); Setup.Visible:=True;
  for I:=0 to 7 do Ed[I].Text:=SuiteTr('Automático');
  ProjectLabel.Caption:=SuiteTr('Novo Scan - configuração'); Status.Caption:=SuiteTr('Selecione a câmera'); Preview.Picture.Clear;
  Log.Text:=SuiteTr('Selecione a câmera para ver o vídeo. Os parâmetros são calculados durante o scan.'); UpdateButtons; if Cameras.ItemIndex>=0 then CameraChanged(nil);
end;
procedure TMultiScanForm.OpenClick(Sender:TObject);
var D:string; S:TScanSettings;
begin D:=GetCurrentDir;
  if not SelectDirectory(SuiteTr('Pasta de scan existente'),D,D) then Exit;
  OpenExisting(D);
end;
procedure TMultiScanForm.OpenExisting(const Folder:string);
var S:TScanSettings;
begin
  try
    S:=LoadSettings(Folder); StopPreview; FStage1Confirmed:=False; CurrentFolder:=Folder; LastFrame:=''; ShowMeshView(False); Setup.Visible:=True; ProjectLabel.Caption:=Folder; ShowCalibration;
    Status.Caption:=SuiteTr('Scan aberto'); ReadLog; Tick(nil); UpdateButtons;
    if FileExists(IncludeTrailingPathDelimiter(Folder)+'resultado.json') then MeshClick(nil);
  except on E:Exception do ShowMessage(E.Message); end;
end;
procedure TMultiScanForm.DetectClick(Sender:TObject);
var N,I:Integer;
begin StopPreview; FStage1Confirmed:=False; RangeChoice.ItemIndex:=-1; Cameras.Clear;
  try
    N:=0;
    for I:=1 to 3 do begin
      try N:=TAIKinect360.ListDevices(Cameras.Items);
      except on E:Exception do begin Log.Lines.Add(Format('Kinect: tentativa %d: %s',[I,E.Message])); if I=3 then raise; end; end;
      if N>0 then Break;
      if I<3 then Sleep(350);
    end;
    if N>0 then begin Cameras.ItemIndex:=0; Status.Caption:=SuiteTr('Câmera detectada'); CameraChanged(nil); end
    else Status.Caption:=SuiteTr('Nenhum Kinect conectado');
  except on E:Exception do begin Status.Caption:=SuiteTr('Câmera indisponível'); Log.Lines.Add(E.Message); end; end;
  UpdateButtons;
end;
procedure TMultiScanForm.NextClick(Sender:TObject);
begin
  if (Worker<>nil) or (Cameras.ItemIndex<0) then Exit;
  FStage1Confirmed:=True;
  if PreviewWorker=nil then CameraChanged(nil);
  UpdateButtons;
end;
procedure TMultiScanForm.StopProcess(var P:TProcess; const StopFile:string);
var F:TFileStream; T:QWord;
begin
  if P=nil then Exit;
  Screen.Cursor:=crHourGlass;
  try
  if P.Running and (StopFile<>'') then begin
    try F:=TFileStream.Create(StopFile,fmCreate); F.Free;
    except on E:Exception do Log.Lines.Add('Kinect: '+E.Message); end;
    T:=GetTickCount64;
    while P.Running and (GetTickCount64-T<8000) do Sleep(20);
  end;
  if P.Running then begin
    Log.Lines.Add('Kinect: encerramento gracioso excedeu o prazo; encerrando processo.');
    P.Terminate(1);
    T:=GetTickCount64;
    while P.Running and (GetTickCount64-T<3000) do Sleep(20);
  end;
  if P.Running then raise Exception.Create('Processo de captura ainda ativo; reconexão bloqueada.');
  FreeAndNil(P);
  finally Screen.Cursor:=crDefault; end;
end;
procedure TMultiScanForm.StopJob;
var StopFile:string;
begin
  if Worker=nil then Exit;
  StopFile:='';
  if (Job='--background') or (Job='--scan') then
    StopFile:=IncludeTrailingPathDelimiter(CurrentFolder)+'stop.request';
  StopProcess(Worker,StopFile);
  if StopFile<>'' then DeleteFile(StopFile);
end;
procedure TMultiScanForm.StopPreview;
var R:TSearchRec;
begin
  if PreviewWorker<>nil then begin
    if (not PreviewWorker.Running) and FileExists(IncludeTrailingPathDelimiter(PreviewFolder)+'scan.log') then
      Log.Lines.LoadFromFile(IncludeTrailingPathDelimiter(PreviewFolder)+'scan.log');
    StopProcess(PreviewWorker,IncludeTrailingPathDelimiter(PreviewFolder)+'stop');
  end;
  if PreviewFolder<>'' then begin
    if FindFirst(IncludeTrailingPathDelimiter(PreviewFolder)+'*',faAnyFile,R)=0 then
      begin try repeat if (R.Attr and faDirectory)=0 then DeleteFile(IncludeTrailingPathDelimiter(PreviewFolder)+R.Name); until FindNext(R)<>0; finally FindClose(R); end; end;
    RemoveDir(PreviewFolder); PreviewFolder:='';
  end;
end;
procedure TMultiScanForm.CameraChanged(Sender:TObject);
var G:TGUID;
begin
  if (CurrentFolder='') and (Sender<>nil) or (RangeChoice.ItemIndex<0) then FillRanges;
  StopPreview; if (Worker<>nil) or (Cameras.ItemIndex<0) then Exit;
  CreateGUID(G); PreviewFolder:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-preview-'+GUIDToString(G);
  if not CreateDir(PreviewFolder) then begin Status.Caption:=SuiteTr('Falha na pasta de prévia'); Exit; end;
  LastFrame:=''; Preview.Picture.Clear; PreviewWorker:=TProcess.Create(nil);
  try PreviewWorker.Executable:=ParamStr(0); PreviewWorker.Parameters.Add('--preview');
    PreviewWorker.Parameters.Add(PreviewFolder); PreviewWorker.Parameters.Add(IntToStr(SelectedDeviceIndex)); if CurrentFolder<>'' then PreviewWorker.Parameters.Add(CurrentFolder);
    PreviewWorker.Execute; BindToWindow(PreviewWorker); Poll.Enabled:=True; Status.Caption:=SuiteTr('Vídeo Kinect ao vivo');
  except on E:Exception do begin StopPreview; Log.Lines.Add(E.Message); end; end;
end;
procedure TMultiScanForm.ShowCalibration;
var J:TJSONData; L:TStringList; O:TJSONObject; I:Integer;
const Names:array[0..7] of string=('fx','fy','cx','cy','axis_x_mm','axis_y_mm','axis_z_mm','voxel_mm');
begin
  if not FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'calibracao.json') then Exit;
  L:=TStringList.Create; J:=nil;
  try L.LoadFromFile(IncludeTrailingPathDelimiter(CurrentFolder)+'calibracao.json'); J:=GetJSON(L.Text);
    if not (J is TJSONObject) then Exit; O:=TJSONObject(J);
    for I:=0 to 7 do Ed[I].Text:=FormatFloat('0.00',O.Get(Names[I],0.0));
    if O.Get('direction',0)=-1 then DirectionChoice.ItemIndex:=1 else DirectionChoice.ItemIndex:=2;
  finally L.Free; J.Free; end;
end;
function TMultiScanForm.SelectedDeviceIndex:Integer;
begin
  if (Cameras.ItemIndex<0) or (Cameras.ItemIndex>=Cameras.Items.Count) then Exit(-1);
  Result:=PtrInt(Cameras.Items.Objects[Cameras.ItemIndex]);
end;
function TMultiScanForm.Settings:TScanSettings;
var I:PtrInt;
begin
  Result:=Default(TScanSettings); Result.Automatic:=True; Result.DeviceIndex:=SelectedDeviceIndex;
  if RangeChoice.ItemIndex<0 then raise Exception.Create(SuiteTr('Escolha a faixa de distância'));
  I:=PtrInt(RangeChoice.Items.Objects[RangeChoice.ItemIndex]); Result.Cal.MinMM:=I div 10000; Result.Cal.MaxMM:=I mod 10000;
  Result.Cal.DeltaMM:=20; Result.HandTurn:=HandBox.Checked;
end;
procedure TMultiScanForm.BackgroundClick(Sender:TObject);
var BaseFolder,ProjectName,D:string; S:TScanSettings; I:Integer;
begin
  try S:=Settings;
    BaseFolder:=GetCurrentDir; if not SelectDirectory(SuiteTr('Pasta onde criar o projeto'),BaseFolder,BaseFolder) then Exit;
    ProjectName:='Scan-'+FormatDateTime('yyyymmdd-hhnnss',Now);
    if not InputQuery(SuiteTr('Novo Scan'),SuiteTr('Nome do projeto'),ProjectName) then Exit;
    if (Trim(ProjectName)='') or (ProjectName='.') or (ProjectName='..') or (ExtractFileName(ProjectName)<>ProjectName) or (Pos(':',ProjectName)>0) or (Pos('/',ProjectName)>0) or (Pos('\',ProjectName)>0) then raise Exception.Create('Nome inválido');
    D:=IncludeTrailingPathDelimiter(BaseFolder)+ProjectName;
    if MessageDlg(SuiteTr('Retire a peça. Mantenha o Kinect e o fundo fixos. Capturar agora?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
    StopPreview; SaveSettings(D,S); CurrentFolder:=D; ProjectLabel.Caption:=D; LastFrame:='';
    for I:=0 to 7 do Ed[I].Enabled:=False;
    StartJob('--background');
  except on E:Exception do ShowMessage(E.Message); end;
  UpdateButtons;
end;
procedure TMultiScanForm.StartClick(Sender:TObject);
begin
  if MessageDlg(SuiteTr('Coloque a peça na mesa. A captura começa em 5 segundos. Iniciar?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
  StopPreview; StartJob('--scan');
end;
procedure TMultiScanForm.RecalcClick(Sender:TObject);
begin StopPreview; ShowMeshView(False); StartJob('--recalc'); end;
procedure TMultiScanForm.StartJob(const Command:string);
begin if Worker<>nil then Exit;
  StopPreview;
  if (Command='--background') or (Command='--scan') then
    if FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'stop.request') and
       not DeleteFile(IncludeTrailingPathDelimiter(CurrentFolder)+'stop.request') then
      raise Exception.Create('Não foi possível remover a solicitação de parada anterior.');
  Worker:=TProcess.Create(nil); Job:=Command;
  try Worker.Executable:=ParamStr(0); Worker.Parameters.Add(Command); Worker.Parameters.Add(CurrentFolder); Worker.Execute; BindToWindow(Worker);
    Started:=GetTickCount64; LastProgress:=Started; LastLogLen:=0; Status.Caption:=SuiteTr('Processando'); Poll.Enabled:=True;
  except on E:Exception do begin FreeAndNil(Worker); ShowMessage(E.Message); end; end;
  UpdateButtons;
end;
procedure TMultiScanForm.CancelClick(Sender:TObject);
begin
  if (Worker<>nil) and Worker.Running and (MessageDlg(SuiteTr('Cancelar captura ou processamento?'),mtConfirmation,[mbYes,mbNo],0)=mrYes) then
  begin
    StopJob;
    Poll.Enabled:=False;
    Status.Caption:=SuiteTr('Cancelado');
    Log.Lines.Add(SuiteTr('Processo cancelado pelo usuário.'));
    UpdateButtons;
  end;
end;
procedure TMultiScanForm.FolderClick(Sender:TObject);
begin if CurrentFolder<>'' then OpenDocument(CurrentFolder); end;
procedure TMultiScanForm.MeshClick(Sender:TObject);
begin
  try DrawMesh(IncludeTrailingPathDelimiter(CurrentFolder)+'modelo.ply'); ShowMeshView(True);
  except on E:Exception do ShowMessage(E.Message); end;
end;
procedure TMultiScanForm.RGBClick(Sender:TObject);
begin ShowMeshView(False); LastFrame:=''; Tick(nil); end;
procedure TMultiScanForm.DrawMesh(const FileName:string);
var D:TPoint3f;
begin
  if not FileExists(FileName) then raise Exception.Create(SuiteTr('Modelo não gerado'));
  Screen.Cursor:=crHourGlass; try View.LoadPLY(FileName); finally Screen.Cursor:=crDefault; end; D:=View.SizeMM;
  PreviewLabel.Caption:=Format(SuiteTr('Modelo estimado | %d triângulos | %.0f x %.0f x %.0f mm'),[View.Triangles,D.X,D.Y,D.Z]);
end;
procedure TMultiScanForm.CaptureUI(const FileName:string);
var B:TBitmap;
begin
  if ParamStr(3)<>'' then OpenExisting(ParamStr(3)) else NewClick(nil); if ParamStr(4)='2' then begin FStage1Confirmed:=True; UpdateButtons; end; Show; Application.ProcessMessages;
  B:=GetFormImage; try B.SaveToFile(FileName); finally B.Free; end;
end;
procedure TMultiScanForm.ReadLog;
var FN:string; L:TStringList; F:TFileStream;
begin FN:=IncludeTrailingPathDelimiter(CurrentFolder)+'scan.log'; if not FileExists(FN) then Exit;
  L:=TStringList.Create;
  try
    try F:=TFileStream.Create(FN,fmOpenRead or fmShareDenyNone); try L.LoadFromStream(F); finally F.Free; end; Log.Lines.Assign(L); Log.SelStart:=Length(Log.Text);
    except end;
  finally L.Free; end;
end;
function TMultiScanForm.HandTurnProject:Boolean;
begin Result:=False; if CurrentFolder<>'' then try Result:=LoadSettings(CurrentFolder).HandTurn; except end; end;
procedure TMultiScanForm.LangChanged(Sender:TObject);
begin UpdateButtons; end;
procedure TMultiScanForm.ShowMeshView(Yes:Boolean);
begin ShowingMesh:=Yes; View.Visible:=Yes; Preview.Visible:=not Yes; end;
procedure TMultiScanForm.TapeClick(Sender:TObject);
var D:string; V:Double; S:TSaveDialog;
begin
  D:='250'; if not InputQuery(SuiteTr('Fita da mesa (PDF)'),SuiteTr('Diâmetro da mesa giratória, em mm'),D) then Exit;
  S:=TSaveDialog.Create(Self);
  try
    try
      if not TryStrToFloat(StringReplace(Trim(D),',',DefaultFormatSettings.DecimalSeparator,[]),V) then raise Exception.Create(SuiteTr('Informe o diâmetro em mm, de 100 a 800'));
      if (V<100) or (V>800) then raise Exception.Create(SuiteTr('Informe o diâmetro em mm, de 100 a 800'));
      S.Filter:='PDF|*.pdf'; S.DefaultExt:='pdf'; S.Options:=S.Options+[ofOverwritePrompt]; S.FileName:=Format('fita-mesa-%.0f-mm.pdf',[V]); if not S.Execute then Exit;
      SaveTapePDF(S.FileName,V); OpenDocument(S.FileName);
    except on E:Exception do ShowMessage(E.Message); end;
  finally S.Free; end;
end;
{ abre o modelo.mcad, que importa a versao leve da malha }
procedure TMultiScanForm.CadClick(Sender:TObject);
var P:TProcess; Exe:string;
begin
  Exe:=ExtractFilePath(ParamStr(0))+'multicad'+ExtractFileExt(ParamStr(0));
  if not FileExists(Exe) then begin ShowMessage(SuiteTr('MultiCAD não encontrado na pasta do programa')); Exit; end;
  P:=TProcess.Create(nil); try P.Executable:=Exe; P.Parameters.Add('--file'); P.Parameters.Add(IncludeTrailingPathDelimiter(CurrentFolder)+'modelo.mcad'); try P.Execute; except on E:Exception do ShowMessage(E.Message); end; finally P.Free; end;
end;
{ a outra digitalizacao e da mesma peca, virada; o resultado vai para uma pasta nova }
procedure TMultiScanForm.JoinClick(Sender:TObject);
var D:string;
begin
  if (Worker<>nil) or (CurrentFolder='') then Exit;
  D:=ExtractFileDir(ExcludeTrailingPathDelimiter(CurrentFolder)); if not SelectDirectory(SuiteTr('Scan da mesma peça em outra posição'),D,D) then Exit;
  if SameFileName(ExcludeTrailingPathDelimiter(D),ExcludeTrailingPathDelimiter(CurrentFolder)) then begin ShowMessage(SuiteTr('Escolha outro scan')); Exit; end;
  try LoadSettings(D); except on E:Exception do begin ShowMessage(E.Message); Exit; end; end;
  JoinFolder:=ExcludeTrailingPathDelimiter(CurrentFolder)+'-junto-'+FormatDateTime('yyyymmdd-hhnnss',Now);
  StopPreview; ShowMeshView(False); Worker:=TProcess.Create(nil); Job:='--join';
  try Worker.Executable:=ParamStr(0); Worker.Parameters.Add('--join'); Worker.Parameters.Add(CurrentFolder); Worker.Parameters.Add(D); Worker.Parameters.Add(JoinFolder); Worker.Execute;
    CurrentFolder:=JoinFolder; ProjectLabel.Caption:=JoinFolder; Started:=GetTickCount64; LastProgress:=Started; LastLogLen:=0; Status.Caption:=SuiteTr('Processando'); Poll.Enabled:=True;
  except on E:Exception do begin FreeAndNil(Worker); ShowMessage(E.Message); end; end;
  UpdateButtons;
end;
function TMultiScanForm.LastErrorMessage:string;
{ le do arquivo: na tela as linhas longas aparecem quebradas }
var I,P:Integer; L:TStringList; F:TFileStream; FN:string;
begin
  Result:=''; FN:=IncludeTrailingPathDelimiter(CurrentFolder)+'scan.log'; if (CurrentFolder='') or not FileExists(FN) then Exit;
  L:=TStringList.Create;
  try
    try F:=TFileStream.Create(FN,fmOpenRead or fmShareDenyNone); try L.LoadFromStream(F); finally F.Free; end; except Exit; end;
    for I:=L.Count-1 downto 0 do begin P:=Pos('ERRO:',L[I]); if P>0 then Exit(TranslateError(Trim(Copy(L[I],P+5,MaxInt)))); end;
  finally L.Free; end;
end;
procedure TMultiScanForm.DrawPreview(const FileName:string);
var F:TScanFrame; B:TBitmap; X,Y,I,W,H,N,Lo,Hi:Integer; C:TRGB; Sum:Int64; HasMask:Boolean; Overlay:string;
begin F:=TScanFrame.LoadRaw(FileName); B:=TBitmap.Create;
  try
    W:=F.Width div 3; H:=F.Height div 3; B.SetSize(W,H); N:=0; Sum:=0; Lo:=F.Width; Hi:=0;
    for I:=0 to High(F.Mask) do if F.Mask[I]<>0 then begin Inc(N); Sum:=Sum+F.Depth[I]; Lo:=Min(Lo,I mod F.Width); Hi:=Max(Hi,I mod F.Width); end;
    HasMask:=N>0;
    for Y:=0 to H-1 do for X:=0 to W-1 do begin I:=(Y*3)*F.Width+X*3; C:=F.Color[I];
      if HasMask then begin if F.Mask[I]<>0 then B.Canvas.Pixels[X,Y]:=RGBToColor(C.R div 2,128+C.G div 2,C.B div 2) else B.Canvas.Pixels[X,Y]:=RGBToColor(C.R div 2,C.G div 2,C.B div 2); end else B.Canvas.Pixels[X,Y]:=RGBToColor(C.R,C.G,C.B);
    end;
    if HasMask then begin B.Canvas.Pen.Color:=clAqua; B.Canvas.Line((Lo+(Hi-Lo) div 3) div 3,0,(Lo+(Hi-Lo) div 3) div 3,H);
      B.Canvas.Line((Lo+2*(Hi-Lo) div 3) div 3,0,(Lo+2*(Hi-Lo) div 3) div 3,H);
      PreviewLabel.Caption:=Format(SuiteTr('Vídeo RGB | máscara verde / perfis | %.1f mm'),[Sum/N]);
    end else begin I:=(F.Height div 2)*F.Width+F.Width div 2; if F.Depth[I]=0 then PreviewLabel.Caption:=SuiteTr('Vídeo RGB-D | profundidade central indisponível') else PreviewLabel.Caption:=Format(SuiteTr('Vídeo RGB-D | profundidade central: %d mm'),[F.Depth[I]]); end;
    Overlay:='';
    if HasMask then Overlay:=Format(SuiteTr('%.0f mm  |  %d pontos'),[Sum/N,N])
    else if F.Depth[I]>0 then Overlay:=Format(SuiteTr('Centro: %d mm'),[F.Depth[I]]);
    if Pos('contagem-',ExtractFileName(FileName))=1 then Overlay:=SuiteTr('Preparando scan - ')+Overlay;
    if Overlay<>'' then begin B.Canvas.Font.Color:=clWhite; B.Canvas.Font.Size:=8; B.Canvas.Brush.Color:=clBlack;
      B.Canvas.FillRect(Rect(0,0,W,15)); B.Canvas.TextOut(3,1,Overlay); end;
    Preview.Picture.Bitmap.Assign(B);
  finally B.Free; F.Free; end;
end;
procedure TMultiScanForm.Tick(Sender:TObject);
var SR:TSearchRec; D,FN,Latest:string; Code:Integer;
begin
  if PreviewWorker<>nil then begin
    D:=IncludeTrailingPathDelimiter(PreviewFolder); Latest:='';
    if FindFirst(D+'live-*.rgbd',faAnyFile,SR)=0 then begin try repeat if SR.Name>Latest then Latest:=SR.Name; until FindNext(SR)<>0; finally FindClose(SR); end; end;
    if Latest<>'' then begin FN:=D+Latest; if FN<>LastFrame then try DrawPreview(FN); LastFrame:=FN; UpdateButtons; except end; end;
    if not PreviewWorker.Running then begin if FileExists(D+'scan.log') then Log.Lines.LoadFromFile(D+'scan.log'); StopPreview; Status.Caption:=SuiteTr('Vídeo indisponível'); Poll.Enabled:=False; UpdateButtons; end;
    Exit;
  end;
  if CurrentFolder='' then Exit;
  ReadLog; D:=IncludeTrailingPathDelimiter(CurrentFolder)+'capturas'+PathDelim; Latest:='';
  if FindFirst(D+'*.rgbd',faAnyFile,SR)=0 then begin try repeat if (SR.Attr and faDirectory=0) and (SR.Name>Latest) then Latest:=SR.Name; until FindNext(SR)<>0; finally FindClose(SR); end; end;
    if Latest<>'' then FN:=D+Latest else begin
    D:=IncludeTrailingPathDelimiter(CurrentFolder);
    if FindFirst(D+'contagem-*.rgbd',faAnyFile,SR)=0 then begin try repeat if SR.Name>Latest then Latest:=SR.Name; until FindNext(SR)<>0; finally FindClose(SR); end; end;
    if Latest<>'' then FN:=D+Latest else FN:=D+'fundo.rgbd';
  end;
  if not ShowingMesh and (FN<>LastFrame) and FileExists(FN) then try DrawPreview(FN); LastFrame:=FN; except end;
  if Worker<>nil then begin
    if Length(Log.Text)<>LastLogLen then begin LastLogLen:=Length(Log.Text); LastProgress:=GetTickCount64; end;
    if Worker.Running and (Job='--background') and (GetTickCount64-Started>60000) then
    begin
      try JobLog(CurrentFolder,'ERRO: '+SuiteTr('Tempo limite da câmera (60 s)')); except end;
      StopJob; Poll.Enabled:=False; Status.Caption:=SuiteTr('Falha ou cancelamento'); ReadLog; UpdateButtons; Exit;
    end
    else if Worker.Running and (Job<>'--background') and ((GetTickCount64-LastProgress>90000) or (GetTickCount64-Started>1200000)) then
    begin
      try JobLog(CurrentFolder,'ERRO: '+SuiteTr('Tempo limite atingido sem progresso; processo encerrado.')); except end;
      StopJob; Poll.Enabled:=False; Status.Caption:=SuiteTr('Falha ou cancelamento'); ReadLog; UpdateButtons; Exit;
    end;
    if not Worker.Running then begin ShowCalibration; Code:=Worker.ExitStatus; FreeAndNil(Worker); Poll.Enabled:=False; ReadLog;
      if Code=0 then begin if Job='--background' then begin Status.Caption:=SuiteTr('Fundo pronto: coloque a peça'); CameraChanged(nil); end else begin Status.Caption:=SuiteTr('Scan concluído (estimativa)'); MeshClick(nil); end; end
      else begin
        if LastErrorMessage='' then
        begin
          try JobLog(CurrentFolder,Format('ERRO: Processo encerrado inesperadamente (código %d / 0x%x).',[Code,DWord(Code)])); except end;
          ReadLog;
        end;
        Status.Caption:=SuiteTr('Falha ou cancelamento');
      end;
      UpdateButtons;
    end;
  end;
end;
procedure TMultiScanForm.CloseCheck(Sender:TObject; var CanClose:Boolean);
begin
  CanClose:=False;
  if (Worker<>nil) and Worker.Running and
     (MessageDlg(SuiteTr('Cancelar captura ou processamento?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes) then Exit;
  Poll.Enabled:=False;
  try
    StopPreview; StopJob; CanClose:=True;
  except on E:Exception do begin Log.Lines.Add(E.Message); ShowMessage(E.Message); Poll.Enabled:=(Worker<>nil) or (PreviewWorker<>nil); end; end;
end;
end.