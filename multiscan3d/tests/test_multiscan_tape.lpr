program test_multiscan_tape;
{ Fita da mesa: desenha um cilindro com a fita, com degrau e ruido do Kinect 360,
  girando em velocidade irregular, e confere eixo, raio, altura e angulos. }
{$mode objfpc}{$H+}
uses SysUtils,Classes,Math,airgbdscan,multiscan3d_tape;
const W=640; H=480; AX=14.0; AZ=905.0; TOP=-40.0;
var Cal:TScanCalibration; Checks,Tags:Integer; Cell:Double;
procedure Check(B:Boolean; const S:string);
begin Inc(Checks); if not B then begin Writeln('FAIL ',S); Halt(1); end; Writeln('OK ',S); end;
function Draw(Ang,R:Double):TScanFrame;
var X,Y,I,SX,SY,Hits,Ink:Integer; KX,KY,A,B,C,D,Z,Phi,G:Double;
begin
  Result:=TScanFrame.Create(W,H);
  for Y:=0 to H-1 do for X:=0 to W-1 do begin I:=Y*W+X; Result.Depth[I]:=1500; Hits:=0; Ink:=0;
    for SY:=0 to 1 do for SX:=0 to 1 do begin
      KX:=(X-0.25+SX*0.5-Cal.CX)/Cal.FX; KY:=(Cal.CY-(Y-0.25+SY*0.5))/Cal.FY; A:=KX*KX+1; B:=-2*(KX*AX+AZ); C:=AX*AX+AZ*AZ-R*R; D:=B*B-4*A*C;
      if D<0 then Continue; Z:=(-B-Sqrt(D))/(2*A); if (KY*Z>TOP) or (KY*Z<TOP-TAPE_CELLS*Cell) then Continue; Inc(Hits);
      Phi:=ArcTan2(KX*Z-AX,AZ-Z);
      { vista de fora a fita cresce para a direita, e a imagem do sensor e espelhada }
      if TapeInk(-(Phi+Ang)*R/Cell,(TOP-KY*Z)/Cell,Tags) then Inc(Ink);
      Result.Depth[I]:=Round(1/(Round((1/Z)/2.85e-6+RandG(0,0.5))*2.85e-6)); end;
    G:=90; if Hits>0 then G:=200-160*Ink/Hits; G:=EnsureRange(G+RandG(0,4),0,255);
    Result.Color[I].R:=Round(G); Result.Color[I].G:=Round(G); Result.Color[I].B:=Round(G);
  end;
end;
procedure Turntable(Diameter:Double);
var T:TTapeTracker; F:TScanFrame; G:TTapeTags; I,N,Seen,Wrong:Integer; A,A0,E,Worst:Double; True_:array of Double;
begin
  TapeLayout(Diameter,Tags,Cell); T:=TTapeTracker.Create(Cal); Seen:=0; Wrong:=0; N:=22; SetLength(True_,N);
  for I:=0 to N-1 do begin A:=2*Pi*1.05*I/(N-1)+0.25*Sin(I*0.6); True_[I]:=A; F:=Draw(A,Diameter/2); G:=FindTapeTags(F,Cal); F.Free;
    Inc(Seen,Length(G)); T.Add(G); end;
  Check(Seen>=2*N,Format('mesa de %.0f mm: %d marcadores lidos em %d quadros',[Diameter,Seen,N]));
  Check(T.Solve(True),'fita resolvida');
  Writeln(Format('  eixo %.1f / %.1f, raio %.1f, alto %.1f, residuo %.2f graus, giro %.1f',[T.AxisX,T.AxisZ,T.Radius,T.FloorY,T.ResidualDeg,T.TurnDegrees]));
  Check((Abs(T.AxisX-AX)<2) and (Abs(T.AxisZ-AZ)<3) and (Abs(T.Radius-Diameter/2)<3),'eixo e raio');
  Check(Abs(T.FloorY-TOP)<3,'altura da mesa');
  Worst:=0; A0:=0; for I:=0 to N-1 do begin if not T.HasAngle(I) then Inc(Wrong); A0:=A0+(T.Angle(I)-True_[I])/N; end;
  for I:=0 to N-1 do begin E:=Abs(RadToDeg(T.Angle(I)-True_[I]-A0)); Worst:=Max(Worst,E); end;
  Check(Wrong=0,'angulo em todos os quadros'); Check(Worst<1.5,Format('pior angulo: %.2f graus',[Worst])); T.Free;
end;
var F:TScanFrame; I,J,Same:Integer; FN:string; S:TStringList;
begin
  RandSeed:=5; Cal:=Default(TScanCalibration); Cal.FX:=531.15; Cal.FY:=531.15; Cal.CX:=319.5; Cal.CY:=239.5;
  Turntable(200); Turntable(300);
  F:=TScanFrame.Create(W,H); for I:=0 to High(F.Color) do begin F.Depth[I]:=900; J:=Random(256); F.Color[I].R:=J; F.Color[I].G:=J; F.Color[I].B:=J; end;
  Check(Length(FindTapeTags(F,Cal))=0,'ruido nao vira marcador'); F.Free;
  FN:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-fita-'+IntToStr(GetProcessID)+'.pdf'; SaveTapePDF(FN,250);
  S:=TStringList.Create; S.LoadFromFile(FN); Same:=Pos('%PDF-1.4',S.Text); Check((Same=1) and (Pos('%%EOF',S.Text)>0),'fita em PDF: '+FN); S.Free;
  Writeln('PASS MultiScan3D fita: ',Checks,' verificacoes');
end.
