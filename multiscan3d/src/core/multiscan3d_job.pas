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
{ medidas da lente lidas do sensor, gravadas junto do fundo }
procedure SaveLens(const Folder:string; K:TAIKinect360);
var O:TJSONObject; A,B,C,D:Double;
begin
  if not K.DepthLens(A,B,C,D) then Exit;
  O:=TJSONObject.Create;
  try O.Add('fx',A); O.Add('fy',B); O.Add('cx',C); O.Add('cy',D); SaveJSON(Path(Folder,'lente.json'),O); finally O.Free; end;
  JobLog(Folder,Format('Lente lida do sensor: foco %.1f / %.1f, centro %.1f / %.1f px',[A,B,C,D]));
end;
{ calibracao de partida do modo automatico; Source vai para calibracao.json }
procedure StartCalibration(const Folder:string; B:TScanFrame; var Cal:TScanCalibration; out Source:string);
var L:TStringList; J:TJSONData; O:TJSONObject;
begin
  if B.Width=512 then begin Cal.FX:=365.456; Cal.FY:=365.456; Source:='Kinect One v2 nominal depth model; not individual calibration'; end
  else begin Cal.FX:=531.15*B.Width/640; Cal.FY:=531.15*B.Height/480; Source:='Kinect v1 nominal RGB model; not individual calibration'; end;
  Cal.CX:=(B.Width-1)/2; Cal.CY:=(B.Height-1)/2; Cal.AxisZ:=(Cal.MinMM+Cal.MaxMM)/2;
  if FileExists(Path(Folder,'lente.json')) then begin
    L:=TStringList.Create; J:=nil;
    try L.LoadFromFile(Path(Folder,'lente.json')); J:=GetJSON(L.Text);
      if not (J is TJSONObject) then raise Exception.Create('lente.json invalido'); O:=TJSONObject(J);
      if (O.Get('fx',0.0)<=0) or (O.Get('fy',0.0)<=0) then raise Exception.Create('lente.json invalido');
      Cal.FX:=O.Get('fx',0.0); Cal.FY:=O.Get('fy',0.0); Cal.CX:=O.Get('cx',Cal.CX); Cal.CY:=O.Get('cy',Cal.CY);
      Source:='read from the sensor';
    finally J.Free; L.Free; end;
  end;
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
    SaveLens(Folder,K); C.SaveRaw(Path(Folder,'fundo.rgbd')); JobLog(Folder,'Fundo gravado. Coloque a peca e inicie a rotacao.');
  finally A.Free; B.Free; C.Free; K.Free; end;
end;
{ um resultado anterior nunca e apagado: vai para a pasta anterior-<data> }
procedure KeepPrevious(const Folder:string);
const Names:array[0..7] of string=('calibracao.json','resultado.json','modelo.stl','modelo.obj','modelo.mtl','textura.bmp','modelo.ply','pontos.ply');
var Old:string; I:Integer;
begin
  Old:='';
  for I:=0 to High(Names) do if FileExists(Path(Folder,Names[I])) then begin
    if Old='' then begin Old:=Path(Folder,'anterior-'+FormatDateTime('yyyymmdd-hhnnsszzz',Now));
      if not CreateDir(Old) then raise Exception.Create('Falha ao guardar o resultado anterior'); JobLog(Folder,'Resultado anterior guardado em '+ExtractFileName(Old)); end;
    if not RenameFile(Path(Folder,Names[I]),Path(Old,Names[I])) then raise Exception.Create('Falha ao guardar '+Names[I]);
  end;
