unit multiscan3d_main;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Forms,Controls,Graphics,Dialogs,StdCtrls,ExtCtrls,Process,
  multisuite_controls,multisuite_icons,multisuite_i18n,airgbdscan,aikinect360,multiscan3d_job;
type
  TMultiScanForm=class(TForm)
  private
    Header:TSuiteHeader; Home,Setup,Workspace:TPanel;
    Cameras,RangeChoice,DirectionChoice:TComboBox;
    Ed:array[0..7] of TEdit;
    Marker:TCheckBox;
    NewBtn,OpenBtn,DetectBtn,NextBtn,BackgroundBtn,StartBtn,RecalcBtn,CancelBtn,FolderBtn,MeshBtn,RGBBtn:TSuiteButton;
    Status,ProjectLabel,PreviewLabel,WizardTitle,WizardHelp,RangeLabel,CameraLabel:TLabel; DetailLabels:array[0..7] of TLabel;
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
    procedure ShowCalibration;
    procedure BackgroundClick(Sender:TObject);
    procedure StartClick(Sender:TObject);
    procedure RecalcClick(Sender:TObject);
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
  CameraLabel:=LabelAt(Setup,'Camera Kinect (360 / One)',16,44,320);
  Cameras:=TComboBox.Create(Self); Cameras.Parent:=Setup; Cameras.SetBounds(16,68,190,28); Cameras.Style:=csDropDownList; Cameras.OnChange:=@CameraChanged;
  DetectBtn:=Btn(Setup,'Detectar',214,64,118,sikSearch,@DetectClick);
  WizardHelp:=LabelAt(Setup,'Selecione o Kinect para iniciar o video.',16,110,316); WizardHelp.Height:=140; WizardHelp.WordWrap:=True; WizardHelp.Font.Size:=11;
  for I:=0 to 7 do begin X:=16+(I mod 2)*164; Y:=270+(I div 2)*54; DetailLabels[I]:=LabelAt(Setup,Fields[I],X,Y,154);
    Ed[I]:=TEdit.Create(Self); Ed[I].Parent:=Setup; Ed[I].SetBounds(X,Y+22,154,28); Ed[I].ReadOnly:=True; Ed[I].Text:='Automatico'; end;

  RangeLabel:=LabelAt(Setup,'Limite de distancia permitido',16,260,320);
  RangeChoice:=TComboBox.Create(Self); RangeChoice.Parent:=Setup; RangeChoice.SetBounds(16,284,316,28);
  RangeChoice.Style:=csDropDownList; FillRanges;

  DirectionChoice:=TComboBox.Create(Self); DirectionChoice.Parent:=Setup; DirectionChoice.SetBounds(16,494,316,28);
  DirectionChoice.Style:=csDropDownList; DirectionChoice.Items.Add(SuiteTr('Horário')); DirectionChoice.Items.Add(SuiteTr('Anti-horário')); DirectionChoice.Items.Insert(0,SuiteTr('Automatico')); DirectionChoice.ItemIndex:=0; DirectionChoice.Enabled:=False;
  Marker:=TCheckBox.Create(Self); Marker.Parent:=Setup; Marker.SetBounds(16,475,320,26);
  Marker.Caption:=SuiteTr('Referencia visual detectada');
  Marker.Enabled:=False; Marker.Visible:=False;
  NextBtn:=Btn(Setup,'Próximo',16,260,316,sikArrowRight,@NextClick);
  NextBtn.SetLook(sbsSolid,clSuitePrimary,sikArrowRight);
  BackgroundBtn:=Btn(Setup,'Continuar: capturar fundo',16,350,316,sikSearch,@BackgroundClick);
  StartBtn:=Btn(Setup,'Iniciar digitalizacao',16,350,316,sikArrowRight,@StartClick);
  StartBtn.SetLook(sbsSolid,clSuitePrimary,sikArrowRight);
  RecalcBtn:=Btn(Setup,'Recalcular scan gravado',16,532,316,sikArrowRight,@RecalcClick);
  Workspace:=TPanel.Create(Self); Workspace.Parent:=Self; Workspace.Align:=alClient; Workspace.BevelOuter:=bvNone;
  ProjectLabel:=TLabel.Create(Self); ProjectLabel.Parent:=Workspace; ProjectLabel.Align:=alTop; ProjectLabel.Height:=28; ProjectLabel.AutoSize:=False; ProjectLabel.Caption:=SuiteTr('Nenhum scan aberto');
  PreviewLabel:=TLabel.Create(Self); PreviewLabel.Parent:=Workspace; PreviewLabel.Align:=alTop; PreviewLabel.Height:=26; PreviewLabel.AutoSize:=False; PreviewLabel.Caption:=SuiteTr('Aguardando imagem do Kinect');
  Log:=TMemo.Create(Self); Log.Parent:=Workspace; Log.Align:=alBottom; Log.Height:=104; Log.ScrollBars:=ssBoth; Log.ReadOnly:=True; Log.WordWrap:=True;
  Preview:=TImage.Create(Self); Preview.Parent:=Workspace; Preview.Align:=alClient; Preview.Stretch:=True; Preview.Proportional:=True; Preview.Center:=True;
  Poll:=TTimer.Create(Self); Poll.Enabled:=False; Poll.Interval:=150; Poll.OnTimer:=@Tick;
  DisableAlign; Header.Top:=0; Home.Top:=Header.Height; EnableAlign;
  Workspace.DisableAlign; ProjectLabel.Top:=0; PreviewLabel.Top:=ProjectLabel.Height; Workspace.EnableAlign;
  OnCloseQuery:=@CloseCheck; Setup.Visible:=False; UpdateButtons;
  Log.Text:=SuiteTr('Novo Scan: selecione o Kinect. Video e calibracao automatica; capture o fundo sem a peca.');
