program test_multiscan_scan;
{ Digitalizacao inteira, do fundo ao modelo, com o Kinect simulado de
  fake_freenect.lpr. Uso: test_multiscan_scan <biblioteca simulada> [cor|cinza|bloco|mao|juntar]
  bloco, mao e juntar usam a fita de marcadores na mesa. }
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
function CountFiles(const Mask:string):Integer; forward;
function NewFolder(const Tag:string):string;
var G:TGUID;
begin CreateGUID(G); Result:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-'+Tag+'-'+GUIDToString(G)+PathDelim; end;
procedure ShowLog(const Dir:string);
var L:TStringList;
begin L:=TStringList.Create; try L.LoadFromFile(Dir+'scan.log'); Writeln(L.Text); finally L.Free; end; end;
function ReadJSON(const FN:string):TJSONObject;
var L:TStringList;
begin L:=TStringList.Create; try L.LoadFromFile(FN); Result:=TJSONObject(GetJSON(L.Text)); finally L.Free; end; end;
function TapeScan(const Mode:string; HandTurn:Boolean):string;
var T:TScanSettings; C:Integer;
begin
  Result:=NewFolder(Mode); T:=Default(TScanSettings); T.Automatic:=True; T.HandTurn:=HandTurn; T.DeviceIndex:=9;
  { faixa larga de proposito: quem limita e a fita }
  T.Cal.MinMM:=800; T.Cal.MaxMM:=1200; T.Cal.DeltaMM:=20; SaveSettings(Result,T);
  Check(RunStep('--background',Result,'fita-fundo')=0,'fundo com a fita'); C:=RunStep('--scan',Result,Mode); ShowLog(Result); Check(C=0,Mode+': scan ate o fim');
end;
procedure TapeTests;
var A,B,J:string; O:TJSONObject; V,R,W:Double; P:TProcess; I,Vol:Integer;
begin
  Vol:=PIECE_VOLUME; if Piece='bloco' then begin A:=TapeScan('fita-bloco',False); Vol:=120*40*80; OnlyBase:=True; end
  else if Piece='mao' then A:=TapeScan('fita-mao',True)
  else begin A:=TapeScan('fita-pe',False); B:=TapeScan('fita-deitada',False); J:=NewFolder('junto'); P:=TProcess.Create(nil);
    try P.Executable:=ParamStr(0); P.Parameters.Add('--join'); P.Parameters.Add(A); P.Parameters.Add(B); P.Parameters.Add(J); P.Options:=[poWaitOnExit]; P.Execute; I:=P.ExitStatus; finally P.Free; end;
    ShowLog(J); Check(I=0,'duas posicoes juntadas'); A:=J; end;
  if B='' then begin O:=ReadJSON(A+'calibracao.json'); Check(O.Get('axis_method','')='fita','angulo medido pela fita');
    Check((Abs(O.Get('axis_x_mm',0.0)-AXIS_X)<2) and (Abs(O.Get('axis_z_mm',0.0)-AXIS_Z)<4) and (Abs(O.Get('axis_y_mm',0.0)-BASE_Y)<3),'eixo e alto da mesa no lugar');
    Check(Abs(O.Get('table_diameter_mm',0.0)-250)<5,'diametro da mesa'); O.Free; end;
  O:=ReadJSON(A+'resultado.json'); V:=100*O.Get('volume_mm3',0.0)/Vol; O.Free; Check(Abs(V-100)<8,'volume, em % do real: '+FormatFloat('0.0',V));
  R:=MeanDistance(A+'modelo.stl',False); W:=MeanDistance(A+'modelo.stl',True); Writeln('distancia media: certa ',R:0:2,' mm; no espelho ',W:0:2,' mm');
  Check(R<1.5,'forma certa, sem mesa no modelo'); if Piece<>'bloco' then Check(R<0.5*W,'modelo nao esta espelhado');
  if Piece='mao' then begin Check(CountFiles(A+'capturas'+PathDelim+'frame-*.rgbd')<=30,'cada parada vira um quadro'); end;
  if Piece='bloco' then begin Check(RunStep('--recalc',A,'fundo')=0,'recalcula com a fita'); O:=ReadJSON(A+'calibracao.json'); Check(O.Get('axis_method','')='fita','recalculo usa a fita'); O.Free; end;
  Writeln('PASS MultiScan3D scan ',Piece,': ',Checks,' verificacoes; ',A);
end;
function CountFiles(const Mask:string):Integer;
var R:TSearchRec;
begin Result:=0; if FindFirst(Mask,faAnyFile,R)=0 then repeat Inc(Result) until FindNext(R)<>0; FindClose(R); end;
var T:TScanSettings; Dir,First:string; G:TGUID; L:TStringList; O:TJSONObject; V,Right,Wrong:Double;
begin
  if RunScanCommand(Code) then Halt(Code);
  LibName:=ExpandFileName(ParamStr(1)); Piece:=ParamStr(2); if Piece='' then Piece:='cinza';
  Check(FileExists(LibName),'biblioteca simulada existe');
  if (Piece='bloco') or (Piece='mao') or (Piece='juntar') then begin TapeTests; Exit; end;
  CreateGUID(G); Dir:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-scan-'+GUIDToString(G)+PathDelim;
  T:=Default(TScanSettings); T.Automatic:=True; T.DeviceIndex:=9; { longe de um Kinect real ligado }
  T.Cal.MinMM:=800; T.Cal.MaxMM:=1000; T.Cal.DeltaMM:=20; SaveSettings(Dir,T);
  Check(RunStep('--background',Dir,'fundo')=0,'fundo gravado');
  Code:=RunStep('--scan',Dir,Piece);
  L:=TStringList.Create; L.LoadFromFile(Dir+'scan.log'); Writeln(L.Text);
  Check(Code=0,'digitalizacao chegou ao fim');
  Check((Pos('descartado (1 seguidos)',L.Text)>0) and (CountFiles(Dir+'capturas'+PathDelim+'descartado-*.rgbd')=1),'quadro vazio descartado, sem cancelar');
  Check(Pos('Falha do sensor num quadro',L.Text)>0,'falha passageira do sensor nao cancela');
  Check(Pos('Aviso: cor e profundidade',L.Text)=0,'cor de outro instante e trocada por um quadro certo');
  L.LoadFromFile(Dir+'resultado.json'); O:=TJSONObject(GetJSON(L.Text));
  Check(Abs(O.Get('period_s',0.0)-9.1)<0.05,'volta de 9,1 s: '+FormatFloat('0.000',O.Get('period_s',0.0)));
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
