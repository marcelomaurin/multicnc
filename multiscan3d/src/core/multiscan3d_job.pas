unit multiscan3d_job;
{$mode objfpc}{$H+}
interface
uses Classes,SysUtils,airgbdscan;
type
  TScanSettings=record
    DeviceIndex,Direction:Integer;
    Cal:TScanCalibration;
    VoxelMM:Double;
    MarkerConfirmed:Boolean;
  end;
procedure SaveSettings(const Folder:string; const Settings:TScanSettings);
function LoadSettings(const Folder:string):TScanSettings;
function RunScanCommand(out ExitCode:Integer):Boolean;
procedure JobLog(const Folder,Msg:string);
implementation
uses Math,fpjson,jsonparser,aikinect360;
function Path(const Folder,Name:string):string; begin Result:=IncludeTrailingPathDelimiter(Folder)+Name; end;
procedure JobLog(const Folder,Msg:string);
var F:TFileStream; S:string; FN:string;
begin FN:=Path(Folder,'scan.log'); if FileExists(FN) then F:=TFileStream.Create(FN,fmOpenWrite or fmShareDenyNone) else F:=TFileStream.Create(FN,fmCreate or fmShareDenyNone);
  try F.Seek(0,soEnd); S:=FormatDateTime('hh:nn:ss',Now)+' '+Msg+LineEnding; F.WriteBuffer(S[1],Length(S)); finally F.Free; end;
end;
procedure SaveJSON(const FN:string; O:TJSONObject);
var F:TFileStream; S:string;
begin
  if FileExists(FN) then raise Exception.Create('Arquivo existente: '+FN);
  F:=TFileStream.Create(FN,fmCreate);
  try S:=O.FormatJSON; F.WriteBuffer(S[1],Length(S)); finally F.Free; end;
end;
procedure SaveSettings(const Folder:string; const Settings:TScanSettings);
var O:TJSONObject; S:TAIRGBDScan;
begin
  if DirectoryExists(Folder) or FileExists(Folder) then raise Exception.Create('Escolha uma pasta nova');
  S:=TAIRGBDScan.Create(nil);
  try S.Configure(Settings.Cal,Settings.Direction); finally S.Free; end;
  if (Settings.DeviceIndex<0) or (Settings.DeviceIndex>15) or IsNan(Settings.VoxelMM) or IsInfinite(Settings.VoxelMM) or
     (Settings.VoxelMM<2) or (Settings.VoxelMM>30) or not Settings.MarkerConfirmed then raise Exception.Create('Configuração inválida ou referência única não confirmada');
  if not ForceDirectories(Folder) then raise Exception.Create('Nao foi possivel criar pasta');
  O:=TJSONObject.Create;
  try
    O.Add('format','MultiScan3D'); O.Add('version',1); O.Add('device',Settings.DeviceIndex); O.Add('direction',Settings.Direction);
    O.Add('fx',Settings.Cal.FX); O.Add('fy',Settings.Cal.FY); O.Add('cx',Settings.Cal.CX); O.Add('cy',Settings.Cal.CY);
    O.Add('axis_x_mm',Settings.Cal.AxisX); O.Add('axis_y_mm',Settings.Cal.AxisY); O.Add('axis_z_mm',Settings.Cal.AxisZ);
    O.Add('min_mm',Settings.Cal.MinMM); O.Add('max_mm',Settings.Cal.MaxMM); O.Add('delta_mm',Settings.Cal.DeltaMM);
    O.Add('voxel_mm',Settings.VoxelMM); O.Add('marker_confirmed',Settings.MarkerConfirmed);
    SaveJSON(Path(Folder,'projeto.mscan'),O);
  finally O.Free; end;
