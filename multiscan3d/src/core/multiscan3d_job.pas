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
    HandTurn:Boolean; { mesa girada a mao, parando em cada posicao; precisa da fita }
  end;
procedure SaveSettings(const Folder:string; const Settings:TScanSettings);
function LoadSettings(const Folder:string):TScanSettings;
function RunScanCommand(out ExitCode:Integer):Boolean;
procedure JobLog(const Folder,Msg:string);
implementation
uses Math,fpjson,jsonparser,aikinect360,multiscan3d_autocal,multiscan3d_tape,multiscan3d_frames,multiscan3d_surface,multiscan3d_simplify;
const
  MAX_EMPTY = 10;   { quadros seguidos sem a peca antes de desistir }
  MAX_FAILURES = 3; { falhas seguidas do sensor antes de desistir }
function Path(const Folder,Name:string):string; begin Result:=IncludeTrailingPathDelimiter(Folder)+Name; end;
procedure CheckCancelled(const Folder:string);
begin
  if FileExists(Path(Folder,'stop.request')) then raise Exception.Create('Captura cancelada pelo usuário');
end;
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
  if not ForceDirectories(Folder) then raise Exception.Create('Não foi possível criar pasta');
  O:=TJSONObject.Create;
  try
    O.Add('format','MultiScan3D'); O.Add('version',1); O.Add('automatic',Settings.Automatic); O.Add('hand_turn',Settings.HandTurn); O.Add('device',Settings.DeviceIndex); O.Add('direction',Settings.Direction);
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
    if not (J is TJSONObject) then raise Exception.Create('Projeto inválido'); O:=TJSONObject(J);
    if (O.Get('format','')<>'MultiScan3D') or (O.Get('version',0)<>1) then raise Exception.Create('Versão do projeto inválida');
    Result.Automatic:=O.Get('automatic',False); Result.HandTurn:=O.Get('hand_turn',False); Result.DeviceIndex:=O.Get('device',-1); Result.Direction:=O.Get('direction',0);
    Result.Cal.FX:=O.Get('fx',0.0); Result.Cal.FY:=O.Get('fy',0.0); Result.Cal.CX:=O.Get('cx',-1.0); Result.Cal.CY:=O.Get('cy',-1.0);
    Result.Cal.AxisX:=O.Get('axis_x_mm',0.0); Result.Cal.AxisY:=O.Get('axis_y_mm',0.0); Result.Cal.AxisZ:=O.Get('axis_z_mm',0.0);
    if (O.Get('min_mm',0)<200) or (O.Get('max_mm',0)>1200) or (O.Get('max_mm',0)<=O.Get('min_mm',0)) or
      (O.Get('delta_mm',0)<5) or (O.Get('delta_mm',0)>100) then raise Exception.Create('Faixa inválida');
    Result.Cal.MinMM:=O.Get('min_mm',0); Result.Cal.MaxMM:=O.Get('max_mm',0); Result.Cal.DeltaMM:=O.Get('delta_mm',0);
    Result.VoxelMM:=O.Get('voxel_mm',0.0); Result.MarkerConfirmed:=O.Get('marker_confirmed',False);
    if (Result.DeviceIndex<0) or (Result.DeviceIndex>15) or IsNan(Result.VoxelMM) or IsInfinite(Result.VoxelMM) or
      (not Result.Automatic and ((Result.VoxelMM<2) or (Result.VoxelMM>30) or not Result.MarkerConfirmed)) then raise Exception.Create('Configuração inválida');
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
      if not (J is TJSONObject) then raise Exception.Create('lente.json inválido'); O:=TJSONObject(J);
      if (O.Get('fx',0.0)<=0) or (O.Get('fy',0.0)<=0) then raise Exception.Create('lente.json inválido');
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
    CheckCancelled(Folder); A:=K.Capture(Settings.DeviceIndex);
    CheckCancelled(Folder); B:=K.Capture(Settings.DeviceIndex);
    CheckCancelled(Folder); C:=K.Capture(Settings.DeviceIndex); CheckCancelled(Folder);
    for I:=0 to High(C.Depth) do begin P:=A.Depth[I]; Q:=B.Depth[I]; R:=C.Depth[I]; C.Depth[I]:=P+Q+R-Min(P,Min(Q,R))-Max(P,Max(Q,R)); end;
    SaveLens(Folder,K); C.SaveRaw(Path(Folder,'fundo.rgbd')); JobLog(Folder,'Fundo gravado. Coloque a peça e inicie a rotação.');
  finally A.Free; B.Free; C.Free; K.Free; end;
