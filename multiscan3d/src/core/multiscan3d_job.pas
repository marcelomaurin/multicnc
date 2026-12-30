unit multiscan3d_job;
{$mode objfpc}{$H+}
interface
uses Classes,SysUtils,airgbdscan;
type
  TScanSettings=record
    DeviceIndex,Direction:Integer;
    Cal:TScanCalibration;
    VoxelMM:Double;
    MarkerConfirmed,Automatic:Boolean;
  end;
procedure SaveSettings(const Folder:string; const Settings:TScanSettings);
function LoadSettings(const Folder:string):TScanSettings;
function RunScanCommand(out ExitCode:Integer):Boolean;
procedure JobLog(const Folder,Msg:string);
implementation
uses Math,fpjson,jsonparser,aikinect360,multiscan3d_autocal;
const
  MAX_EMPTY = 10;   { quadros seguidos sem a peca antes de desistir }
  MAX_FAILURES = 3; { falhas seguidas do sensor antes de desistir }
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
  if not Settings.Automatic then begin S:=TAIRGBDScan.Create(nil); try S.Configure(Settings.Cal,Settings.Direction); finally S.Free; end; end;
  if (Settings.DeviceIndex<0) or (Settings.DeviceIndex>15) or IsNan(Settings.VoxelMM) or IsInfinite(Settings.VoxelMM) or
     (not Settings.Automatic and ((Settings.VoxelMM<2) or (Settings.VoxelMM>30) or not Settings.MarkerConfirmed)) or (Settings.Cal.MinMM<200) or (Settings.Cal.MaxMM>1200) or (Settings.Cal.MaxMM<=Settings.Cal.MinMM) then raise Exception.Create('Configuração inválida ou referência única não confirmada');
  if not ForceDirectories(Folder) then raise Exception.Create('Nao foi possivel criar pasta');
  O:=TJSONObject.Create;
  try
    O.Add('format','MultiScan3D'); O.Add('version',1); O.Add('automatic',Settings.Automatic); O.Add('device',Settings.DeviceIndex); O.Add('direction',Settings.Direction);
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
    Result.Automatic:=O.Get('automatic',False); Result.DeviceIndex:=O.Get('device',-1); Result.Direction:=O.Get('direction',0);
    Result.Cal.FX:=O.Get('fx',0.0); Result.Cal.FY:=O.Get('fy',0.0); Result.Cal.CX:=O.Get('cx',-1.0); Result.Cal.CY:=O.Get('cy',-1.0);
    Result.Cal.AxisX:=O.Get('axis_x_mm',0.0); Result.Cal.AxisY:=O.Get('axis_y_mm',0.0); Result.Cal.AxisZ:=O.Get('axis_z_mm',0.0);
    if (O.Get('min_mm',0)<200) or (O.Get('max_mm',0)>1200) or (O.Get('max_mm',0)<=O.Get('min_mm',0)) or
      (O.Get('delta_mm',0)<5) or (O.Get('delta_mm',0)>100) then raise Exception.Create('Faixa invalida');
    Result.Cal.MinMM:=O.Get('min_mm',0); Result.Cal.MaxMM:=O.Get('max_mm',0); Result.Cal.DeltaMM:=O.Get('delta_mm',0);
    Result.VoxelMM:=O.Get('voxel_mm',0.0); Result.MarkerConfirmed:=O.Get('marker_confirmed',False);
    if (Result.DeviceIndex<0) or (Result.DeviceIndex>15) or IsNan(Result.VoxelMM) or IsInfinite(Result.VoxelMM) or
      (not Result.Automatic and ((Result.VoxelMM<2) or (Result.VoxelMM>30) or not Result.MarkerConfirmed)) then raise Exception.Create('Configuracao invalida');
    if not Result.Automatic then begin S:=TAIRGBDScan.Create(nil); try S.Configure(Result.Cal,Result.Direction); finally S.Free; end; end;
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
var S:TAIRGBDScan; K:TAIKinect360; F,B:TScanFrame; M:TScanMesh; Start,T:QWord; N,I,J,CountIdx,MaskPts,Skipped,Empty,Failures:Integer;
    MaskSum:Int64;
    Done:Boolean; O:TJSONObject; CSV:TStringList; Mean,Voxel,FitError:Double; Cal:TScanCalibration; Dir:Integer;