end;
function LoadSettings(const Folder:string):TScanSettings;
var L:TStringList; J:TJSONData; O:TJSONObject; S:TAIRGBDScan;
begin
  Result:=Default(TScanSettings); L:=TStringList.Create; J:=nil;
  try L.LoadFromFile(Path(Folder,'projeto.mscan')); J:=GetJSON(L.Text);
    if not (J is TJSONObject) then raise Exception.Create('Projeto invalido'); O:=TJSONObject(J);
    if (O.Get('format','')<>'MultiScan3D') or (O.Get('version',0)<>1) then raise Exception.Create('Versao do projeto invalida');
    Result.DeviceIndex:=O.Get('device',-1); Result.Direction:=O.Get('direction',0);
    Result.Cal.FX:=O.Get('fx',0.0); Result.Cal.FY:=O.Get('fy',0.0); Result.Cal.CX:=O.Get('cx',-1.0); Result.Cal.CY:=O.Get('cy',-1.0);
    Result.Cal.AxisX:=O.Get('axis_x_mm',0.0); Result.Cal.AxisY:=O.Get('axis_y_mm',0.0); Result.Cal.AxisZ:=O.Get('axis_z_mm',0.0);
    if (O.Get('min_mm',0)<800) or (O.Get('max_mm',0)>1200) or (O.Get('max_mm',0)<=O.Get('min_mm',0)) or
      (O.Get('delta_mm',0)<5) or (O.Get('delta_mm',0)>100) then raise Exception.Create('Faixa invalida');
    Result.Cal.MinMM:=O.Get('min_mm',0); Result.Cal.MaxMM:=O.Get('max_mm',0); Result.Cal.DeltaMM:=O.Get('delta_mm',0);
    Result.VoxelMM:=O.Get('voxel_mm',0.0); Result.MarkerConfirmed:=O.Get('marker_confirmed',False);
    if (Result.DeviceIndex<0) or (Result.DeviceIndex>15) or IsNan(Result.VoxelMM) or IsInfinite(Result.VoxelMM) or
      (Result.VoxelMM<2) or (Result.VoxelMM>30) or not Result.MarkerConfirmed then raise Exception.Create('Configuracao invalida');
    S:=TAIRGBDScan.Create(nil); try S.Configure(Result.Cal,Result.Direction); finally S.Free; end;
  finally J.Free; L.Free; end;
end;
procedure CaptureBackground(const Folder:string; const Settings:TScanSettings);
var K:TAIKinect360; A,B,C:TScanFrame; I:Integer; P,Q,R:Word;
begin
  if FileExists(Path(Folder,'fundo.rgbd')) then raise Exception.Create('Fundo existente');
  K:=TAIKinect360.Create(nil); A:=nil; B:=nil; C:=nil;
  try
    JobLog(Folder,'Capturando fundo vazio (3 frames)');
    A:=K.Capture(Settings.DeviceIndex); B:=K.Capture(Settings.DeviceIndex); C:=K.Capture(Settings.DeviceIndex);
    for I:=0 to High(C.Depth) do begin P:=A.Depth[I]; Q:=B.Depth[I]; R:=C.Depth[I]; C.Depth[I]:=P+Q+R-Min(P,Min(Q,R))-Max(P,Max(Q,R)); end;
    C.SaveRaw(Path(Folder,'fundo.rgbd')); JobLog(Folder,'Fundo gravado. Coloque a peca e inicie a rotacao.');
  finally A.Free; B.Free; C.Free; K.Free; end;
end;
procedure CaptureScan(const Folder:string; const Settings:TScanSettings);
var S:TAIRGBDScan; K:TAIKinect360; F,B:TScanFrame; M:TScanMesh; Start,T:QWord; N,I:Integer;
    Done:Boolean; O:TJSONObject; CSV:TStringList; Mean:Double;