end;
{ um resultado anterior nunca e apagado: vai para a pasta anterior-<data> }
procedure KeepPrevious(const Folder:string);
const Names:array[0..9] of string=('modelo.mcad','modelo-leve.stl','calibracao.json','resultado.json','modelo.stl','modelo.obj','modelo.mtl','textura.bmp','modelo.ply','pontos.ply');
var Old:string; I:Integer;
begin
  Old:='';
  for I:=0 to High(Names) do if FileExists(Path(Folder,Names[I])) then begin
    if Old='' then begin Old:=Path(Folder,'anterior-'+FormatDateTime('yyyymmdd-hhnnsszzz',Now));
      if not CreateDir(Old) then raise Exception.Create('Falha ao guardar o resultado anterior'); JobLog(Folder,'Resultado anterior guardado em '+ExtractFileName(Old)); end;
    if not RenameFile(Path(Folder,Names[I]),Path(Old,Names[I])) then raise Exception.Create('Falha ao guardar '+Names[I]);
  end;
end;
{ a fita aparece no fundo? Entao ela da o eixo, a faixa e o alto da mesa ja na partida }
function FindTape(const Folder:string; B:TScanFrame; const Cal:TScanCalibration; S:TAIRGBDScan):TTapeTracker;
var Tags:TTapeTags;
begin
  Result:=nil; Tags:=FindTapeTags(B,Cal); if Length(Tags)<2 then begin if Length(Tags)=1 then JobLog(Folder,'Só um marcador da fita foi lido no fundo; seguindo sem a fita'); Exit; end;
  Result:=TTapeTracker.Create(Cal); Result.Add(Tags);
  if not Result.Solve(True) then begin FreeAndNil(Result); JobLog(Folder,'Marcadores vistos, mas não formam uma mesa redonda; seguindo sem a fita'); Exit; end;
  JobLog(Folder,Format('Fita da mesa encontrada: %d marcadores, diâmetro %.0f mm, centro a %.0f mm',[Length(Tags),Result.Radius*2,Result.AxisZ]));
  S.SetTable(Floor(Result.AxisZ-Result.Radius*1.15),Ceil(Result.AxisZ+Result.Radius*1.15),Result.FloorY+3);
  FreeAndNil(Result); Result:=TTapeTracker.Create(Cal);
end;
{ quadros ja guardados + fita: eixo, angulos e separacao da peca. True se deu }
procedure ApplyTape(const Folder:string; S:TAIRGBDScan; T:TTapeTracker; var Cal:TScanCalibration);
var A:array of Double; I:Integer; Gap,Last,First:Double;
  procedure Sort; var I,J:Integer; X:Double; begin for I:=1 to High(A) do begin X:=A[I]; J:=I-1; while (J>=0) and (A[J]>X) do begin A[J+1]:=A[J]; Dec(J); end; A[J+1]:=X; end; end;
begin
  if not T.Solve(True) then raise Exception.Create(Format('A fita da mesa não foi lida com firmeza (erro de %.1f graus); confira se ela está lisa, inteira e bem iluminada',[T.ResidualDeg]));
  SetLength(A,S.FrameCount); for I:=0 to High(A) do if T.HasAngle(I) then A[I]:=T.Angle(I) else A[I]:=0;
  S.SetMeasuredAngles(A); for I:=S.FrameCount-1 downto 0 do if not T.HasAngle(I) then S.DropFrame(I);
  Cal.AxisX:=T.AxisX; Cal.AxisY:=T.FloorY; Cal.AxisZ:=T.AxisZ; S.ApplyDetectedGeometry(Cal,1);
  { 1,5 mm acima do tampo: o degrau do sensor nao pode virar peca }
  S.SetTable(Floor(T.AxisZ-T.Radius*1.15),Ceil(T.AxisZ+T.Radius*1.15),T.FloorY+1.5); S.Resegment;
  if S.FrameCount<12 then raise Exception.Create('Poucas posições com a peça visível sobre a mesa');
  SetLength(A,S.FrameCount); for I:=0 to High(A) do begin A[I]:=S.FrameAngle(I); A[I]:=A[I]-2*Pi*Floor(A[I]/(2*Pi)); end; Sort;
  Gap:=0; First:=A[0]; Last:=First; for I:=1 to High(A) do begin Gap:=Max(Gap,A[I]-Last); Last:=A[I]; end; Gap:=Max(Gap,First+2*Pi-Last);
  JobLog(Folder,Format('Fita: eixo %.1f / %.1f mm, alto da mesa %.1f mm, erro %.2f graus, maior intervalo %.0f graus',[T.AxisX,T.AxisZ,T.FloorY,T.ResidualDeg,RadToDeg(Gap)]));
  if RadToDeg(Gap)>45 then raise Exception.Create(Format('Falta um lado da peça: há um intervalo de %.0f graus sem quadro',[RadToDeg(Gap)]));
