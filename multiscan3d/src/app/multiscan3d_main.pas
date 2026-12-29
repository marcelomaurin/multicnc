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
    NewBtn,OpenBtn,DetectBtn,BackgroundBtn,StartBtn,CancelBtn,FolderBtn,MeshBtn,RGBBtn:TSuiteButton;
    Status,ProjectLabel,PreviewLabel:TLabel;
    Log:TMemo; Preview:TImage; Poll:TTimer; Worker:TProcess;
    CurrentFolder,Job,LastFrame:string;
    ShowingMesh:Boolean;
    Started:QWord;
    procedure NewClick(Sender:TObject);
    procedure OpenClick(Sender:TObject);
    procedure DetectClick(Sender:TObject);
    procedure BackgroundClick(Sender:TObject);
    procedure StartClick(Sender:TObject);
    procedure CancelClick(Sender:TObject);
    procedure FolderClick(Sender:TObject);
    procedure MeshClick(Sender:TObject);
    procedure RGBClick(Sender:TObject);
    procedure Tick(Sender:TObject);
    procedure CloseCheck(Sender:TObject; var CanClose:Boolean);
    procedure StartJob(const Command:string);
    procedure UpdateButtons;
    procedure DrawPreview(const FileName:string);
    procedure DrawMesh(const FileName:string);
    procedure ReadLog;
    function Btn(AParent:TWinControl; const S:string; X,Y,W:Integer; AIcon:TSuiteIconKind; Handler:TNotifyEvent):TSuiteButton;
    function LabelAt(AParent:TWinControl; const S:string; X,Y,W:Integer):TLabel;
    function Settings:TScanSettings;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure CaptureUI(const FileName:string);
    procedure OpenExisting(const Folder:string);
  end;
implementation
uses LCLIntf,Math;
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
  LabelAt(Setup,'1. Câmera Kinect Xbox 360',16,12,320);
  Cameras:=TComboBox.Create(Self); Cameras.Parent:=Setup; Cameras.SetBounds(16,38,190,28); Cameras.Style:=csDropDownList;
  DetectBtn:=Btn(Setup,'Detectar',214,34,118,sikSearch,@DetectClick);
  LabelAt(Setup,'2. Calibração e distância',16,85,320);
  for I:=0 to 7 do begin X:=16+(I mod 2)*164; Y:=112+(I div 2)*58; LabelAt(Setup,Fields[I],X,Y,154);
    Ed[I]:=TEdit.Create(Self); Ed[I].Parent:=Setup; Ed[I].SetBounds(X,Y+22,154,28); end;
  Ed[7].Text:='8';
  LabelAt(Setup,'Faixa de profundidade',16,350,320);
  RangeChoice:=TComboBox.Create(Self); RangeChoice.Parent:=Setup; RangeChoice.SetBounds(16,374,316,28);
  RangeChoice.Style:=csDropDownList; RangeChoice.Items.Add('800 - 1000 mm'); RangeChoice.Items.Add('800 - 1200 mm'); RangeChoice.ItemIndex:=0;
  LabelAt(Setup,'Sentido visto de cima',16,412,320);
  DirectionChoice:=TComboBox.Create(Self); DirectionChoice.Parent:=Setup; DirectionChoice.SetBounds(16,436,316,28);
  DirectionChoice.Style:=csDropDownList; DirectionChoice.Items.Add(SuiteTr('Horário')); DirectionChoice.Items.Add(SuiteTr('Anti-horário')); DirectionChoice.ItemIndex:=0;
  Marker:=TCheckBox.Create(Self); Marker.Parent:=Setup; Marker.SetBounds(16,475,320,26);
  Marker.Caption:=SuiteTr('Peça com referência visual única');
  BackgroundBtn:=Btn(Setup,'3. Capturar fundo vazio',16,516,316,sikSearch,@BackgroundClick);
  StartBtn:=Btn(Setup,'4. Iniciar scan (5 segundos)',16,562,316,sikArrowRight,@StartClick);
  StartBtn.SetLook(sbsSolid,clSuitePrimary,sikArrowRight);
  Workspace:=TPanel.Create(Self); Workspace.Parent:=Self; Workspace.Align:=alClient; Workspace.BevelOuter:=bvNone;
  ProjectLabel:=TLabel.Create(Self); ProjectLabel.Parent:=Workspace; ProjectLabel.Align:=alTop; ProjectLabel.Height:=28; ProjectLabel.AutoSize:=False; ProjectLabel.Caption:=SuiteTr('Nenhum scan aberto');
  PreviewLabel:=TLabel.Create(Self); PreviewLabel.Parent:=Workspace; PreviewLabel.Align:=alTop; PreviewLabel.Height:=26; PreviewLabel.AutoSize:=False; PreviewLabel.Caption:=SuiteTr('RGB e mascara dos perfis');
  Log:=TMemo.Create(Self); Log.Parent:=Workspace; Log.Align:=alBottom; Log.Height:=210; Log.ScrollBars:=ssBoth; Log.ReadOnly:=True; Log.WordWrap:=True;
  Preview:=TImage.Create(Self); Preview.Parent:=Workspace; Preview.Align:=alClient; Preview.Stretch:=True; Preview.Proportional:=True; Preview.Center:=True;
  Poll:=TTimer.Create(Self); Poll.Enabled:=False; Poll.Interval:=800; Poll.OnTimer:=@Tick;
  DisableAlign; Header.Top:=0; Home.Top:=Header.Height; EnableAlign;
  Workspace.DisableAlign; ProjectLabel.Top:=0; PreviewLabel.Top:=ProjectLabel.Height; Workspace.EnableAlign;
  OnCloseQuery:=@CloseCheck; Setup.Visible:=False; UpdateButtons;
  Log.Text:=SuiteTr('Novo Scan: selecione o Kinect, informe a calibracao e capture o fundo sem a peca.');
