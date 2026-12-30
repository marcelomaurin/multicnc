program test_multiscan_surface;
{ Malha por TSDF: L sintetico com ruido do Kinect 360, medido contra a peca real,
  com os cubos antigos ao lado; pose com erro corrigida; dois scans juntados. }
{$mode objfpc}{$H+}
uses SysUtils,Math,airgbdscan,multiscan3d_surface,multiscan3d_simplify,fake_piece;
var Cal:TScanCalibration; Checks:Integer;
procedure Check(B:Boolean; const S:string);
begin Inc(Checks); if not B then begin Writeln('FAIL ',S); Halt(1); end; Writeln('OK ',S); end;
{ Tilt: peca deitada de lado, como numa segunda posicao na mesa }
function Render(Ang:Double; Lying:Boolean):TScanFrame;
var X,Y,I:Integer; M:TRigid; O,D,P:TVec3; PO,PD:TPoint3; T:Double;
  function Lay(const V:TVec3):TVec3; begin if Lying then Result:=V3(V.Y-50,-V.X+60,V.Z) else Result:=V; end;
  function LayInv(const V:TVec3; Pt:Boolean):TVec3; begin if not Lying then Exit(V); if Pt then Result:=V3(60-V.Y,V.X+50,V.Z) else Result:=V3(-V.Y,V.X,V.Z); end;
begin
  Result:=TScanFrame.Create(640,480); M:=Inverse(TurntablePose(Cal,Ang)); O:=LayInv(M.T,True); PO.X:=O.X; PO.Y:=O.Y; PO.Z:=O.Z;
  for Y:=0 to 479 do for X:=0 to 639 do begin I:=Y*640+X; Result.Depth[I]:=1500; if (Y<130) or (Y>330) or (X<190) or (X>450) then Continue;
    D:=Apply(M,V3((X-Cal.CX)/Cal.FX,(Cal.CY-Y)/Cal.FY,1)); D:=LayInv(V3(D.X-M.T.X,D.Y-M.T.Y,D.Z-M.T.Z),False); PD.X:=D.X; PD.Y:=D.Y; PD.Z:=D.Z;
    T:=HitPiece(PO,PD); if T<=0 then Continue;
    Result.Depth[I]:=Round(1/(Round((1/T)/2.85e-6+RandG(0,0.5))*2.85e-6)); Result.Color[I].R:=200; Result.Color[I].G:=100; Result.Color[I].B:=50; end;
end;
function Scan(Lying:Boolean; AngleNoise:Double):TAIRGBDScan;
var I:Integer; B,F:TScanFrame; A:array of Double;
begin
  Result:=TAIRGBDScan.Create(nil); Result.Configure(Cal,1); B:=TScanFrame.Create(640,480); for I:=0 to High(B.Depth) do B.Depth[I]:=1500; Result.SetBackground(B); SetLength(A,40);
  for I:=0 to 39 do begin A[I]:=2*Pi*I/40; F:=Render(A[I],Lying); F.StampMS:=1000+I*250; Result.AddLoose(F); A[I]:=A[I]+RandG(0,1)*AngleNoise; end;
  Result.SetMeasuredAngles(A);
end;
{ erro medio e volume; Turn alinha a malha com a peca }
procedure Measure(M:TScanMesh; out Mean,P95:Double);
var I:Integer; E:array of Double; P:TPoint3; J:Integer; T:Double;
begin
  SetLength(E,M.Count); Mean:=0; for I:=0 to M.Count-1 do begin P.X:=(M.Faces[I].P[0].X+M.Faces[I].P[2].X)/2; P.Y:=(M.Faces[I].P[0].Y+M.Faces[I].P[2].Y)/2; P.Z:=(M.Faces[I].P[0].Z+M.Faces[I].P[2].Z)/2; E[I]:=SurfaceDistance(P); Mean:=Mean+E[I]/M.Count; end;
  J:=Length(E) div 2; while J>0 do begin for I:=J to High(E) do begin T:=E[I]; P.X:=I; while (Round(P.X)>=J) and (E[Round(P.X)-J]>T) do begin E[Round(P.X)]:=E[Round(P.X)-J]; P.X:=P.X-J; end; E[Round(P.X)]:=T; end; J:=J div 2; end;
  P95:=E[Length(E)*95 div 100];
end;
function Floor_:TSurfacePlanes; begin SetLength(Result,1); Result[0].N:=V3(0,1,0); Result[0].D:=0; end;
var S,S2:TAIRGBDScan; V:TSurfaceVolume; M:TScanMesh; A,B,C,D:Double; Vw,V2:TSurfaceViews; T0:QWord; Q:TRigid; I,N,K,K2,N2:Integer; SM:TSimpleMesh; Pl:TSurfacePlanes;
  function Part(const S:string):Boolean; begin Result:=(ParamStr(1)='') or (ParamStr(1)=S); end;
