program test_multiscan_scan;
{ Digitalizacao inteira, do fundo ao modelo, com o Kinect simulado de
  fake_freenect.lpr. Uso: test_multiscan_scan <biblioteca simulada> [cor|cinza] }
{$mode objfpc}{$H+}
uses {$ifdef unix}cthreads,{$endif} SysUtils,Classes,Math,Process,fpjson,jsonparser,multiscan3d_job,fake_piece;
var Checks,Code:Integer; LibName,Piece:string;
procedure Check(B:Boolean; const Msg:string);
begin Inc(Checks); if not B then begin Writeln('FAIL ',Msg); Halt(1); end; Writeln('OK ',Msg); end;
function RunStep(const Cmd,Folder,Mode:string):Integer;
var P:TProcess; I:Integer;
begin
  P:=TProcess.Create(nil);
  try
    P.Executable:=ParamStr(0); P.Parameters.Add(Cmd); P.Parameters.Add(Folder);
    for I:=1 to GetEnvironmentVariableCount do P.Environment.Add(GetEnvironmentString(I));
    P.Environment.Add('MULTISCAN3D_FREENECT_SYNC_LIB='+LibName); P.Environment.Add('FAKE_KINECT='+Mode);
    P.Options:=[poWaitOnExit]; P.Execute; Result:=P.ExitStatus;
  finally P.Free; end;
end;
{ distancia media dos vertices do STL ate a peca, no melhor giro em torno do eixo }
function MeanDistance(const FN:string; Mirror:Boolean):Double;
var L,W:TStringList; I,J,A:Integer; P,Q:array of TPoint3; C,S,D:Double; FS:TFormatSettings;
begin
  FS:=DefaultFormatSettings; FS.DecimalSeparator:='.'; J:=0;
  L:=TStringList.Create; W:=TStringList.Create; W.Delimiter:=' ';
  try L.LoadFromFile(FN); SetLength(P,L.Count);
    for I:=0 to L.Count-1 do if Pos('vertex',L[I])>0 then begin
      W.DelimitedText:=Trim(L[I]);
      P[J].X:=StrToFloat(W[1],FS); P[J].Y:=StrToFloat(W[2],FS); P[J].Z:=StrToFloat(W[3],FS);
      if Mirror then P[J].X:=-P[J].X; Inc(J); end;
    SetLength(P,J);
  finally L.Free; W.Free; end;
  D:=1e9; for I:=0 to High(P) do D:=Min(D,P[I].Y);
  for I:=0 to High(P) do P[I].Y:=P[I].Y-D;
  SetLength(Q,1); Result:=1e9;
  for A:=0 to 179 do begin C:=Cos(A*Pi/90); S:=Sin(A*Pi/90); D:=0; J:=0; I:=0;
    while I<=High(P) do begin
      Q[0].X:=C*P[I].X+S*P[I].Z; Q[0].Y:=P[I].Y; Q[0].Z:=-S*P[I].X+C*P[I].Z;
      D:=D+SurfaceDistance(Q[0]); Inc(J); Inc(I,7); end;
    Result:=Min(Result,D/J);
  end;
end;
function CountFiles(const Mask:string):Integer;
var R:TSearchRec;
begin Result:=0; if FindFirst(Mask,faAnyFile,R)=0 then repeat Inc(Result) until FindNext(R)<>0; FindClose(R); end;
var T:TScanSettings; Dir,First:string; G:TGUID; L:TStringList; O:TJSONObject; V,Right,Wrong:Double;
begin
  if RunScanCommand(Code) then Halt(Code);
  LibName:=ExpandFileName(ParamStr(1)); Piece:=ParamStr(2); if Piece='' then Piece:='cinza';
  Check(FileExists(LibName),'biblioteca simulada existe');
  CreateGUID(G); Dir:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-scan-'+GUIDToString(G)+PathDelim;
  T:=Default(TScanSettings); T.Automatic:=True; T.DeviceIndex:=9; { longe de um Kinect real ligado }
  T.Cal.MinMM:=800; T.Cal.MaxMM:=1000; T.Cal.DeltaMM:=20; SaveSettings(Dir,T);
  Check(RunStep('--background',Dir,'fundo')=0,'fundo gravado');
  Code:=RunStep('--scan',Dir,Piece);
  L:=TStringList.Create; L.LoadFromFile(Dir+'scan.log'); Writeln(L.Text);
  Check(Code=0,'digitalizacao chegou ao fim');
  Check((Pos('descartado (1 seguidos)',L.Text)>0) and (CountFiles(Dir+'capturas'+PathDelim+'descartado-*.rgbd')=1),'quadro vazio descartado, sem cancelar');
  Check(Pos('Falha do sensor num quadro',L.Text)>0,'falha passageira do sensor nao cancela');
  L.LoadFromFile(Dir+'resultado.json'); O:=TJSONObject(GetJSON(L.Text));
  Check(Abs(O.Get('period_s',0.0)-9.1)<0.12,'volta de 9,1 s: '+FormatFloat('0.000',O.Get('period_s',0.0)));
  Check(O.Get('frames_skipped',0)=2,'dois quadros perdidos registrados');
  V:=100*O.Get('volume_mm3',0.0)/PIECE_VOLUME; O.Free;
  Check((V>85) and (V<115),'volume, em % do real: '+FormatFloat('0.0',V));
  L.LoadFromFile(Dir+'calibracao.json'); O:=TJSONObject(GetJSON(L.Text));
  Check((Piece<>'cinza') or (O.Get('axis_method','')='forma'),'peca cinza usa a forma');
  Check((Abs(O.Get('axis_x_mm',0.0)-AXIS_X)<4) and (Abs(O.Get('axis_z_mm',0.0)-AXIS_Z)<6),'eixo no lugar'); O.Free;
  Check(CountFiles(Dir+'contagem-*.rgbd')=0,'arquivos da contagem apagados');
  L.LoadFromFile(Dir+'modelo.stl'); First:=L.Text;
  Check(RunStep('--recalc',Dir,'fundo')=0,'recalcula com os quadros gravados');
  L.LoadFromFile(Dir+'modelo.stl');
  Check(L.Text=First,'recalculo repete o mesmo modelo');
  Check(CountFiles(Dir+'anterior-*')=1,'resultado anterior guardado');
  Right:=MeanDistance(Dir+'modelo.stl',False); Wrong:=MeanDistance(Dir+'modelo.stl',True);
  Writeln('distancia media: certa ',Right:0:2,' mm; no espelho ',Wrong:0:2,' mm');
  Check((Right<5) and (Right<0.7*Wrong),'modelo nao esta espelhado');
  L.Free; Writeln('PASS MultiScan3D scan ',Piece,': ',Checks,' verificacoes; ',Dir);
end.