begin
  if DirectoryExists(Path(Folder,'capturas')) or FileExists(Path(Folder,'resultado.json')) then raise Exception.Create('Scan ja iniciado; use novo projeto');
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); S:=TAIRGBDScan.Create(nil); K:=TAIKinect360.Create(nil);
  CSV:=TStringList.Create; CSV.Add('frame;timestamp_ms;distancia_mm;esquerda;centro;direita'); M:=nil;
  try
    Cal:=Settings.Cal; Dir:=Settings.Direction; Voxel:=Settings.VoxelMM;
    if Settings.Automatic then begin
      { Registered RGB-D uses the Kinect v1 nominal colour-camera model;
        these are initial estimates, not individual camera calibration. }
      if (B.Width=512) and (B.Height=424) then begin
        Cal.FX:=365.456; Cal.FY:=365.456;
        JobLog(Folder,'Intrinsecos nominais Kinect One v2 (estimativa); eixo, sentido e voxel serao calculados.');
      end else begin
        Cal.FX:=531.15*B.Width/640; Cal.FY:=531.15*B.Height/480;
        JobLog(Folder,'Intrinsecos nominais Kinect v1 (estimativa); eixo, sentido e voxel serao calculados.');
      end;
      Cal.CX:=(B.Width-1)/2; Cal.CY:=(B.Height-1)/2;
      Cal.AxisZ:=(Cal.MinMM+Cal.MaxMM)/2; Dir:=1;
    end;
    S.Configure(Cal,Dir); S.SetBackground(B); B:=nil;
    if not CreateDir(Path(Folder,'capturas')) then raise Exception.Create('Falha ao criar pasta de capturas');
    JobLog(Folder,'Preparando Kinect para contagem regressiva...');
    F:=K.Capture(Settings.DeviceIndex); F.Free;
    CountIdx:=0;
    for I:=5 downto 1 do begin
      T:=GetTickCount64;
      MaskPts:=0; MaskSum:=0;
      repeat
        F:=K.Capture(Settings.DeviceIndex);
        try
          S.Segment(F);
          MaskPts:=0; MaskSum:=0;
          for J:=0 to High(F.Mask) do if F.Mask[J]<>0 then begin Inc(MaskPts); Inc(MaskSum,F.Depth[J]); end;
          Inc(CountIdx);
          F.SaveRaw(Path(Folder,'contagem-'+Format('%.4d',[CountIdx])+'.rgbd'));
        finally F.Free; end;
        if GetTickCount64-T<900 then Sleep(150);
      until GetTickCount64-T>=1000;
      if MaskPts>0 then
        JobLog(Folder,Format('Inicio em %d s... (peca detectada: %.0f mm, %d px)',[I,MaskSum/MaskPts,MaskPts]))
      else
        JobLog(Folder,Format('Inicio em %d s... (nenhuma peca na faixa %d-%d mm)',[I,Cal.MinMM,Cal.MaxMM]));
    end;
    JobLog(Folder,'Capturando RGB-D; estimando a velocidade e retorno visual inicial');
    Start:=GetTickCount64; N:=0; Done:=False; Mean:=0;
    Skipped:=0; Empty:=0; Failures:=0;
    repeat
      T:=GetTickCount64; F:=nil;
      try F:=K.Capture(Settings.DeviceIndex); Failures:=0;
      except on E:Exception do begin
        Inc(Failures); Inc(Skipped); JobLog(Folder,'Falha do sensor num quadro; seguindo: '+E.Message);
        if Failures>=MAX_FAILURES then raise; Sleep(100); Continue; end;
      end;
      try
        try Done:=S.AddFrame(F); Empty:=0;
        except
          on E:EScanEmptyFrame do begin
            Inc(Empty); Inc(Skipped);
            F.SaveRaw(Path(Folder,'capturas'+PathDelim+Format('descartado-%.4d.rgbd',[Skipped])));
            JobLog(Folder,Format('Quadro sem a peca, descartado (%d seguidos): %s',[Empty,E.Message]));
            if Empty>=MAX_EMPTY then raise; Sleep(150); Continue; end;
          else F.SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N]))); raise; end;
        F:=nil;
        S.Frame(N).SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N])));
        with S.Frame(N) do begin Mean:=Mean+DistanceMM;
          CSV.Add(IntToStr(N)+';'+IntToStr(StampMS)+';'+FloatToStr(DistanceMM)+';'+IntToStr(Profile[0])+';'+IntToStr(Profile[1])+';'+IntToStr(Profile[2]));
        end;
        Inc(N);
        if (N=1) or (N mod 5=0) or Done then
          with S.Frame(N-1) do
            JobLog(Folder,Format('Frame %d (%.1f s) | dist=%.1f mm | perfis E=%d C=%d D=%d',[N,(GetTickCount64-Start)/1000.0,DistanceMM,Profile[0],Profile[1],Profile[2]]));
      finally F.Free; end;
      if not Done and (GetTickCount64-T<200) then Sleep(200-(GetTickCount64-T));
    until Done or (N>=240) or (GetTickCount64-Start>45000);
    if not Done then Done:=S.FinishTurn;
    if Done then
      JobLog(Folder,Format('Volta completa detectada em %d frames, %d descartados (%.1f s). Encerrando Kinect...',[N,Skipped,(GetTickCount64-Start)/1000.0]))
    else
      JobLog(Folder,Format('Limite de captura atingido (%d frames, %.1f s). Encerrando Kinect...',[N,(GetTickCount64-Start)/1000.0]));
    K.Close;
    JobLog(Folder,'Kinect encerrado.');
    if not Done then raise Exception.Create('Nao foi detectada uma volta completa; confira marcador e velocidade');
    JobLog(Folder,Format('Periodo estimado %.3f s; RPM %.3f; %d frames',[S.PeriodSeconds,S.RPM,N]));
    JobLog(Folder,'Reconstruindo casco estimado na CPU...');
    FitError:=0;
    if Settings.Automatic then begin
      if not EstimateGeometry(S,Cal,Dir,Voxel,FitError) then
      begin
        if LastGeometryDiag<>'' then
          raise Exception.Create('Eixo/sentido nao identificados com confianca ('+LastGeometryDiag+'). Confira camera nivelada, giro constante e uma peca que nao seja igual de todos os lados.')
        else
          raise Exception.Create('Eixo/sentido nao identificados com confianca. Confira camera nivelada, giro constante e uma peca que nao seja igual de todos os lados.');
      end;
      S.ApplyDetectedGeometry(Cal,Dir);
      O:=TJSONObject.Create;
      try
        O.Add('fx',Cal.FX); O.Add('fy',Cal.FY); O.Add('cx',Cal.CX); O.Add('cy',Cal.CY);
        O.Add('axis_x_mm',Cal.AxisX); O.Add('axis_y_mm',Cal.AxisY); O.Add('axis_z_mm',Cal.AxisZ);
        O.Add('direction',Dir); O.Add('voxel_mm',Voxel); O.Add('fit_error_mm',FitError);
        O.Add('axis_method',LastGeometryMethod);
        if S.Frame(0).Width=512 then O.Add('intrinsics_source','Kinect One v2 nominal depth model; not individual calibration')
        else O.Add('intrinsics_source','Kinect v1 nominal RGB model; not individual calibration');
        SaveJSON(Path(Folder,'calibracao.json'),O);
      finally O.Free; end;
      JobLog(Folder,Format('Eixo estimado pela '+LastGeometryMethod+': %.1f / %.1f / %.1f mm; erro %.1f mm; sentido %d; voxel %.1f mm',[Cal.AxisX,Cal.AxisY,Cal.AxisZ,FitError,Dir,Voxel]));
    end;
    JobLog(Folder,'Gerando malha 3D e exportando STL/OBJ/MTL/BMP/PLY...');
    M:=S.BuildMesh(Voxel); M.ExportAll(Folder); S.ExportPoints(Path(Folder,'pontos.ply'));
    O:=TJSONObject.Create;
    try O.Add('format','MultiScan3D.Result'); O.Add('version',1); O.Add('status','estimativa');
      O.Add('period_s',S.PeriodSeconds); O.Add('rpm',S.RPM); O.Add('frames',N); O.Add('frames_skipped',Skipped); O.Add('distance_mean_mm',Mean/N);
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
procedure CapturePreview(const Folder:string; Index:Integer; const BackgroundFolder:string);
var K:TAIKinect360; F,B:TScanFrame; N:Integer; FN:string; S:TAIRGBDScan; C:TScanCalibration; Settings:TScanSettings;
begin K:=TAIKinect360.Create(nil); N:=0; S:=nil; B:=nil;
  try
    if BackgroundFolder<>'' then begin Settings:=LoadSettings(BackgroundFolder);
      B:=TScanFrame.LoadRaw(Path(BackgroundFolder,'fundo.rgbd'));
      C:=Settings.Cal;
      if (B.Width=512) and (B.Height=424) then begin C.FX:=365.456; C.FY:=365.456; end
      else begin C.FX:=531.15*B.Width/640; C.FY:=531.15*B.Height/480; end;
      C.CX:=(B.Width-1)/2; C.CY:=(B.Height-1)/2; C.AxisZ:=(C.MinMM+C.MaxMM)/2;
      S:=TAIRGBDScan.Create(nil); S.Configure(C,1); S.SetBackground(B); B:=nil;
    end;
    while not FileExists(Path(Folder,'stop')) do begin F:=K.Capture(Index);
      try if S<>nil then S.Segment(F); FN:=Path(Folder,Format('live-%.8d.rgbd',[N])); F.SaveRaw(FN+'.tmp');
        if not RenameFile(FN+'.tmp',FN) then raise Exception.Create('Falha ao publicar previa');
      finally F.Free; end;
      if N>=4 then DeleteFile(Path(Folder,Format('live-%.8d.rgbd',[N-4])));
      Inc(N); Sleep(30);
    end;
  finally S.Free; B.Free; K.Free; end;