end;
function ScanLimits:string;
begin Result:='Modelo estimado; o que o sensor não viu é fechado pelo contorno. Não é medição certificada.'; end;
{ projeto do MultiCAD com a versao leve importada; Y ja esta para cima }
procedure SaveCadProject(const Folder:string);
const Std:array[0..2] of string=('frontal','superior','lateral'); Names:array[0..2] of string=('Plano Frontal','Plano Superior','Plano Lateral');
var O,P:TJSONObject; A:TJSONArray; I:Integer;
  procedure Feature(ID:Integer; const Kind,Name:string; Params:TJSONObject);
  var F:TJSONObject;
  begin F:=TJSONObject.Create; F.Add('id',ID); F.Add('kind',Kind); F.Add('name',Name); F.Add('suppressed',False); F.Add('params',Params); A.Add(F); end;
begin
  O:=TJSONObject.Create;
  try
    O.Add('format','multicad'); O.Add('version',1); O.Add('name','Peça digitalizada'); O.Add('units','mm'); O.Add('material',''); O.Add('next_id',6); O.Add('rollback',-1); A:=TJSONArray.Create; O.Add('features',A);
    for I:=0 to 2 do begin P:=TJSONObject.Create; P.Add('type','standard'); P.Add('std',Std[I]); Feature(I+1,'plane',Names[I],P); end;
    Feature(4,'origin','Origem',TJSONObject.Create);
    P:=TJSONObject.Create; P.Add('file','modelo-leve.stl'); P.Add('z_up',False); Feature(5,'import','Digitalização 3D',P);
    SaveJSON(Path(Folder,'modelo.mcad'),O);
  finally O.Free; end;
end;
procedure SaveModel(const Folder:string; M:TScanMesh);
var Light:TSimpleMesh; N:Integer;
begin
  M.ExportAll(Folder); Light:=WeldMesh(M); N:=Length(Light.T); SimplifyMesh(Light,Max(2000,N div 20),Min(0.5,M.VoxelMM*0.25));
  SaveBinarySTL(Path(Folder,'modelo-leve.stl'),Light); SaveCadProject(Folder); JobLog(Folder,Format('Modelo com %d triângulos; versão leve com %d',[N,Length(Light.T)]));
end;
function FloorPlane:TSurfacePlanes;
begin SetLength(Result,1); Result[0].N:=V3(0,1,0); Result[0].D:=0; end;
{ eixo e angulos de um scan ja em memoria. Tape=nil: pela peca }
procedure FindGeometry(const Folder:string; S:TAIRGBDScan; Tape:TTapeTracker; var Cal:TScanCalibration; var Dir:Integer; Automatic:Boolean; out FitError:Double; out Method:string);
var Voxel:Double; Why:string;
begin
  FitError:=0; Method:='manual';
  if Tape<>nil then begin ApplyTape(Folder,S,Tape,Cal); if S.FrameAngle(S.FrameCount-1)<S.FrameAngle(0) then Dir:=-1 else Dir:=1; Method:='fita'; Exit; end;
  JobLog(Folder,Format('Período estimado %.3f s; RPM %.3f; %d frames',[S.PeriodSeconds,S.RPM,S.FrameCount]));
  if not Automatic then Exit;
  if not EstimateGeometry(S,Cal,Dir,Voxel,FitError) then begin
    Why:=LastGeometryDiag; if Why<>'' then Why:=' ('+Why+')';
    raise Exception.Create('Eixo/sentido não identificados com confiança'+Why+'. Use a fita de marcadores na mesa, ou confira câmera nivelada, giro constante e uma peça que não seja igual de todos os lados.'); end;
  S.ApplyDetectedGeometry(Cal,Dir); Method:=LastGeometryMethod;