begin
  if DirectoryExists(Path(Folder,'capturas')) or FileExists(Path(Folder,'resultado.json')) then raise Exception.Create('Scan ja iniciado; use novo projeto');
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); S:=TAIRGBDScan.Create(nil); K:=TAIKinect360.Create(nil);
  CSV:=TStringList.Create; CSV.Add('frame;timestamp_ms;distancia_mm;esquerda;centro;direita'); M:=nil;
  try
    S.Configure(Settings.Cal,Settings.Direction); S.SetBackground(B); B:=nil;
    if not CreateDir(Path(Folder,'capturas')) then raise Exception.Create('Falha ao criar pasta de capturas');
    for I:=5 downto 1 do begin JobLog(Folder,'Inicio em '+IntToStr(I)+' s...'); Sleep(1000); end;
    JobLog(Folder,'Capturando RGB-D; estimando a velocidade e retorno visual inicial');
    Start:=GetTickCount64; N:=0; Done:=False; Mean:=0;
    repeat
      T:=GetTickCount64; F:=K.Capture(Settings.DeviceIndex);
      try
        try Done:=S.AddFrame(F);
        except F.SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N]))); raise; end;
        F:=nil;
        S.Frame(N).SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N])));
        with S.Frame(N) do begin Mean:=Mean+DistanceMM;
          CSV.Add(IntToStr(N)+';'+IntToStr(StampMS)+';'+FloatToStr(DistanceMM)+';'+IntToStr(Profile[0])+';'+IntToStr(Profile[1])+';'+IntToStr(Profile[2]));
        end;
        Inc(N); if N mod 5=0 then JobLog(Folder,Format('%d frames; distancia %.1f mm',[N,S.Frame(N-1).DistanceMM]));
      finally F.Free; end;
      if not Done and (GetTickCount64-T<200) then Sleep(200-(GetTickCount64-T));
    until Done or (N>=240) or (GetTickCount64-Start>45000);
    K.Close;
    if not Done then raise Exception.Create('Nao foi detectada uma volta completa; confira marcador e velocidade');
    JobLog(Folder,Format('Periodo estimado %.3f s; RPM %.3f; %d frames',[S.PeriodSeconds,S.RPM,N]));
    JobLog(Folder,'Reconstruindo casco estimado na CPU...');
    M:=S.BuildMesh(Settings.VoxelMM); M.ExportAll(Folder); S.ExportPoints(Path(Folder,'pontos.ply'));
    O:=TJSONObject.Create;
    try O.Add('format','MultiScan3D.Result'); O.Add('version',1); O.Add('status','estimativa');
      O.Add('period_s',S.PeriodSeconds); O.Add('rpm',S.RPM); O.Add('frames',N); O.Add('distance_mean_mm',Mean/N);
      O.Add('volume_mm3',M.VolumeMM3); O.Add('voxel_mm',M.VoxelMM); O.Add('triangles',M.Count*2); O.Add('unknown_color_faces',M.UnknownFaces);
      O.Add('limitations','Rotacao aproximadamente constante e referencia unica; casco visual estimado; superficies nao observadas podem ser inferidas. Nao e medicao certificada.');
      SaveJSON(Path(Folder,'resultado.json'),O);
    finally O.Free; end;
    JobLog(Folder,'Concluido: modelo.stl, modelo.obj, modelo.mtl, textura.bmp, modelo.ply, pontos.ply, resultado.json');
  finally
    if CSV.Count>1 then CSV.SaveToFile(Path(Folder,'perfis.csv'));
    CSV.Free; M.Free; K.Free; S.Free; B.Free;
  end;
end;
function RunScanCommand(out ExitCode:Integer):Boolean;
var Cmd,Folder:string; Settings:TScanSettings;
begin
  Cmd:=ParamStr(1); Result:=(Cmd='--background') or (Cmd='--scan') or (Cmd='--probe'); ExitCode:=2;
  if not Result then Exit;
  if Cmd='--probe' then begin try Writeln(TAIKinect360.DeviceCount); ExitCode:=0; except on E:Exception do Writeln(StdErr,E.Message); end; Exit; end;
  if ParamCount<>2 then Exit;
  Folder:=ExpandFileName(ParamStr(2));
  try
    Settings:=LoadSettings(Folder);
    if Cmd='--background' then CaptureBackground(Folder,Settings) else CaptureScan(Folder,Settings);
    ExitCode:=0;
  except on E:Exception do begin if DirectoryExists(Folder) then JobLog(Folder,'ERRO: '+E.Message); ExitCode:=1; end; end;
end;
end.