end;
function RunScanCommand(out ExitCode:Integer):Boolean;
var Cmd,Folder:string; Settings:TScanSettings;
begin
  Cmd:=ParamStr(1); Result:=(Cmd='--background') or (Cmd='--scan') or (Cmd='--probe') or (Cmd='--preview'); ExitCode:=2;
  if not Result then Exit;
  if Cmd='--probe' then begin try Writeln(TAIKinect360.DeviceCount); ExitCode:=0; except on E:Exception do Writeln(StdErr,E.Message); end; Exit; end;
  if Cmd='--preview' then begin if (ParamCount<3) or (ParamCount>4) then Exit; Folder:=ExpandFileName(ParamStr(2)); try CapturePreview(Folder,StrToInt(ParamStr(3)),ParamStr(4)); ExitCode:=0; except on E:Exception do begin JobLog(Folder,E.Message); ExitCode:=1; end; end; Exit; end;
  if ParamCount<>2 then Exit;
  Folder:=ExpandFileName(ParamStr(2));
  try
    Settings:=LoadSettings(Folder);
    if Cmd='--background' then CaptureBackground(Folder,Settings) else CaptureScan(Folder,Settings);
    ExitCode:=0;
  except on E:Exception do begin if DirectoryExists(Folder) then JobLog(Folder,'ERRO: '+E.Message); ExitCode:=1; end; end;
end;
end.