end;
procedure Reconstruct(const Folder:string; S:TAIRGBDScan; Tape:TTapeTracker; Cal:TScanCalibration; Dir:Integer; Voxel:Double; Automatic:Boolean; Skipped:Integer; const Source:string);
var M:TScanMesh; V:TSurfaceVolume; Views:TSurfaceViews; O:TJSONObject; Mean,FitError:Double; I:Integer; Method:string;
begin
  M:=nil; V:=nil;
  try
    FindGeometry(Folder,S,Tape,Cal,Dir,Automatic,FitError,Method);
    Mean:=0; for I:=0 to S.FrameCount-1 do Mean:=Mean+S.Frame(I).DistanceMM;
    Views:=ScanViews(S,0); if Automatic then Voxel:=DefaultVoxel(Views);
    JobLog(Folder,'Reconstruindo a superfície na CPU...');
    V:=TSurfaceVolume.Create(Views,FloorPlane,Voxel); JobLog(Folder,'Ajustando a posição de cada vista...'); V.Refine(2); Voxel:=V.VoxelMM;
    JobLog(Folder,Format('Vistas ajustadas: distância média até a superfície %.2f mm',[V.ResidualMM]));
    M:=V.Mesh; KeepPrevious(Folder);
    if Automatic or (Tape<>nil) then begin
      O:=TJSONObject.Create;
      try
        O.Add('fx',Cal.FX); O.Add('fy',Cal.FY); O.Add('cx',Cal.CX); O.Add('cy',Cal.CY);
        O.Add('axis_x_mm',Cal.AxisX); O.Add('axis_y_mm',Cal.AxisY); O.Add('axis_z_mm',Cal.AxisZ);
        O.Add('direction',Dir); O.Add('voxel_mm',Voxel); O.Add('fit_error_mm',FitError);
        O.Add('axis_method',Method); O.Add('intrinsics_source',Source);
        if Tape<>nil then begin O.Add('table_diameter_mm',Tape.Radius*2); O.Add('tape_error_deg',Tape.ResidualDeg); end;
        SaveJSON(Path(Folder,'calibracao.json'),O);
      finally O.Free; end;
      JobLog(Folder,Format('Eixo pela '+Method+': %.1f / %.1f / %.1f mm; voxel %.1f mm',[Cal.AxisX,Cal.AxisY,Cal.AxisZ,Voxel]));
    end;
    JobLog(Folder,'Gerando malha 3D e exportando STL/OBJ/MTL/BMP/PLY...');
    SaveModel(Folder,M); S.ExportPoints(Path(Folder,'pontos.ply'));
    O:=TJSONObject.Create;
    try O.Add('format','MultiScan3D.Result'); O.Add('version',1); O.Add('status','estimativa'); O.Add('angle_source',Method);
      { com a fita o giro pode ser irregular: nao ha periodo }
      if Tape=nil then begin O.Add('period_s',S.PeriodSeconds); O.Add('rpm',S.RPM); end;
      O.Add('frames',S.FrameCount); O.Add('frames_skipped',Skipped); O.Add('distance_mean_mm',Mean/S.FrameCount);
      O.Add('volume_mm3',M.VolumeMM3); O.Add('voxel_mm',M.VoxelMM); O.Add('triangles',M.Count*2); O.Add('unknown_color_faces',M.UnknownFaces);
      O.Add('surface_residual_mm',V.ResidualMM); O.Add('limitations',ScanLimits);
      SaveJSON(Path(Folder,'resultado.json'),O);
    finally O.Free; end;
    JobLog(Folder,'Concluído: modelo.stl, modelo-leve.stl, modelo.mcad, modelo.obj, modelo.mtl, textura.bmp, modelo.ply, pontos.ply, resultado.json');
  finally M.Free; V.Free; end;
end;
{ captura com a fita: o angulo de cada quadro e medido, entao a mesa pode ir devagar,
  mudar de velocidade ou parar. Quadros com a mesa parada sao somados. }