end;
procedure Reconstruct(const Folder:string; S:TAIRGBDScan; Cal:TScanCalibration; Dir:Integer; Voxel:Double; Automatic:Boolean; Skipped:Integer; const Source:string);
var M:TScanMesh; O:TJSONObject; Mean,FitError:Double; I:Integer;
begin
  M:=nil; Mean:=0; for I:=0 to S.FrameCount-1 do Mean:=Mean+S.Frame(I).DistanceMM;
  try
    JobLog(Folder,Format('Periodo estimado %.3f s; RPM %.3f; %d frames',[S.PeriodSeconds,S.RPM,S.FrameCount]));
    JobLog(Folder,'Reconstruindo casco estimado na CPU...');
    FitError:=0;
    if Automatic then begin
      if not EstimateGeometry(S,Cal,Dir,Voxel,FitError) then
      begin
        if LastGeometryDiag<>'' then
          raise Exception.Create('Eixo/sentido nao identificados com confianca ('+LastGeometryDiag+'). Confira camera nivelada, giro constante e uma peca que nao seja igual de todos os lados.')
        else
          raise Exception.Create('Eixo/sentido nao identificados com confianca. Confira camera nivelada, giro constante e uma peca que nao seja igual de todos os lados.');
      end;
      S.ApplyDetectedGeometry(Cal,Dir); KeepPrevious(Folder);
      O:=TJSONObject.Create;
      try
        O.Add('fx',Cal.FX); O.Add('fy',Cal.FY); O.Add('cx',Cal.CX); O.Add('cy',Cal.CY);
        O.Add('axis_x_mm',Cal.AxisX); O.Add('axis_y_mm',Cal.AxisY); O.Add('axis_z_mm',Cal.AxisZ);
        O.Add('direction',Dir); O.Add('voxel_mm',Voxel); O.Add('fit_error_mm',FitError);
        O.Add('axis_method',LastGeometryMethod); O.Add('intrinsics_source',Source);
        SaveJSON(Path(Folder,'calibracao.json'),O);
      finally O.Free; end;
      JobLog(Folder,Format('Eixo estimado pela '+LastGeometryMethod+': %.1f / %.1f / %.1f mm; erro %.1f mm; sentido %d; voxel %.1f mm',[Cal.AxisX,Cal.AxisY,Cal.AxisZ,FitError,Dir,Voxel]));
    end;
    JobLog(Folder,'Gerando malha 3D e exportando STL/OBJ/MTL/BMP/PLY...');
    M:=S.BuildMesh(Voxel); if not Automatic then KeepPrevious(Folder); M.ExportAll(Folder); S.ExportPoints(Path(Folder,'pontos.ply'));
    O:=TJSONObject.Create;
    try O.Add('format','MultiScan3D.Result'); O.Add('version',1); O.Add('status','estimativa');
      O.Add('period_s',S.PeriodSeconds); O.Add('rpm',S.RPM); O.Add('frames',S.FrameCount); O.Add('frames_skipped',Skipped); O.Add('distance_mean_mm',Mean/S.FrameCount);
      O.Add('volume_mm3',M.VolumeMM3); O.Add('voxel_mm',M.VoxelMM); O.Add('triangles',M.Count*2); O.Add('unknown_color_faces',M.UnknownFaces);
      O.Add('limitations','Rotacao aproximadamente constante e referencia unica; casco visual estimado; superficies nao observadas podem ser inferidas. Nao e medicao certificada.');
      SaveJSON(Path(Folder,'resultado.json'),O);
    finally O.Free; end;
    JobLog(Folder,'Concluido: modelo.stl, modelo.obj, modelo.mtl, textura.bmp, modelo.ply, pontos.ply, resultado.json');
  finally M.Free; end;
end;
procedure CaptureScan(const Folder:string; const Settings:TScanSettings);
var S:TAIRGBDScan; K:TAIKinect360; F,B:TScanFrame; Start,T:QWord; N,I,J,CountIdx,MaskPts,Skipped,Empty,Failures:Integer;
    MaskSum:Int64;
    Done:Boolean; CSV:TStringList; Voxel:Double; Cal:TScanCalibration; Dir:Integer; Source:string;
begin
  if DirectoryExists(Path(Folder,'capturas')) or FileExists(Path(Folder,'resultado.json')) then raise Exception.Create('Scan ja iniciado; use novo projeto');
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); S:=TAIRGBDScan.Create(nil); K:=TAIKinect360.Create(nil);
  CSV:=TStringList.Create; CSV.Add('frame;timestamp_ms;distancia_mm;esquerda;centro;direita'); Source:='manual';
  try
    Cal:=Settings.Cal; Dir:=Settings.Direction; Voxel:=Settings.VoxelMM;
    if Settings.Automatic then begin
      StartCalibration(Folder,B,Cal,Source); Dir:=1;
      JobLog(Folder,'Lente: '+Source+'; eixo, sentido e voxel serao calculados.');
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
          { a tela so usa o mais novo }
          DeleteFile(Path(Folder,'contagem-'+Format('%.4d',[CountIdx-2])+'.rgbd'));
        finally F.Free; end;
        if GetTickCount64-T<900 then Sleep(150);
      until GetTickCount64-T>=1000;
      if MaskPts>0 then
        JobLog(Folder,Format('Inicio em %d s... (peca detectada: %.0f mm, %d px)',[I,MaskSum/MaskPts,MaskPts]))
      else
        JobLog(Folder,Format('Inicio em %d s... (nenhuma peca na faixa %d-%d mm)',[I,Cal.MinMM,Cal.MaxMM]));
    end;
    JobLog(Folder,'Capturando RGB-D; estimando a velocidade e retorno visual inicial');
    Start:=GetTickCount64; N:=0; Done:=False;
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
        with S.Frame(N) do begin
          CSV.Add(IntToStr(N)+';'+IntToStr(StampMS)+';'+FloatToStr(DistanceMM)+';'+IntToStr(Profile[0])+';'+IntToStr(Profile[1])+';'+IntToStr(Profile[2]));
        end;
        Inc(N);
        if N=1 then for I:=CountIdx-1 to CountIdx do DeleteFile(Path(Folder,'contagem-'+Format('%.4d',[I])+'.rgbd'));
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
    Reconstruct(Folder,S,Cal,Dir,Voxel,Settings.Automatic,Skipped,Source);
  finally
    if CSV.Count>1 then CSV.SaveToFile(Path(Folder,'perfis.csv'));
    CSV.Free; K.Free; S.Free; B.Free;
  end;