begin
  RandSeed:=3; Cal:=Default(TScanCalibration); Cal.FX:=531.15; Cal.FY:=531.15; Cal.CX:=319.5; Cal.CY:=239.5; Cal.AxisX:=AXIS_X; Cal.AxisY:=BASE_Y; Cal.AxisZ:=AXIS_Z; Cal.MinMM:=700; Cal.MaxMM:=1100; Cal.DeltaMM:=20;
  if Part('malha') then begin S:=Scan(False,0); T0:=GetTickCount64; Vw:=ScanViews(S,0); V:=TSurfaceVolume.Create(Vw,Floor_,DefaultVoxel(Vw)); M:=V.Mesh; Measure(M,A,B);
  Writeln(Format('  TSDF: voxel %.1f, %d faces, erro medio %.2f mm, 95%% ate %.2f, volume %.1f%%, %d ms',[V.VoxelMM,M.Count,A,B,100*M.VolumeMM3/PIECE_VOLUME,GetTickCount64-T0]));
  Check(A<1.5,'erro medio da malha abaixo de 1,5 mm'); Check(Abs(100*M.VolumeMM3/PIECE_VOLUME-100)<5,'volume a menos de 5% do real');
  { a camera nivelada nao ve fundo nem topos: confere as faces laterais }
  N:=0; K:=0; for I:=0 to M.Count-1 do with M.Faces[I] do if (Max(Max(P[0].Y,P[1].Y),Max(P[2].Y,P[3].Y))-Min(Min(P[0].Y,P[1].Y),Min(P[2].Y,P[3].Y))>1.5) and (P[0].Y>5) and (P[0].Y<95) and (Abs(P[0].Y-40)>6) then begin
    Inc(K); if Observed and (Abs(RGB.R-200)<3) and (Abs(RGB.G-100)<3) and (Abs(RGB.B-50)<3) then Inc(N); end;
  SM:=WeldMesh(M); K2:=Length(SM.T); I:=OpenEdges(SM,N2); Writeln('  arestas de furo ',I,', de encontro ',N2); Check((I=0) and (N2<K2 div 1000),'malha fechada');
  Check(Abs(MeshVolume(SM)-M.VolumeMM3)<1,'volume confere com o da malha'); T0:=GetTickCount64; SimplifyMesh(SM,K2 div 10,1);
  Writeln(Format('  reduzida de %d para %d triangulos, volume %.1f%%, %d ms',[K2,Length(SM.T),100*MeshVolume(SM)/PIECE_VOLUME,GetTickCount64-T0]));
  Check((Length(SM.T)<K2*0.3) and (Abs(MeshVolume(SM)/M.VolumeMM3-1)<0.01) and (OpenEdges(SM,N2)=0),'reducao mantem volume e fechamento');
  Check((K>2000) and (N>K*0.93),Format('cor certa nas laterais: %d de %d faces',[N,K])); M.Free; V.Free; S.Free;
  end; if Part('vistas') then begin S:=Scan(False,DegToRad(1.5)); Vw:=ScanViews(S,0); V:=TSurfaceVolume.Create(Vw,Floor_,DefaultVoxel(Vw)); M:=V.Mesh; Measure(M,A,B); M.Free;
  T0:=GetTickCount64; V.Refine(2); M:=V.Mesh; Measure(M,C,D); Writeln(Format('  angulos com erro de 1,5 grau: %.2f mm; depois do ajuste %.2f mm (%d ms)',[A,C,GetTickCount64-T0]));
  Check(C<A,'ajuste das vistas melhora a malha'); M.Free; V.Free; S.Free;
  end; if Part('juntar') then begin S:=Scan(False,0); S2:=Scan(True,0); T0:=GetTickCount64; Vw:=ScanViews(S,0); V2:=ScanViews(S2,1);
  Check(AlignScans(Vw,V2,Floor_,Floor_,Q,A,B),'dois scans alinhados'); Writeln(Format('  alinhamento: erro %.2f mm, ambiguidade %.2f, %d ms',[A,B,GetTickCount64-T0]));
  Check(B<0.8,'posicao unica');
  N:=Length(Vw); SetLength(Vw,N+Length(V2)); for I:=0 to High(V2) do begin Vw[N+I]:=V2[I]; Vw[N+I].Pose:=Compose(V2[I].Pose,Inverse(Q)); end;
  Pl:=nil; V:=TSurfaceVolume.Create(Vw,Pl,DefaultVoxel(Vw)); V.Refine(1); M:=V.Mesh; Measure(M,A,B);
  Writeln(Format('  juntos, sem usar o tampo: erro medio %.2f mm, 95%% ate %.2f, volume %.1f%%',[A,B,100*M.VolumeMM3/PIECE_VOLUME]));
  Check((A<1.8) and (Abs(100*M.VolumeMM3/PIECE_VOLUME-100)<6),'a segunda posicao fecha o fundo'); M.Free; V.Free; S.Free; S2.Free;
  end; Writeln('PASS MultiScan3D superficie: ',Checks,' verificacoes');
end.