procedure CaptureWithTape(const Folder:string; const Settings:TScanSettings; S:TAIRGBDScan; K:TAIKinect360; T:TTapeTracker; const Cal:TScanCalibration; out Skipped:Integer);
const HAND_FRAMES=6; MAX_SUM=12;
var F,M:TScanFrame; G:TFrameMean; Tags,Base:TTapeTags; Start,T0,Limit,LastNew:QWord; N,Failures,Need:Integer; Done,Told:Boolean; Turn:Double;
  { a mesa esta onde estava? }
  function Same:Boolean;
  var I,J,C:Integer; D:Double;
  begin C:=0; D:=0; for I:=0 to High(Tags) do for J:=0 to High(Base) do if Tags[I].ID=Base[J].ID then begin D:=D+Abs(Tags[I].UL-Base[J].UL)+Abs(Tags[I].UR-Base[J].UR); Inc(C,2); end;
    Result:=(C>0) and (D/C<0.8); end;
  procedure Flush;
  begin
    if G.Count=0 then Exit;
    if G.Count<Need then begin G.Clear; Exit; end;
    M:=G.Mean;
    try
      Tags:=FindTapeTags(M,Cal); if Length(Tags)=0 then begin Inc(Skipped); G.Clear; Exit; end;
      if S.FrameCount>=239 then begin G.Clear; Exit; end;
      if (S.FrameCount>0) and (M.StampMS<=S.Frame(S.FrameCount-1).StampMS) then M.StampMS:=S.Frame(S.FrameCount-1).StampMS+1;
      try S.AddLoose(M); except on E:EScanEmptyFrame do begin Inc(Skipped); M.SaveRaw(Path(Folder,'capturas'+PathDelim+Format('descartado-%.4d.rgbd',[Skipped])));
        JobLog(Folder,'Posição sem a peça sobre a mesa, descartada'); G.Clear; Exit; end; end;
      S.Frame(N).SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N]))); M:=nil; T.Add(Tags); Inc(N); LastNew:=GetTickCount64;
      Turn:=0; if T.Solve(False) then Turn:=T.TurnDegrees;
      if Settings.HandTurn or (N mod 5=1) then JobLog(Folder,Format('Posição %d gravada (%d quadros somados), giro %.0f de 360 graus%s',[N,G.Count,Turn,BoolToStr(Settings.HandTurn,'. Pode girar mais um pouco','')]));
      if Settings.HandTurn then Done:=(Turn>=345) and (N>=12) else Done:=(Turn>=364) and (N>=12);
    finally M.Free; G.Clear; end;
  end;
begin
  Skipped:=0; N:=0; Failures:=0; Done:=False; Told:=False; Turn:=0; G:=TFrameMean.Create; Start:=GetTickCount64; LastNew:=Start;
  if Settings.HandTurn then begin Limit:=900000; Need:=HAND_FRAMES; JobLog(Folder,'Gire a mesa de 10 a 15 graus por vez, pare e tire a mão; cada posição leva uns 2 segundos'); end
  else begin Limit:=120000; Need:=1; end;
  try
    repeat
      CheckCancelled(Folder); T0:=GetTickCount64; F:=nil;
      try F:=K.Capture(Settings.DeviceIndex); Failures:=0;
      except on E:Exception do begin Inc(Failures); Inc(Skipped); JobLog(Folder,'Falha do sensor num quadro; seguindo: '+E.Message); if Failures>=MAX_FAILURES then raise; Sleep(100); Continue; end; end;
      try
        Tags:=FindTapeTags(F,Cal);
        if Length(Tags)=0 then begin Flush; Base:=nil; Told:=False; end
        else begin
          if not Same then begin if not Told then Flush; G.Clear; Told:=False; Base:=Tags; end;
          if not Told then begin G.Add(F); if G.Count>=MAX_SUM then begin Flush; Told:=True; end; end;
        end;
      finally F.Free; end;
      if GetTickCount64-LastNew>60000 then raise Exception.Create('A mesa parou de girar ou a fita saiu da vista do Kinect');
      if not Done and (GetTickCount64-T0<100) then Sleep(100-(GetTickCount64-T0));
    until Done or (S.FrameCount>=239) or (GetTickCount64-Start>Limit);
    if not Done then raise Exception.Create(Format('A volta não foi completada: a mesa girou %.0f graus',[Turn]));
    JobLog(Folder,Format('Volta completa pela fita em %d posições (%.1f s)',[N,(GetTickCount64-Start)/1000]));
  finally G.Free; end;
end;
procedure CaptureScan(const Folder:string; const Settings:TScanSettings);
var S:TAIRGBDScan; K:TAIKinect360; F,B:TScanFrame; Start,T:QWord; N,I,J,CountIdx,MaskPts,Skipped,Empty,Failures:Integer;
    MaskSum:Int64;
    Done:Boolean; CSV:TStringList; Voxel:Double; Cal:TScanCalibration; Dir:Integer; Source:string; Tape:TTapeTracker;