end;
destructor TMultiScanForm.Destroy;
begin Poll.Enabled:=False; if Worker<>nil then begin if Worker.Running then Worker.Terminate(1); Worker.Free; end; inherited Destroy; end;
procedure TMultiScanForm.UpdateButtons;
var Busy:Boolean;
begin Busy:=Worker<>nil; NewBtn.Enabled:=not Busy; OpenBtn.Enabled:=not Busy; DetectBtn.Enabled:=not Busy and (CurrentFolder='');
  BackgroundBtn.Enabled:=not Busy and Setup.Visible and (CurrentFolder='') and (Cameras.ItemIndex>=0);
  StartBtn.Enabled:=not Busy and Setup.Visible and (CurrentFolder<>'') and
    FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd') and not DirectoryExists(IncludeTrailingPathDelimiter(CurrentFolder)+'capturas');
  CancelBtn.Enabled:=Busy; FolderBtn.Enabled:=CurrentFolder<>'';
  MeshBtn.Enabled:=(CurrentFolder<>'') and not Busy and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'resultado.json');
  RGBBtn.Enabled:=(CurrentFolder<>'') and FileExists(IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd');
  Cameras.Enabled:=not Busy and (CurrentFolder=''); RangeChoice.Enabled:=Cameras.Enabled; DirectionChoice.Enabled:=Cameras.Enabled; Marker.Enabled:=Cameras.Enabled;
end;
procedure TMultiScanForm.NewClick(Sender:TObject);
var I:Integer;
begin if Worker<>nil then Exit; CurrentFolder:=''; LastFrame:=''; ShowingMesh:=False; Setup.Visible:=True;
  for I:=0 to 7 do Ed[I].Enabled:=True;
  ProjectLabel.Caption:=SuiteTr('Novo Scan - configuração'); Status.Caption:=SuiteTr('Selecione a câmera'); Preview.Picture.Clear;
  Log.Text:=SuiteTr('Informe os intrínsecos calibrados e o eixo físico. Prepare a referência visual única.'); UpdateButtons;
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
    S:=LoadSettings(Folder); CurrentFolder:=Folder; LastFrame:=''; ShowingMesh:=False; Setup.Visible:=False; ProjectLabel.Caption:=Folder;
    Status.Caption:=SuiteTr('Scan aberto'); ReadLog; Tick(nil); UpdateButtons;
    if FileExists(IncludeTrailingPathDelimiter(Folder)+'resultado.json') then MeshClick(nil);
  except on E:Exception do ShowMessage(E.Message); end;
end;
procedure TMultiScanForm.DetectClick(Sender:TObject);
var N,I:Integer;
begin Cameras.Clear;
  try N:=TAIKinect360.DeviceCount;
    for I:=0 to Min(N,16)-1 do Cameras.Items.Add('Kinect Xbox 360 #'+IntToStr(I));
    if Cameras.Items.Count>0 then begin Cameras.ItemIndex:=0; Status.Caption:=SuiteTr('Camera detectada'); end
    else Status.Caption:=SuiteTr('Nenhum Kinect conectado');
  except on E:Exception do begin Status.Caption:=SuiteTr('Camera indisponivel'); Log.Lines.Add(E.Message); end; end;
  UpdateButtons;
end;
function TMultiScanForm.Settings:TScanSettings;
var N:array[0..7] of Double; I:Integer; FS:TFormatSettings; S:string;
begin
  Result:=Default(TScanSettings); FS:=DefaultFormatSettings; FS.DecimalSeparator:='.';
  for I:=0 to 7 do begin S:=StringReplace(Trim(Ed[I].Text),',','.',[rfReplaceAll]); if not TryStrToFloat(S,N[I],FS) then raise Exception.Create('Preencha a calibracao: campo '+IntToStr(I+1)); end;
  Result.DeviceIndex:=Cameras.ItemIndex; Result.Cal.FX:=N[0]; Result.Cal.FY:=N[1]; Result.Cal.CX:=N[2]; Result.Cal.CY:=N[3];
  Result.Cal.AxisX:=N[4]; Result.Cal.AxisY:=N[5]; Result.Cal.AxisZ:=N[6]; Result.VoxelMM:=N[7];
  Result.Cal.MinMM:=800; if RangeChoice.ItemIndex=0 then Result.Cal.MaxMM:=1000 else Result.Cal.MaxMM:=1200;
  Result.Cal.DeltaMM:=20; if DirectionChoice.ItemIndex=0 then Result.Direction:=-1 else Result.Direction:=1;
  Result.MarkerConfirmed:=Marker.Checked;
end;
procedure TMultiScanForm.BackgroundClick(Sender:TObject);
var BaseFolder,ProjectName,D:string; S:TScanSettings; I:Integer;
begin
  try S:=Settings; if not S.MarkerConfirmed then raise Exception.Create('Confirme uma referencia unica visivel na peca, sem simetria repetitiva.');
    BaseFolder:=GetCurrentDir; if not SelectDirectory(SuiteTr('Pasta onde criar o projeto'),BaseFolder,BaseFolder) then Exit;
    ProjectName:='Scan-'+FormatDateTime('yyyymmdd-hhnnss',Now);
    if not InputQuery(SuiteTr('Novo Scan'),SuiteTr('Nome do projeto'),ProjectName) then Exit;
    if (Trim(ProjectName)='') or (ProjectName='.') or (ProjectName='..') or (ExtractFileName(ProjectName)<>ProjectName) or (Pos(':',ProjectName)>0) or (Pos('/',ProjectName)>0) or (Pos('\',ProjectName)>0) then raise Exception.Create('Nome invalido');
    D:=IncludeTrailingPathDelimiter(BaseFolder)+ProjectName;
    if MessageDlg(SuiteTr('Retire a peca. Mantenha o Kinect e o fundo fixos. Capturar agora?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
    SaveSettings(D,S); CurrentFolder:=D; ProjectLabel.Caption:=D; LastFrame:='';
    for I:=0 to 7 do Ed[I].Enabled:=False;
    StartJob('--background');
  except on E:Exception do ShowMessage(E.Message); end;
  UpdateButtons;
end;
procedure TMultiScanForm.StartClick(Sender:TObject);
begin
  if MessageDlg(SuiteTr('Coloque a peca e inicie a rotacao constante. Captura comeca em 5 segundos.'),mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
  StartJob('--scan');
end;
procedure TMultiScanForm.StartJob(const Command:string);
begin if Worker<>nil then Exit;
  Worker:=TProcess.Create(nil); Job:=Command;
  try Worker.Executable:=ParamStr(0); Worker.Parameters.Add(Command); Worker.Parameters.Add(CurrentFolder); Worker.Execute;
    Started:=GetTickCount64; Status.Caption:=SuiteTr('Processando'); Poll.Enabled:=True;
  except on E:Exception do begin FreeAndNil(Worker); ShowMessage(E.Message); end; end;
  UpdateButtons;
end;
procedure TMultiScanForm.CancelClick(Sender:TObject);
begin if (Worker<>nil) and Worker.Running and (MessageDlg(SuiteTr('Cancelar captura ou processamento?'),mtConfirmation,[mbYes,mbNo],0)=mrYes) then begin Worker.Terminate(1); Status.Caption:=SuiteTr('Cancelado'); end; end;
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
procedure TMultiScanForm.DrawPreview(const FileName:string);
var F:TScanFrame; B:TBitmap; X,Y,I,W,H,N,Lo,Hi:Integer; C:TRGB; Sum:Int64; HasMask:Boolean;
begin F:=TScanFrame.LoadRaw(FileName); B:=TBitmap.Create;
  try
    W:=F.Width div 3; H:=F.Height div 3; B.SetSize(W*2,H); N:=0; Sum:=0; Lo:=F.Width; Hi:=0;
    for I:=0 to High(F.Mask) do if F.Mask[I]<>0 then begin Inc(N); Sum:=Sum+F.Depth[I]; Lo:=Min(Lo,I mod F.Width); Hi:=Max(Hi,I mod F.Width); end;
    HasMask:=N>0;
    for Y:=0 to H-1 do for X:=0 to W-1 do begin I:=(Y*3)*F.Width+X*3; C:=F.Color[I];
      B.Canvas.Pixels[X,Y]:=RGBToColor(C.R,C.G,C.B);
      if F.Mask[I]<>0 then B.Canvas.Pixels[W+X,Y]:=RGBToColor(C.R,C.G,C.B) else B.Canvas.Pixels[W+X,Y]:=clBlack;
    end;
    if HasMask then begin B.Canvas.Pen.Color:=clAqua; B.Canvas.Line(W+(Lo+(Hi-Lo) div 3) div 3,0,W+(Lo+(Hi-Lo) div 3) div 3,H);
      B.Canvas.Line(W+(Lo+2*(Hi-Lo) div 3) div 3,0,W+(Lo+2*(Hi-Lo) div 3) div 3,H);
      PreviewLabel.Caption:=Format('RGB | mascara (esquerda / centro / direita) - %.1f mm',[Sum/N]);
    end else PreviewLabel.Caption:=SuiteTr('Fundo RGB | sem objeto segmentado');
    Preview.Picture.Bitmap.Assign(B);
  finally B.Free; F.Free; end;
end;
procedure TMultiScanForm.Tick(Sender:TObject);
var SR:TSearchRec; D,FN,Latest:string; Code:Integer;
begin
  if CurrentFolder='' then Exit;
  ReadLog; D:=IncludeTrailingPathDelimiter(CurrentFolder)+'capturas'+PathDelim; Latest:='';
  if FindFirst(D+'*.rgbd',faAnyFile,SR)=0 then begin try repeat if (SR.Attr and faDirectory=0) and (SR.Name>Latest) then Latest:=SR.Name; until FindNext(SR)<>0; finally FindClose(SR); end; end;
  if Latest<>'' then FN:=D+Latest else FN:=IncludeTrailingPathDelimiter(CurrentFolder)+'fundo.rgbd';
  if not ShowingMesh and (FN<>LastFrame) and FileExists(FN) then try DrawPreview(FN); LastFrame:=FN; except end;
  if Worker<>nil then begin
    if Worker.Running and (Job='--background') and (GetTickCount64-Started>30000) then begin Worker.Terminate(1); Log.Lines.Add(SuiteTr('Tempo limite da camera')); end;
    if not Worker.Running then begin Code:=Worker.ExitStatus; FreeAndNil(Worker); Poll.Enabled:=False; ReadLog;
      if Code=0 then begin if Job='--background' then Status.Caption:=SuiteTr('Fundo pronto: coloque a peca') else Status.Caption:=SuiteTr('Scan concluido (estimativa)'); end
      else Status.Caption:=SuiteTr('Falha ou cancelamento');
      UpdateButtons;
    end;
  end;
end;
procedure TMultiScanForm.CloseCheck(Sender:TObject; var CanClose:Boolean);
begin CanClose:=Worker=nil; if not CanClose then ShowMessage(SuiteTr('Cancele o processo antes de fechar.')); end;
end.