end;
{ refaz eixo e malha com os quadros ja gravados; nao abre o Kinect }
procedure RecalculateScan(const Folder:string; const Settings:TScanSettings);
var S:TAIRGBDScan; B,F:TScanFrame; Cal:TScanCalibration; Dir,I,Skipped:Integer; Done:Boolean; FN,Source:string; R:TSearchRec;
begin
  if not FileExists(Path(Folder,'fundo.rgbd')) or not FileExists(Path(Folder,'capturas'+PathDelim+'frame-0000.rgbd')) then raise Exception.Create('Este scan nao tem quadros gravados para recalcular');
  JobLog(Folder,'Recalculando com os quadros gravados; o Kinect nao e usado');
  Cal:=Settings.Cal; Dir:=Settings.Direction; Source:='manual'; Skipped:=0; Done:=False; I:=0;
  if FindFirst(Path(Folder,'capturas'+PathDelim+'descartado-*.rgbd'),faAnyFile,R)=0 then repeat Inc(Skipped) until FindNext(R)<>0;
  FindClose(R);
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); S:=TAIRGBDScan.Create(nil);
  try
    if Settings.Automatic then begin StartCalibration(Folder,B,Cal,Source); Dir:=1; end;
    S.Configure(Cal,Dir); S.SetBackground(B); B:=nil;
    while not Done and (I<240) do begin
      FN:=Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[I])); if not FileExists(FN) then Break;
      F:=TScanFrame.LoadRaw(FN);
      try
        try Done:=S.AddFrame(F); F:=nil;
        except on E:EScanEmptyFrame do begin Inc(Skipped); JobLog(Folder,ExtractFileName(FN)+' sem a peca, ignorado'); end; end;
      finally F.Free; end;
      Inc(I);
    end;
    if not Done then Done:=S.FinishTurn;
    if not Done then raise Exception.Create('Os quadros gravados nao completam uma volta; faca um novo scan');
    Reconstruct(Folder,S,Cal,Dir,Settings.VoxelMM,Settings.Automatic,Skipped,Source);
  finally S.Free; B.Free; end;
end;
procedure CapturePreview(const Folder:string; Index:Integer; const BackgroundFolder:string);
var K:TAIKinect360; F,B:TScanFrame; N:Integer; FN:string; S:TAIRGBDScan; C:TScanCalibration; Settings:TScanSettings; Source:string;
begin K:=TAIKinect360.Create(nil); N:=0; S:=nil; B:=nil;
  try
    if BackgroundFolder<>'' then begin Settings:=LoadSettings(BackgroundFolder);
      B:=TScanFrame.LoadRaw(Path(BackgroundFolder,'fundo.rgbd'));
      C:=Settings.Cal; StartCalibration(BackgroundFolder,B,C,Source);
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
  Cmd:=ParamStr(1); Result:=(Cmd='--background') or (Cmd='--scan') or (Cmd='--recalc') or (Cmd='--probe') or (Cmd='--preview'); ExitCode:=2;
  if not Result then Exit;
  if Cmd='--probe' then begin try Writeln(TAIKinect360.DeviceCount); ExitCode:=0; except on E:Exception do Writeln(StdErr,E.Message); end; Exit; end;
  if Cmd='--preview' then begin if (ParamCount<3) or (ParamCount>4) then Exit; Folder:=ExpandFileName(ParamStr(2)); try CapturePreview(Folder,StrToInt(ParamStr(3)),ParamStr(4)); ExitCode:=0; except on E:Exception do begin JobLog(Folder,E.Message); ExitCode:=1; end; end; Exit; end;
  if ParamCount<>2 then Exit;
  Folder:=ExpandFileName(ParamStr(2));
  try
    Settings:=LoadSettings(Folder);
    if Cmd='--background' then CaptureBackground(Folder,Settings) else if Cmd='--recalc' then RecalculateScan(Folder,Settings) else CaptureScan(Folder,Settings);
    ExitCode:=0;
  except on E:Exception do begin if DirectoryExists(Folder) then JobLog(Folder,'ERRO: '+E.Message); ExitCode:=1; end; end;
end;
end.