begin
  if DirectoryExists(Path(Folder,'capturas')) or FileExists(Path(Folder,'resultado.json')) then raise Exception.Create('Scan já iniciado; use novo projeto');
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); S:=TAIRGBDScan.Create(nil); K:=TAIKinect360.Create(nil); Tape:=nil;
  CSV:=TStringList.Create; CSV.Add('frame;timestamp_ms;distancia_mm;esquerda;centro;direita'); Source:='manual';
  try
    Cal:=Settings.Cal; Dir:=Settings.Direction; Voxel:=Settings.VoxelMM;
    if Settings.Automatic then begin
      StartCalibration(Folder,B,Cal,Source); Dir:=1;
      JobLog(Folder,'Lente: '+Source+'; eixo, sentido e voxel serão calculados.');
    end;
    S.Configure(Cal,Dir); Tape:=FindTape(Folder,B,Cal,S); S.SetBackground(B); B:=nil;
    if Settings.HandTurn and (Tape=nil) then raise Exception.Create('Para girar a mesa à mão, a fita de marcadores precisa aparecer no fundo; capture o fundo de novo com a mesa e a fita');
    if not CreateDir(Path(Folder,'capturas')) then raise Exception.Create('Falha ao criar pasta de capturas');
    JobLog(Folder,'Preparando Kinect para contagem regressiva...');
    CheckCancelled(Folder); F:=K.Capture(Settings.DeviceIndex); F.Free;
    CountIdx:=0;
    for I:=5 downto 1 do begin
      T:=GetTickCount64;
      MaskPts:=0; MaskSum:=0;
      repeat
        CheckCancelled(Folder); F:=K.Capture(Settings.DeviceIndex);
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
        JobLog(Folder,Format('Início em %d s... (peça detectada: %.0f mm, %d px)',[I,MaskSum/MaskPts,MaskPts]))
      else
        JobLog(Folder,Format('Início em %d s... (nenhuma peça na faixa %d-%d mm)',[I,S.Calibration.MinMM,S.Calibration.MaxMM]));
    end;
    if Tape<>nil then begin
      for I:=CountIdx-1 to CountIdx do DeleteFile(Path(Folder,'contagem-'+Format('%.4d',[I])+'.rgbd'));
      CaptureWithTape(Folder,Settings,S,K,Tape,Cal,Skipped); K.Close; JobLog(Folder,'Kinect encerrado.');
      for I:=0 to S.FrameCount-1 do with S.Frame(I) do CSV.Add(IntToStr(I)+';'+IntToStr(StampMS)+';'+FloatToStr(DistanceMM)+';'+IntToStr(Profile[0])+';'+IntToStr(Profile[1])+';'+IntToStr(Profile[2]));
      Reconstruct(Folder,S,Tape,Cal,Dir,Voxel,Settings.Automatic,Skipped,Source); Exit;
    end;
    JobLog(Folder,'Capturando RGB-D; estimando a velocidade e retorno visual inicial');
    Start:=GetTickCount64; N:=0; Done:=False;
    Skipped:=0; Empty:=0; Failures:=0;
    repeat
      CheckCancelled(Folder); T:=GetTickCount64; F:=nil;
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
            JobLog(Folder,Format('Quadro sem a peça, descartado (%d seguidos): %s',[Empty,E.Message]));
            if Empty>=MAX_EMPTY then raise; Sleep(150); Continue; end;
          else F.SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N]))); raise; end;
        F:=nil;
        S.Frame(N).SaveRaw(Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[N])));
        with S.Frame(N) do begin
          CSV.Add(IntToStr(N)+';'+IntToStr(StampMS)+';'+FloatToStr(DistanceMM)+';'+IntToStr(Profile[0])+';'+IntToStr(Profile[1])+';'+IntToStr(Profile[2]));
        end;
        if S.Frame(N).SyncMS>75 then JobLog(Folder,Format('Aviso: cor e profundidade com %d ms de diferença no quadro %d',[S.Frame(N).SyncMS,N]));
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
    if not Done then raise Exception.Create('Não foi detectada uma volta completa; confira a velocidade do giro ou use a fita na mesa');
    Reconstruct(Folder,S,nil,Cal,Dir,Voxel,Settings.Automatic,Skipped,Source);
  finally
    try K.Free; finally
      try Tape.Free; if CSV.Count>1 then CSV.SaveToFile(Path(Folder,'perfis.csv'));
      finally CSV.Free; S.Free; B.Free; end;
    end;
  end;