end;
destructor TMultiScanForm.Destroy;
begin Poll.Enabled:=False; StopPreview; if Worker<>nil then begin if Worker.Running then Worker.Terminate(1); Worker.Free; end; inherited Destroy; end;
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
  BackgroundBtn.Visible:=(Stage=2) and (Worker=nil) and (CurrentFolder='');
  StartBtn.Visible:=(Stage=3); RecalcBtn.Visible:=(Worker=nil) and (CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas'+PathDelim+'frame-0000.rgbd'); DirectionChoice.Visible:=Finished;
  for I:=0 to 7 do begin DetailLabels[I].Visible:=Finished; Ed[I].Visible:=Finished; end;
  case Stage of
    1:begin WizardTitle.Caption:='1 / 5 - Conectar Kinect'; WizardHelp.Caption:='Conecte o Kinect, clique em Detectar e selecione o sensor. Aguarde a imagem ao vivo.'; end;
    2:begin WizardTitle.Caption:='2 / 5 - Preparar a cena';
      if Worker<>nil then WizardHelp.Caption:='Capturando o fundo vazio. Mantenha a camera e a plataforma imoveis.'
      else if CurrentFolder<>'' then begin
        if LastErrorMessage<>'' then WizardHelp.Caption:='Falha ao capturar o fundo: '+LastErrorMessage
        else WizardHelp.Caption:='A captura do fundo falhou. Use Novo Scan para tentar novamente.';
      end
      else WizardHelp.Caption:='Posicione a camera nivelada, aponte para a plataforma vazia e mantenha o local fixo. Observe a profundidade na imagem. Depois capture o fundo.'; end;
    3:begin WizardTitle.Caption:='3 / 5 - Posicionar a peca'; WizardHelp.Caption:='Coloque a peca na plataforma, confira a mascara verde na imagem e inicie a rotacao constante. Evite peca igual de todos os lados. Ao continuar, aguarde 5 segundos.'; end;
    4:begin WizardTitle.Caption:='4 / 5 - Digitalizar';
      if Worker<>nil then WizardHelp.Caption:='Acompanhe os frames, mascara e distancia. Mantenha o giro constante. O scan termina quando detectar a volta e reconstruir o modelo.'
      else if LastErrorMessage<>'' then WizardHelp.Caption:='Falha na digitalizacao: '+LastErrorMessage
      else WizardHelp.Caption:='Digitalizacao interrompida ou sem confianca suficiente. Confira o registro e inicie um novo scan.'; end;
    5:begin WizardTitle.Caption:='5 / 5 - Conferir resultado'; WizardHelp.Caption:='Confira a malha e os arquivos exportados. Os valores abaixo sao resultados estimados. Use Abrir pasta para acessar STL, OBJ e texturas.'; end;
  end;
end;
procedure TMultiScanForm.NewClick(Sender:TObject);
var I:Integer;
begin if Worker<>nil then Exit; StopPreview; FStage1Confirmed:=False; CurrentFolder:=''; LastFrame:=''; ShowingMesh:=False; Setup.Visible:=True;
  for I:=0 to 7 do Ed[I].Text:='Automatico';
  ProjectLabel.Caption:=SuiteTr('Novo Scan - configuração'); Status.Caption:=SuiteTr('Selecione a câmera'); Preview.Picture.Clear;
  Log.Text:=SuiteTr('Selecione a camera para ver o video. Os parametros sao calculados durante o scan.'); UpdateButtons; if Cameras.ItemIndex>=0 then CameraChanged(nil);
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
    S:=LoadSettings(Folder); StopPreview; FStage1Confirmed:=False; CurrentFolder:=Folder; LastFrame:=''; ShowingMesh:=False; Setup.Visible:=True; ProjectLabel.Caption:=Folder; ShowCalibration;
    Status.Caption:=SuiteTr('Scan aberto'); ReadLog; Tick(nil); UpdateButtons;
    if FileExists(IncludeTrailingPathDelimiter(Folder)+'resultado.json') then MeshClick(nil);
  except on E:Exception do ShowMessage(E.Message); end;
end;
procedure TMultiScanForm.DetectClick(Sender:TObject);
var N:Integer;
begin StopPreview; FStage1Confirmed:=False; RangeChoice.ItemIndex:=-1; Cameras.Clear;
  try N:=TAIKinect360.ListDevices(Cameras.Items);
    if N>0 then begin Cameras.ItemIndex:=0; Status.Caption:=SuiteTr('Camera detectada'); CameraChanged(nil); end
    else Status.Caption:=SuiteTr('Nenhum Kinect conectado');
  except on E:Exception do begin Status.Caption:=SuiteTr('Camera indisponivel'); Log.Lines.Add(E.Message); end; end;
  UpdateButtons;
end;
procedure TMultiScanForm.NextClick(Sender:TObject);
begin
  if (Worker<>nil) or (Cameras.ItemIndex<0) then Exit;
  FStage1Confirmed:=True;
  if PreviewWorker=nil then CameraChanged(nil);
  UpdateButtons;
end;
procedure TMultiScanForm.StopPreview;
var F:TFileStream; R:TSearchRec; T:QWord;
begin
  if PreviewWorker<>nil then begin
    if PreviewWorker.Running then begin
      try F:=TFileStream.Create(IncludeTrailingPathDelimiter(PreviewFolder)+'stop',fmCreate); F.Free; except end;
      T:=GetTickCount64; while PreviewWorker.Running and (GetTickCount64-T<1200) do Sleep(20);
      if PreviewWorker.Running then PreviewWorker.Terminate(1);
    end;
    FreeAndNil(PreviewWorker);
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
  if not CreateDir(PreviewFolder) then begin Status.Caption:='Falha na pasta de previa'; Exit; end;
  LastFrame:=''; Preview.Picture.Clear; PreviewWorker:=TProcess.Create(nil);
  try PreviewWorker.Executable:=ParamStr(0); PreviewWorker.Parameters.Add('--preview');
    PreviewWorker.Parameters.Add(PreviewFolder); PreviewWorker.Parameters.Add(IntToStr(SelectedDeviceIndex)); if CurrentFolder<>'' then PreviewWorker.Parameters.Add(CurrentFolder);
    PreviewWorker.Execute; Poll.Enabled:=True; Status.Caption:='Video Kinect ao vivo';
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
  if RangeChoice.ItemIndex<0 then raise Exception.Create('Escolha a faixa de distancia');
  I:=PtrInt(RangeChoice.Items.Objects[RangeChoice.ItemIndex]); Result.Cal.MinMM:=I div 10000; Result.Cal.MaxMM:=I mod 10000;
  Result.Cal.DeltaMM:=20;
end;
procedure TMultiScanForm.BackgroundClick(Sender:TObject);
var BaseFolder,ProjectName,D:string; S:TScanSettings; I:Integer;
begin
  try S:=Settings;
    BaseFolder:=GetCurrentDir; if not SelectDirectory(SuiteTr('Pasta onde criar o projeto'),BaseFolder,BaseFolder) then Exit;
    ProjectName:='Scan-'+FormatDateTime('yyyymmdd-hhnnss',Now);
    if not InputQuery(SuiteTr('Novo Scan'),SuiteTr('Nome do projeto'),ProjectName) then Exit;
    if (Trim(ProjectName)='') or (ProjectName='.') or (ProjectName='..') or (ExtractFileName(ProjectName)<>ProjectName) or (Pos(':',ProjectName)>0) or (Pos('/',ProjectName)>0) or (Pos('\',ProjectName)>0) then raise Exception.Create('Nome invalido');
    D:=IncludeTrailingPathDelimiter(BaseFolder)+ProjectName;
    if MessageDlg(SuiteTr('Retire a peca. Mantenha o Kinect e o fundo fixos. Capturar agora?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
    StopPreview; SaveSettings(D,S); CurrentFolder:=D; ProjectLabel.Caption:=D; LastFrame:='';
    for I:=0 to 7 do Ed[I].Enabled:=False;
    StartJob('--background');
  except on E:Exception do ShowMessage(E.Message); end;
  UpdateButtons;
end;
procedure TMultiScanForm.StartClick(Sender:TObject);
begin
  if MessageDlg(SuiteTr('Coloque a peca e inicie a rotacao constante. Captura comeca em 5 segundos.'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
  StopPreview; StartJob('--scan');
end;
procedure TMultiScanForm.RecalcClick(Sender:TObject);
begin StopPreview; ShowingMesh:=False; StartJob('--recalc'); end;
procedure TMultiScanForm.StartJob(const Command:string);
begin if Worker<>nil then Exit;
  Worker:=TProcess.Create(nil); Job:=Command;
  try Worker.Executable:=ParamStr(0); Worker.Parameters.Add(Command); Worker.Parameters.Add(CurrentFolder); Worker.Execute;
    Started:=GetTickCount64; LastProgress:=Started; LastLogLen:=0; Status.Caption:=SuiteTr('Processando'); Poll.Enabled:=True;
  except on E:Exception do begin FreeAndNil(Worker); ShowMessage(E.Message); end; end;
  UpdateButtons;
end;
procedure TMultiScanForm.CancelClick(Sender:TObject);
begin
  if (Worker<>nil) and Worker.Running and (MessageDlg(SuiteTr('Cancelar captura ou processamento?'),mtConfirmation,[mbYes,mbNo],0)=mrYes) then
  begin
    Worker.Terminate(1);
    FreeAndNil(Worker);
    Poll.Enabled:=False;
    Status.Caption:=SuiteTr('Cancelado');
    Log.Lines.Add(SuiteTr('Processo cancelado pelo usuario.'));
    UpdateButtons;
  end;
end;
procedure TMultiScanForm.FolderClick(Sender:TObject);
begin if CurrentFolder<>'' then OpenDocument(CurrentFolder); end;
procedure TMultiScanForm.MeshClick(Sender:TObject);
begin
  try DrawMesh(IncludeTrailingPathDelimiter(CurrentFolder)+'modelo.stl'); ShowingMesh:=True;
  except on E:Exception do ShowMessage(E.Message); end;
end;
procedure TMultiScanForm.RGBClick(Sender:TObject);
begin ShowingMesh:=False; LastFrame:=''; Tick(nil); end;
procedure TMultiScanForm.DrawMesh(const FileName:string);
var F:TextFile; L:string; Parts:TStringList; V:array of TVec3; N,I,J,Stride:Integer; P:TVec3; U,VY,MinX,MaxX,MinY,MaxY,Scale:Double; FS:TFormatSettings; B:TBitmap;
  procedure Project(const P:TVec3; out X,Y:Double);
  begin X:=(P.X-P.Z)*0.70710678; Y:=P.Y*0.81649658-(P.X+P.Z)*0.40824829; end;
begin
  if not FileExists(FileName) then raise Exception.Create('Modelo nao gerado');
  FS:=DefaultFormatSettings; FS.DecimalSeparator:='.'; Parts:=TStringList.Create; N:=0; V:=nil;
  AssignFile(F,FileName); Reset(F);
  try
    while not EOF(F) do begin ReadLn(F,L); L:=Trim(L); if Pos('vertex ',L)<>1 then Continue;
      Parts.Clear; ExtractStrings([' '],[],PChar(L),Parts);
      if (Parts.Count<>4) or not TryStrToFloat(Parts[1],P.X,FS) or not TryStrToFloat(Parts[2],P.Y,FS) or not TryStrToFloat(Parts[3],P.Z,FS) then raise Exception.Create('STL invalido');
      if N>=3000000 then raise Exception.Create('STL muito grande para pre-visualizacao');
      if N=Length(V) then SetLength(V,Max(1024,N*2)); V[N]:=P; Inc(N);
    end;
  finally CloseFile(F); Parts.Free; end;
  if (N<3) or (N mod 3<>0) then raise Exception.Create('STL sem triangulos');
  MinX:=1e20; MinY:=1e20; MaxX:=-1e20; MaxY:=-1e20;
  for I:=0 to N-1 do begin Project(V[I],U,VY); MinX:=Min(MinX,U); MaxX:=Max(MaxX,U); MinY:=Min(MinY,VY); MaxY:=Max(MaxY,VY); end;
  Scale:=Min(540/Max(1,MaxX-MinX),350/Max(1,MaxY-MinY)); Stride:=Max(1,(N div 3) div 18000);
  B:=TBitmap.Create; try B.SetSize(600,410); B.Canvas.Brush.Color:=clSuiteCard; B.Canvas.FillRect(0,0,600,410);
    B.Canvas.Pen.Color:=clSuitePrimary; I:=0;
    while I<N do begin
      for J:=0 to 3 do begin Project(V[I+(J mod 3)],U,VY);
        if J=0 then B.Canvas.MoveTo(30+Round((U-MinX)*Scale),380-Round((VY-MinY)*Scale))
        else B.Canvas.LineTo(30+Round((U-MinX)*Scale),380-Round((VY-MinY)*Scale)); end;
      Inc(I,Stride*3);
    end;
    Preview.Picture.Bitmap.Assign(B);
    PreviewLabel.Caption:=Format('Malha estimada | %d triangulos | vista isometrica',[N div 3]);
  finally B.Free; end;
end;
procedure TMultiScanForm.CaptureUI(const FileName:string);
var B:TBitmap;
begin
  NewClick(nil); Show; Application.ProcessMessages;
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
function TMultiScanForm.LastErrorMessage:string;
var I,P:Integer; S:string;
begin
  Result:='';
  for I:=Log.Lines.Count-1 downto 0 do
  begin
    S:=Trim(Log.Lines[I]);
    P:=Pos('ERRO:',S);
    if P>0 then Exit(Trim(Copy(S,P+5,MaxInt)));
  end;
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
      PreviewLabel.Caption:=Format('Video RGB | mascara verde / perfis | %.1f mm',[Sum/N]);
    end else begin I:=(F.Height div 2)*F.Width+F.Width div 2; if F.Depth[I]=0 then PreviewLabel.Caption:='Video RGB-D | profundidade central indisponivel' else PreviewLabel.Caption:=Format('Video RGB-D | profundidade central: %d mm',[F.Depth[I]]); end;
    Overlay:='';
    if HasMask then Overlay:=Format('%.0f mm  |  %d pontos',[Sum/N,N])
    else if F.Depth[I]>0 then Overlay:=Format('Centro: %d mm',[F.Depth[I]]);
    if Pos('contagem-',ExtractFileName(FileName))=1 then Overlay:='Preparando scan - '+Overlay;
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
    if not PreviewWorker.Running then begin if FileExists(D+'scan.log') then Log.Lines.LoadFromFile(D+'scan.log'); StopPreview; Status.Caption:='Video indisponivel'; Poll.Enabled:=False; UpdateButtons; end;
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
    if Worker.Running and (Job='--background') and (GetTickCount64-Started>30000) then
    begin
      try JobLog(CurrentFolder,'ERRO: '+SuiteTr('Tempo limite da camera (30 s)')); except end;
      Worker.Terminate(1);
    end
    else if Worker.Running and (Job='--scan') and ((GetTickCount64-LastProgress>45000) or (GetTickCount64-Started>180000)) then
    begin
      try JobLog(CurrentFolder,'ERRO: '+SuiteTr('Tempo limite atingido sem progresso na captura/reconstrucao; processo encerrado.')); except end;
      Worker.Terminate(1);
    end;
    if not Worker.Running then begin ShowCalibration; Code:=Worker.ExitStatus; FreeAndNil(Worker); Poll.Enabled:=False; ReadLog;
      if Code=0 then begin if Job='--background' then begin Status.Caption:=SuiteTr('Fundo pronto: coloque a peca'); CameraChanged(nil); end else begin Status.Caption:=SuiteTr('Scan concluido (estimativa)'); MeshClick(nil); end; end
      else begin
        if LastErrorMessage='' then
        begin
          try JobLog(CurrentFolder,Format('ERRO: Processo encerrado inesperadamente (codigo %d / 0x%x).',[Code,DWord(Code)])); except end;
          ReadLog;
        end;
        Status.Caption:=SuiteTr('Falha ou cancelamento');
      end;
      UpdateButtons;
    end;
  end;
end;
procedure TMultiScanForm.CloseCheck(Sender:TObject; var CanClose:Boolean);
begin CanClose:=Worker=nil; if not CanClose then ShowMessage(SuiteTr('Cancele o processo antes de fechar.')); end;
end.