end;
{ carrega um scan gravado; o angulo sai da fita, quando ela aparece no fundo }
function LoadScan(const Folder:string; const Settings:TScanSettings; out Tape:TTapeTracker; out Cal:TScanCalibration; out Dir,Skipped:Integer; out Source:string):TAIRGBDScan;
var B,F:TScanFrame; I:Integer; Done:Boolean; FN:string; R:TSearchRec; Tags:TTapeTags;
begin
  if not FileExists(Path(Folder,'fundo.rgbd')) or not FileExists(Path(Folder,'capturas'+PathDelim+'frame-0000.rgbd')) then raise Exception.Create('Este scan não tem quadros gravados para recalcular');
  Cal:=Settings.Cal; Dir:=Settings.Direction; Source:='manual'; Skipped:=0; Done:=False; I:=0; Tape:=nil;
  if FindFirst(Path(Folder,'capturas'+PathDelim+'descartado-*.rgbd'),faAnyFile,R)=0 then repeat Inc(Skipped) until FindNext(R)<>0;
  FindClose(R);
  B:=TScanFrame.LoadRaw(Path(Folder,'fundo.rgbd')); Result:=TAIRGBDScan.Create(nil);
  try
    if Settings.Automatic then begin StartCalibration(Folder,B,Cal,Source); Dir:=1; end;
    Result.Configure(Cal,Dir); Tape:=FindTape(Folder,B,Cal,Result); Result.SetBackground(B); B:=nil;
    while not Done and (I<240) do begin
      FN:=Path(Folder,'capturas'+PathDelim+Format('frame-%.4d.rgbd',[I])); if not FileExists(FN) then Break;
      F:=TScanFrame.LoadRaw(FN);
      try
        try
          if Tape<>nil then begin Tags:=FindTapeTags(F,Cal); Result.AddLoose(F); Tape.Add(Tags); end else Done:=Result.AddFrame(F);
          F:=nil;
        except on E:EScanEmptyFrame do begin Inc(Skipped); JobLog(Folder,ExtractFileName(FN)+' sem a peça, ignorado'); end; end;
      finally F.Free; end;
      Inc(I);
    end;
    if (Tape=nil) and not Done and not Result.FinishTurn then raise Exception.Create('Os quadros gravados não completam uma volta; faça um novo scan');
  except B.Free; Result.Free; FreeAndNil(Tape); raise; end;
end;
{ refaz eixo e malha com os quadros ja gravados; nao abre o Kinect }
procedure RecalculateScan(const Folder:string; const Settings:TScanSettings);
var S:TAIRGBDScan; Tape:TTapeTracker; Cal:TScanCalibration; Dir,Skipped:Integer; Source:string;
begin
  JobLog(Folder,'Recalculando com os quadros gravados; o Kinect não é usado');
  S:=LoadScan(Folder,Settings,Tape,Cal,Dir,Skipped,Source);
  try Reconstruct(Folder,S,Tape,Cal,Dir,Settings.VoxelMM,Settings.Automatic,Skipped,Source); finally S.Free; Tape.Free; end;
end;
{ dois scans da mesma peca em posicoes diferentes (por exemplo, de pe e deitada)
  viram um modelo so, numa pasta nova; os originais ficam como estao }
procedure JoinScans(const FolderA,FolderB,NewFolder:string);
var SA,SB:TAIRGBDScan; TA,TB:TTapeTracker; ST:TScanSettings; V:TSurfaceVolume; VA,VB:TSurfaceViews; Q:TRigid; P:TSurfacePlanes; N:TVec3; M:TScanMesh; O:TJSONObject; I,K:Integer; Err,Amb:Double;
  procedure Load(const Folder:string; Group:Integer; out S:TAIRGBDScan; out T:TTapeTracker; out Views:TSurfaceViews);
  var Cal:TScanCalibration; Dir,Skipped:Integer; Source,Method:string; Fit:Double; W:TSurfaceVolume;
  begin ST:=LoadSettings(Folder); S:=LoadScan(Folder,ST,T,Cal,Dir,Skipped,Source); FindGeometry(NewFolder,S,T,Cal,Dir,ST.Automatic,Fit,Method);
    Views:=ScanViews(S,Group); W:=TSurfaceVolume.Create(Views,FloorPlane,DefaultVoxel(Views)); try W.Refine(2); Views:=Copy(W.Views); finally W.Free; end;
    JobLog(NewFolder,'Carregado: '+ExtractFileName(ExcludeTrailingPathDelimiter(Folder))); end;
begin
  if SameFileName(ExpandFileName(FolderA),ExpandFileName(FolderB)) then raise Exception.Create('Escolha dois scans diferentes');
  ST:=LoadSettings(FolderA); LoadSettings(FolderB); SaveSettings(NewFolder,ST);
  SA:=nil; SB:=nil; TA:=nil; TB:=nil; V:=nil; M:=nil;
  try
    Load(FolderA,0,SA,TA,VA); Load(FolderB,1,SB,TB,VB);
    JobLog(NewFolder,'Procurando como a segunda posição encaixa na primeira...');
    if not AlignScans(VA,VB,FloorPlane,FloorPlane,Q,Err,Amb) then raise Exception.Create(Format('Os dois scans não encaixam (diferença média de %.1f mm); confira se são da mesma peça',[Err]));
    if Amb>0.8 then raise Exception.Create('A peça encaixa quase igual em mais de uma posição; prenda nela algo que a deixe assimétrica e refaça os dois scans');
    JobLog(NewFolder,Format('Posições encaixadas: diferença média de %.1f mm',[Err]));
    K:=Length(VA); SetLength(VA,K+Length(VB)); for I:=0 to High(VB) do begin VA[K+I]:=VB[I]; VA[K+I].Pose:=Compose(VB[I].Pose,Inverse(Q)); end;
    { a peca fica acima do tampo nas duas posicoes }
    P:=FloorPlane; SetLength(P,2); N:=V3(Q.R[0,1],Q.R[1,1],Q.R[2,1]); P[1].N:=N; P[1].D:=N.X*Q.T.X+N.Y*Q.T.Y+N.Z*Q.T.Z-2; P[0].D:=-2;
    V:=TSurfaceVolume.Create(VA,P,DefaultVoxel(VA)); V.RefineFull(2); M:=V.Mesh; SaveModel(NewFolder,M);
    O:=TJSONObject.Create;
    try O.Add('format','MultiScan3D.Result'); O.Add('version',1); O.Add('status','estimativa'); O.Add('angle_source','juncao');
      O.Add('source_a',ExtractFileName(ExcludeTrailingPathDelimiter(FolderA))); O.Add('source_b',ExtractFileName(ExcludeTrailingPathDelimiter(FolderB)));
      O.Add('frames',Length(VA)); O.Add('join_error_mm',Err); O.Add('volume_mm3',M.VolumeMM3); O.Add('voxel_mm',M.VoxelMM); O.Add('triangles',M.Count*2); O.Add('unknown_color_faces',M.UnknownFaces);
      O.Add('surface_residual_mm',V.ResidualMM); O.Add('limitations',ScanLimits); SaveJSON(Path(NewFolder,'resultado.json'),O);
    finally O.Free; end;
    JobLog(NewFolder,'Concluído: as duas posições viraram um modelo só');
  finally M.Free; V.Free; SA.Free; SB.Free; TA.Free; TB.Free; end;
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
        if not RenameFile(FN+'.tmp',FN) then raise Exception.Create('Falha ao publicar prévia');
      finally F.Free; end;
      if N>=4 then DeleteFile(Path(Folder,Format('live-%.8d.rgbd',[N-4])));
      Inc(N); Sleep(30);
    end;
  finally
    try K.Free; finally S.Free; B.Free; end;
  end;
end;
function DoScanCommand(out ExitCode:Integer):Boolean;
var Cmd,Folder:string; Settings:TScanSettings;
begin
  Cmd:=ParamStr(1); Result:=(Cmd='--background') or (Cmd='--scan') or (Cmd='--recalc') or (Cmd='--join') or (Cmd='--probe') or (Cmd='--preview'); ExitCode:=2;
  if not Result then Exit;
  if Cmd='--probe' then begin try Writeln(TAIKinect360.DeviceCount); ExitCode:=0; except on E:Exception do Writeln(StdErr,E.Message); end; Exit; end;
  if Cmd='--preview' then begin if (ParamCount<3) or (ParamCount>4) then Exit; Folder:=ExpandFileName(ParamStr(2)); try CapturePreview(Folder,StrToInt(ParamStr(3)),ParamStr(4)); ExitCode:=0; except on E:Exception do begin JobLog(Folder,E.Message); ExitCode:=1; end; end; Exit; end;
  if Cmd='--join' then begin if ParamCount<>4 then Exit; Folder:=ExpandFileName(ParamStr(4));
    try JoinScans(ExpandFileName(ParamStr(2)),ExpandFileName(ParamStr(3)),Folder); ExitCode:=0; except on E:Exception do begin if DirectoryExists(Folder) then JobLog(Folder,'ERRO: '+E.Message); ExitCode:=1; end; end; Exit; end;
  if ParamCount<>2 then Exit;
  Folder:=ExpandFileName(ParamStr(2));
  try
    Settings:=LoadSettings(Folder);
    if Cmd='--background' then CaptureBackground(Folder,Settings) else if Cmd='--recalc' then RecalculateScan(Folder,Settings) else CaptureScan(Folder,Settings);
    ExitCode:=0;
  except on E:Exception do begin if DirectoryExists(Folder) then JobLog(Folder,'ERRO: '+E.Message); ExitCode:=1; end; end;
end;
function RunScanCommand(out ExitCode:Integer):Boolean;
begin Result:=DoScanCommand(ExitCode); if Result then EndCaptureProcess(ExitCode); end;
end.
