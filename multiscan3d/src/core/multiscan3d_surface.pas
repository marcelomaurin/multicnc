unit multiscan3d_surface;
{ Superficie por TSDF: cada voxel guarda a distancia media até a superfície vista
  por todos os quadros, e a malha passa por onde ela e zero (surface nets). O
  detalhe deixa de depender do tamanho do cubo. As poses sao corridas por ICP
  contra o proprio volume, e dois scans da mesma peca podem ser juntados. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, airgbdscan;
type
  TRigid = record R:array[0..2,0..2] of Double; T:TVec3; end;   { peca -> camera }
  TSurfaceView = record
    Frame: TScanFrame;       { continua de quem criou }
    Cal: TScanCalibration;
    Pose: TRigid;
    Group: Integer;          { scan de origem }
    Kind: array of Byte;     { 0 nao usa, 1 vazio, 2 superficie }
    Weight: array of Single;
  end;
  TVec3Array = array of TVec3;
  TSurfaceViews = array of TSurfaceView;
  { a peca fica do lado positivo de N.P = D: o tampo da mesa }
  TSurfacePlane = record N:TVec3; D:Double; end;
  TSurfacePlanes = array of TSurfacePlane;
  TSurfaceVolume = class
  private
    FViews: TSurfaceViews;
    FPlanes: TSurfacePlanes;
    FLo: TVec3;
    FN: array[0..2] of Integer;
    FH,FTrunc: Double;
    FF: array of Single;
    FFar: array of Single;      { distancia com sinal em mm, sem corte }
    procedure Integrate;
    procedure KeepLargest;
    function Field(const P:TVec3; Far_:Boolean; out Value:Double; out Grad:TVec3):Boolean;
    function RefineView(I:Integer; Full:Boolean):Double;
  public
    ResidualMM: Double;
    constructor Create(const Views:TSurfaceViews; const Planes:TSurfacePlanes; VoxelMM:Double);
    { corrige a pose de cada quadro; Turntable = so giro em Y e translacao }
    procedure Refine(Rounds:Integer);
    { depois de juntar dois scans: corrige tambem inclinacao }
    procedure RefineFull(Rounds:Integer);
    function Mesh:TScanMesh;
    procedure BuildFar;
    property Views:TSurfaceViews read FViews;
    property VoxelMM:Double read FH;
  end;
function TurntablePose(const Cal:TScanCalibration; Angle:Double):TRigid;
function Apply(const M:TRigid; const P:TVec3):TVec3;
function Inverse(const M:TRigid):TRigid;
function Compose(const A,B:TRigid):TRigid;   { primeiro B, depois A }
{ prepara os quadros de um scan ja com eixo e angulos }
function ScanViews(S:TAIRGBDScan; Group:Integer):TSurfaceViews;
function DefaultVoxel(const Views:TSurfaceViews):Double;
{ leva a peca do segundo scan para a posicao do primeiro. Ambiguity perto de 1 = outra posicao serve quase igual }
function AlignScans(const A,B:TSurfaceViews; const PA,PB:TSurfacePlanes; out BtoA:TRigid; out ErrorMM,Ambiguity:Double):Boolean;
implementation

function Apply(const M:TRigid; const P:TVec3):TVec3;
begin
  Result.X:=M.R[0,0]*P.X+M.R[0,1]*P.Y+M.R[0,2]*P.Z+M.T.X;
  Result.Y:=M.R[1,0]*P.X+M.R[1,1]*P.Y+M.R[1,2]*P.Z+M.T.Y;
  Result.Z:=M.R[2,0]*P.X+M.R[2,1]*P.Y+M.R[2,2]*P.Z+M.T.Z;
end;
function Inverse(const M:TRigid):TRigid;
var I,J:Integer; P:TVec3;
begin
  for I:=0 to 2 do for J:=0 to 2 do Result.R[I,J]:=M.R[J,I]; Result.T:=V3(0,0,0);
  P:=Apply(Result,M.T); Result.T:=V3(-P.X,-P.Y,-P.Z);
end;
function Compose(const A,B:TRigid):TRigid;
var I,J,K:Integer; R:TRigid;
begin
  for I:=0 to 2 do for J:=0 to 2 do begin R.R[I,J]:=0; for K:=0 to 2 do R.R[I,J]:=R.R[I,J]+A.R[I,K]*B.R[K,J]; end;
  R.T:=Apply(A,B.T); Result:=R;
end;
function RotationVector(X,Y,Z:Double):TRigid;
var A,C,S,V:Double;
begin
  A:=Sqrt(X*X+Y*Y+Z*Z); Result.T:=V3(0,0,0);
  if A<1e-12 then begin X:=0; Y:=1; Z:=0; A:=0; end else begin X:=X/A; Y:=Y/A; Z:=Z/A; end;
  C:=Cos(A); S:=Sin(A); V:=1-C;
  Result.R[0,0]:=C+X*X*V; Result.R[0,1]:=X*Y*V-Z*S; Result.R[0,2]:=X*Z*V+Y*S;
  Result.R[1,0]:=X*Y*V+Z*S; Result.R[1,1]:=C+Y*Y*V; Result.R[1,2]:=Y*Z*V-X*S;
  Result.R[2,0]:=X*Z*V-Y*S; Result.R[2,1]:=Y*Z*V+X*S; Result.R[2,2]:=C+Z*Z*V;
end;
function TurntablePose(const Cal:TScanCalibration; Angle:Double):TRigid;
begin
  Result:=RotationVector(0,Angle,0); Result.T:=V3(Cal.AxisX,Cal.AxisY,Cal.AxisZ);
end;

procedure ClassifyView(var V:TSurfaceView);
var F:TScanFrame; W,H,X,Y,I,DX,DY:Integer; Sum:array of Integer; G:Double;
  function Masked(R:Integer):Boolean;
  var X0,X1,Y0,Y1:Integer;
  begin X0:=Max(0,X-R); X1:=Min(W,X+R+1); Y0:=Max(0,Y-R); Y1:=Min(H,Y+R+1);
    Result:=Sum[Y1*(W+1)+X1]-Sum[Y0*(W+1)+X1]-Sum[Y1*(W+1)+X0]+Sum[Y0*(W+1)+X0]>0; end;
begin
  F:=V.Frame; W:=F.Width; H:=F.Height; SetLength(V.Kind,W*H); SetLength(V.Weight,W*H); SetLength(Sum,(W+1)*(H+1));
  for Y:=0 to H-1 do for X:=0 to W-1 do Sum[(Y+1)*(W+1)+X+1]:=Sum[Y*(W+1)+X+1]+Sum[(Y+1)*(W+1)+X]-Sum[Y*(W+1)+X]+Ord(F.Mask[Y*W+X]<>0);
  for Y:=0 to H-1 do for X:=0 to W-1 do begin I:=Y*W+X; V.Kind[I]:=0; V.Weight[I]:=0;
    if F.Mask[I]=0 then begin
      { junto da peca o contorno e incerto; sem leitura, so e vazio longe dela }
      if F.Depth[I]>0 then begin if not Masked(1) then V.Kind[I]:=1; end
      else if not Masked(8) then V.Kind[I]:=1;
      Continue; end;
    if (X=0) or (Y=0) or (X=W-1) or (Y=H-1) then Continue;
    { na borda o sensor mistura a peca com o fundo }
    if (F.Mask[I-1]=0) or (F.Mask[I+1]=0) or (F.Mask[I-W]=0) or (F.Mask[I+W]=0) then Continue;
    DX:=Integer(F.Depth[I+1])-F.Depth[I-1]; DY:=Integer(F.Depth[I+W])-F.Depth[I-W];
    if (Abs(DX)>25) or (Abs(DY)>25) then Continue;
    G:=(Sqr(DX)+Sqr(DY))*Sqr(V.Cal.FX/F.Depth[I]/2); V.Kind[I]:=2; V.Weight[I]:=1/(1+G*0.5);
  end;
end;

function ScanViews(S:TAIRGBDScan; Group:Integer):TSurfaceViews;
var I:Integer;
begin
  SetLength(Result,S.FrameCount);
  for I:=0 to S.FrameCount-1 do begin Result[I]:=Default(TSurfaceView); Result[I].Frame:=S.Frame(I); Result[I].Cal:=S.Calibration; Result[I].Group:=Group;
    Result[I].Pose:=TurntablePose(S.Calibration,S.FrameAngle(I)); ClassifyView(Result[I]); end;
end;

procedure ViewBounds(const Views:TSurfaceViews; out Lo,Hi:TVec3);
{ ignora 1 ponto em 2000 de cada lado: pontos soltos nao podem crescer a caixa }
const BINS=2000; SPAN=1500.0;
var Hist:array[0..2,0..BINS-1] of Integer; I,K,A,N,C,Step:Integer; M:TRigid; P:TVec3; L,H:array[0..2] of Double;
  procedure Put(Axis:Integer; V:Double);
  begin Inc(Hist[Axis,EnsureRange(Trunc((V/SPAN+0.5)*BINS),0,BINS-1)]); end;
begin
  FillChar(Hist,SizeOf(Hist),0); N:=0;
  for I:=0 to High(Views) do with Views[I] do begin M:=Inverse(Pose); K:=0; Step:=3;
    while K<=High(Kind) do begin if Kind[K]=2 then begin P:=Apply(M,ProjectPoint(Cal,K mod Frame.Width,K div Frame.Width,Frame.Depth[K])); Put(0,P.X); Put(1,P.Y); Put(2,P.Z); Inc(N); end; Inc(K,Step); end; end;
  if N<100 then raise Exception.Create('Poucos pontos da peça para reconstruir');
  for A:=0 to 2 do begin C:=0; K:=0; while (K<BINS-1) and (C+Hist[A,K]<=N div 2000) do begin Inc(C,Hist[A,K]); Inc(K); end; L[A]:=(K/BINS-0.5)*SPAN;
    C:=0; K:=BINS-1; while (K>0) and (C+Hist[A,K]<=N div 2000) do begin Inc(C,Hist[A,K]); Dec(K); end; H[A]:=((K+1)/BINS-0.5)*SPAN; end;
  Lo:=V3(L[0],L[1],L[2]); Hi:=V3(H[0],H[1],H[2]);
end;

function DefaultVoxel(const Views:TSurfaceViews):Double;
var I:Integer; Sum:Double;
begin Sum:=0; for I:=0 to High(Views) do Sum:=Sum+Views[I].Frame.DistanceMM/Views[I].Cal.FX; Result:=EnsureRange(1.2*Sum/Length(Views),1,6); end;

constructor TSurfaceVolume.Create(const Views:TSurfaceViews; const Planes:TSurfacePlanes; VoxelMM:Double);
var Lo,Hi:TVec3; A:Integer; S:array[0..2] of Double; Pad:Double;
begin
  inherited Create; if Length(Views)<6 then raise Exception.Create('São precisos pelo menos 6 quadros');
  FViews:=Copy(Views); FPlanes:=Planes; ViewBounds(FViews,Lo,Hi); FH:=VoxelMM;
  S[0]:=Hi.X-Lo.X; S[1]:=Hi.Y-Lo.Y; S[2]:=Hi.Z-Lo.Z;
  if Max(S[0],Max(S[1],S[2]))>1000 then raise Exception.Create('Peca maior que 1 m ou pontos fora do lugar');
  { ate 6 milhoes de voxels }
  while (S[0]/FH+10)*(S[1]/FH+10)*(S[2]/FH+10)>6e6 do FH:=FH*1.1;
  FTrunc:=Max(3*FH,8); Pad:=4*FH;
  FLo:=V3(Lo.X-Pad,Lo.Y-Pad,Lo.Z-Pad); for A:=0 to 2 do FN[A]:=Ceil((S[A]+2*Pad)/FH)+1;
  Integrate;
end;

procedure TSurfaceVolume.Integrate;
var X,Y,Z,I,J,K,U,V,Total,Against:Integer; Sd,Sw,Old:array of Single; Fr:array of Word; P,Q,DX:TVec3; D,Z0,Extra,S:Double; M:TRigid;
begin
  Total:=FN[0]*FN[1]*FN[2]; SetLength(Sd,Total); SetLength(Sw,Total); SetLength(Fr,Total);
  for I:=0 to High(FViews) do begin M:=FViews[I].Pose; DX:=V3(M.R[0,0]*FH,M.R[1,0]*FH,M.R[2,0]*FH);
    with FViews[I] do for Z:=0 to FN[2]-1 do for Y:=0 to FN[1]-1 do begin
      Q:=Apply(M,V3(FLo.X,FLo.Y+Y*FH,FLo.Z+Z*FH)); K:=(Z*FN[1]+Y)*FN[0]-1;
      for X:=0 to FN[0]-1 do begin Inc(K); Z0:=Q.Z; P:=Q; Q.X:=Q.X+DX.X; Q.Y:=Q.Y+DX.Y; Q.Z:=Q.Z+DX.Z;
        if Z0<=1 then Continue;
        U:=Round(Cal.CX+Cal.FX*P.X/Z0); V:=Round(Cal.CY-Cal.FY*P.Y/Z0);
        if (U<0) or (V<0) or (U>=Frame.Width) or (V>=Frame.Height) then Continue;
        J:=V*Frame.Width+U;
        case Kind[J] of
          1: if (Frame.Depth[J]=0) or (Frame.Depth[J]>Z0) then Inc(Fr[K]);
          2: begin D:=Frame.Depth[J]-Z0;
               if D>FTrunc then Inc(Fr[K]) else if D>-FTrunc then begin Sd[K]:=Sd[K]+Weight[J]*D/FTrunc; Sw[K]:=Sw[K]+Weight[J]; end; end;
        end;
      end; end; end;
  { uma vista com falha nao pode apagar material sozinha }
  Against:=Max(1,Length(FViews) div 40); SetLength(FF,Total);
  for K:=0 to Total-1 do begin Extra:=Max(0,Integer(Fr[K])-Against);
    if Sw[K]<=0.3 then begin if Extra>0 then FF[K]:=1 else FF[K]:=-1; end
    else FF[K]:=(Sd[K]+Extra)/(Sw[K]+Extra); end;
  { onde ninguem mediu a distancia o campo e so cheio ou vazio, em degraus: alisa.
    Onde ha medida, nada muda }
  for I:=1 to 2 do begin Old:=Copy(FF);
    for Z:=1 to FN[2]-2 do for Y:=1 to FN[1]-2 do for X:=1 to FN[0]-2 do begin K:=(Z*FN[1]+Y)*FN[0]+X; if Sw[K]>0.3 then Continue; J:=FN[0]*FN[1];
      FF[K]:=(2*Old[K]+Old[K-1]+Old[K+1]+Old[K-FN[0]]+Old[K+FN[0]]+Old[K-J]+Old[K+J])/8; end; end;
  for Z:=0 to FN[2]-1 do for Y:=0 to FN[1]-1 do for X:=0 to FN[0]-1 do begin K:=(Z*FN[1]+Y)*FN[0]+X;
    P:=V3(FLo.X+X*FH,FLo.Y+Y*FH,FLo.Z+Z*FH);
    for I:=0 to High(FPlanes) do begin S:=(FPlanes[I].D-(FPlanes[I].N.X*P.X+FPlanes[I].N.Y*P.Y+FPlanes[I].N.Z*P.Z))/FTrunc; if S>FF[K] then FF[K]:=Min(1,S); end;
    if (X=0) or (Y=0) or (Z=0) or (X=FN[0]-1) or (Y=FN[1]-1) or (Z=FN[2]-1) then FF[K]:=1; end;
  KeepLargest;
end;

procedure TSurfaceVolume.KeepLargest;
var Lab:array of Integer; Queue:array of Integer; I,K,Head,Tail,L,Best,BestN,S1,S2,X,Y,Z:Integer;
  procedure Join(P,A,B:Integer);
  var U,V:Integer;
  begin if (FF[P]<0)<>(FF[P+A+B]<0) then Exit; if ((FF[P+A]<0)<>(FF[P+B]<0)) or ((FF[P]<0)=(FF[P+A]<0)) then Exit;
    if FF[P]<0 then begin U:=P+A; V:=P+B; end else begin U:=P; V:=P+A+B; end; if FF[V]<FF[U] then U:=V; FF[U]:=-0.02; Inc(Head); end;
  procedure Visit(P:Integer); begin if (FF[P]<0) and (Lab[P]=0) then begin Lab[P]:=L; Queue[Tail]:=P; Inc(Tail); end; end;
begin
  SetLength(Lab,Length(FF)); SetLength(Queue,Length(FF)); L:=0; Best:=0; BestN:=0; S1:=FN[0]; S2:=FN[0]*FN[1];
  for I:=0 to High(FF) do if (FF[I]<0) and (Lab[I]=0) then begin Inc(L); Head:=0; Tail:=0; Visit(I);
    while Head<Tail do begin K:=Queue[Head]; Inc(Head); Visit(K-1); Visit(K+1); Visit(K-S1); Visit(K+S1); Visit(K-S2); Visit(K+S2); end;
    if Tail>BestN then begin BestN:=Tail; Best:=L; end; end;
  if BestN<8 then raise Exception.Create('Nenhum volume consistente; confira eixo, calibração e rotação');
  for I:=0 to High(FF) do if (FF[I]<0) and (Lab[I]<>Best) then FF[I]:=0.05;
  { duas partes que so se tocam por uma aresta deixam a malha ambigua: une }
  for L:=1 to 12 do begin Head:=0;
    for Z:=1 to FN[2]-3 do for Y:=1 to FN[1]-3 do for X:=1 to FN[0]-3 do begin K:=Z*S2+Y*S1+X; Join(K,1,S1); Join(K,1,S2); Join(K,S1,S2); end;
    if Head=0 then Break; end;
end;

function TSurfaceVolume.Field(const P:TVec3; Far_:Boolean; out Value:Double; out Grad:TVec3):Boolean;
var X,Y,Z,K,S1,S2:Integer; A,B,C,GX,GY,GZ,S:Double; V:array[0..7] of Double;
begin
  A:=(P.X-FLo.X)/FH; B:=(P.Y-FLo.Y)/FH; C:=(P.Z-FLo.Z)/FH; X:=Floor(A); Y:=Floor(B); Z:=Floor(C);
  Result:=(X>=0) and (Y>=0) and (Z>=0) and (X<FN[0]-1) and (Y<FN[1]-1) and (Z<FN[2]-1); if not Result then Exit;
  A:=A-X; B:=B-Y; C:=C-Z; S1:=FN[0]; S2:=FN[0]*FN[1]; K:=Z*S2+Y*S1+X;
  if Far_ then begin S:=1; V[0]:=FFar[K]; V[1]:=FFar[K+1]; V[2]:=FFar[K+S1]; V[3]:=FFar[K+S1+1]; V[4]:=FFar[K+S2]; V[5]:=FFar[K+S2+1]; V[6]:=FFar[K+S2+S1]; V[7]:=FFar[K+S2+S1+1]; end
  else begin S:=FTrunc; V[0]:=FF[K]; V[1]:=FF[K+1]; V[2]:=FF[K+S1]; V[3]:=FF[K+S1+1]; V[4]:=FF[K+S2]; V[5]:=FF[K+S2+1]; V[6]:=FF[K+S2+S1]; V[7]:=FF[K+S2+S1+1]; end;
  Value:=S*((1-C)*((1-B)*((1-A)*V[0]+A*V[1])+B*((1-A)*V[2]+A*V[3]))+C*((1-B)*((1-A)*V[4]+A*V[5])+B*((1-A)*V[6]+A*V[7])));
  GX:=(1-C)*((1-B)*(V[1]-V[0])+B*(V[3]-V[2]))+C*((1-B)*(V[5]-V[4])+B*(V[7]-V[6]));
  GY:=(1-C)*((1-A)*(V[2]-V[0])+A*(V[3]-V[1]))+C*((1-A)*(V[6]-V[4])+A*(V[7]-V[5]));
  GZ:=(1-B)*((1-A)*(V[4]-V[0])+A*(V[5]-V[1]))+B*((1-A)*(V[6]-V[2])+A*(V[7]-V[3]));
  Grad:=V3(GX*S/FH,GY*S/FH,GZ*S/FH);
end;

type TVec6=array[0..5] of Double; TMat6=array[0..5,0..5] of Double;
function Solve6(M:TMat6; B:TVec6; out X:TVec6):Boolean;
var I,J,K:Integer; A:Double;
begin
  Result:=False;
  for K:=0 to 5 do begin if Abs(M[K,K])<1e-9 then Exit; for I:=K+1 to 5 do begin A:=M[I,K]/M[K,K]; for J:=K to 5 do M[I,J]:=M[I,J]-A*M[K,J]; B[I]:=B[I]-A*B[K]; end; end;
  for K:=5 downto 0 do begin A:=B[K]; for J:=K+1 to 5 do A:=A-M[K,J]*X[J]; X[K]:=A/M[K,K]; end; Result:=True;
end;

function PointsOf(const V:TSurfaceView; Wanted:Integer):TVec3Array;
var K,N,Step,C:Integer;
begin
  N:=0; for K:=0 to High(V.Kind) do if V.Kind[K]=2 then Inc(N); Step:=Max(1,N div Wanted); C:=0; Result:=nil; SetLength(Result,N div Step+1); N:=0;
  for K:=0 to High(V.Kind) do if V.Kind[K]=2 then begin if C mod Step=0 then begin Result[N]:=ProjectPoint(V.Cal,K mod V.Frame.Width,K div V.Frame.Width,V.Frame.Depth[K]); Inc(N); end; Inc(C); end;
  SetLength(Result,N);
end;

function TSurfaceVolume.RefineView(I:Integer; Full:Boolean):Double;
var Pts:TVec3Array; It,K,A,B,N:Integer; M,New,Start:TRigid; P,G:TVec3; D,W,Lim,E0,E1:Double; H:TMat6; Q,X,J:TVec6;
  function Mean(const Pose:TRigid):Double;
  var K,N:Integer; D:Double; G:TVec3;
  begin Result:=0; N:=0; for K:=0 to High(Pts) do if Field(Apply(Pose,Pts[K]),False,D,G) then begin Result:=Result+Min(Abs(D),FTrunc*0.9); Inc(N); end; if N>0 then Result:=Result/N else Result:=FTrunc; end;
begin
  Pts:=PointsOf(FViews[I],500); Start:=Inverse(FViews[I].Pose); M:=Start; E0:=Mean(M); Result:=E0; if Length(Pts)<60 then Exit;
  for It:=0 to 5 do begin FillChar(H,SizeOf(H),0); FillChar(Q,SizeOf(Q),0); N:=0;
    for K:=0 to High(Pts) do begin P:=Apply(M,Pts[K]); if not Field(P,False,D,G) or (Abs(D)>FTrunc*0.85) then Continue;
      W:=1/(1+Sqr(D/3)); Inc(N);
      J[0]:=P.Y*G.Z-P.Z*G.Y; J[1]:=P.Z*G.X-P.X*G.Z; J[2]:=P.X*G.Y-P.Y*G.X; J[3]:=G.X; J[4]:=G.Y; J[5]:=G.Z;
      if not Full then begin J[0]:=0; J[2]:=0; end;
      for A:=0 to 5 do begin Q[A]:=Q[A]-W*J[A]*D; for B:=0 to 5 do H[A,B]:=H[A,B]+W*J[A]*J[B]; end; end;
    if N<40 then Exit;
    { amortecimento: direcao que a forma nao define (cilindro) fica como esta }
    for A:=0 to 2 do H[A,A]:=H[A,A]+0.02*N*900; for A:=3 to 5 do H[A,A]:=H[A,A]+0.02*N;
    if not Solve6(H,Q,X) then Exit;
    New:=RotationVector(X[0],X[1],X[2]); New.T:=V3(X[3],X[4],X[5]); M:=Compose(New,M);
    if Sqr(X[0])+Sqr(X[1])+Sqr(X[2])+(Sqr(X[3])+Sqr(X[4])+Sqr(X[5]))*1e-4<1e-9 then Break;
  end;
  { so aceita correcao pequena que melhora }
  New:=Compose(M,Inverse(Start)); Lim:=ArcCos(EnsureRange((New.R[0,0]+New.R[1,1]+New.R[2,2]-1)/2,-1,1)); E1:=Mean(M);
  P:=Apply(New,V3(0,0,0));
  if (E1<E0) and (Lim<DegToRad(6)) and (Sqrt(Sqr(P.X)+Sqr(P.Y)+Sqr(P.Z))<12) then begin FViews[I].Pose:=Inverse(M); Result:=E1; end;
end;

procedure TSurfaceVolume.Refine(Rounds:Integer);
var R,I:Integer;
begin
  for R:=1 to Rounds do begin ResidualMM:=0; for I:=0 to High(FViews) do ResidualMM:=ResidualMM+RefineView(I,False)/Length(FViews); Integrate; end;
end;

procedure TSurfaceVolume.RefineFull(Rounds:Integer);
var R,I:Integer;
begin
  for R:=1 to Rounds do begin ResidualMM:=0; for I:=0 to High(FViews) do ResidualMM:=ResidualMM+RefineView(I,True)/Length(FViews); Integrate; end;
end;

procedure TSurfaceVolume.BuildFar;
{ distancia aproximada (3-4-5) até a superfície, por dentro e por fora }
var K,X,Y,Z,Pass,S1,S2:Integer; Inside:Boolean; Best:Single;
  procedure Try_(Off:Integer; C:Single); var Q:Single; begin Q:=FFar[K+Off]+C; if Q<Best then Best:=Q; end;
begin
  SetLength(FFar,Length(FF)); S1:=FN[0]; S2:=FN[0]*FN[1];
  for K:=0 to High(FF) do if Abs(FF[K])<0.95 then FFar[K]:=Abs(FF[K])*FTrunc else FFar[K]:=1e6;
  for Pass:=0 to 1 do for Z:=1 to FN[2]-2 do for Y:=1 to FN[1]-2 do for X:=1 to FN[0]-2 do begin
    if Pass=0 then K:=Z*S2+Y*S1+X else K:=(FN[2]-1-Z)*S2+(FN[1]-1-Y)*S1+(FN[0]-1-X);
    Best:=FFar[K];
    if Pass=0 then begin Try_(-1,FH); Try_(-S1,FH); Try_(-S2,FH); Try_(-S1-1,FH*1.414); Try_(-S1+1,FH*1.414); Try_(-S2-1,FH*1.414); Try_(-S2+1,FH*1.414); Try_(-S2-S1,FH*1.414); Try_(-S2+S1,FH*1.414); end
    else begin Try_(1,FH); Try_(S1,FH); Try_(S2,FH); Try_(S1+1,FH*1.414); Try_(S1-1,FH*1.414); Try_(S2+1,FH*1.414); Try_(S2-1,FH*1.414); Try_(S2+S1,FH*1.414); Try_(S2-S1,FH*1.414); end;
    FFar[K]:=Best; end;
  for K:=0 to High(FF) do begin Inside:=FF[K]<0; FFar[K]:=Min(FFar[K],400); if Inside then FFar[K]:=-FFar[K]; end;
end;

function TSurfaceVolume.Mesh:TScanMesh;
var X,Y,Z,K,I,J,N,S1,S2:Integer; Vtx:array of Integer; Pos:array of TVec3; V:array[0..7] of Double; P,A,B,C,D:TVec3; T:Double; Vol:Double;
const E:array[0..11,0..1] of Integer=((0,1),(2,3),(4,5),(6,7),(0,2),(1,3),(4,6),(5,7),(0,4),(1,5),(2,6),(3,7));
  procedure Color(const Q:TVec3; out RGB:TRGB; out Seen:Boolean);
  var I,U,W,J:Integer; R:TVec3; SR,SG,SB,SW,WW:Double;
  begin SR:=0; SG:=0; SB:=0; SW:=0;
    for I:=0 to High(FViews) do with FViews[I] do begin R:=Apply(Pose,Q); if R.Z<1 then Continue; U:=Round(Cal.CX+Cal.FX*R.X/R.Z); W:=Round(Cal.CY-Cal.FY*R.Y/R.Z);
      if (U<0) or (W<0) or (U>=Frame.Width) or (W>=Frame.Height) then Continue; J:=W*Frame.Width+U;
      if (Kind[J]<>2) or (Abs(R.Z-Frame.Depth[J])>Max(6,FH*2)) or IsUnknownColor(Frame.Color[J]) then Continue;
      WW:=Sqr(Weight[J]); SR:=SR+WW*Frame.Color[J].R; SG:=SG+WW*Frame.Color[J].G; SB:=SB+WW*Frame.Color[J].B; SW:=SW+WW; end;
    Seen:=SW>0.05; if Seen then begin RGB.R:=Round(SR/SW); RGB.G:=Round(SG/SW); RGB.B:=Round(SB/SW); end else begin RGB.R:=128; RGB.G:=128; RGB.B:=128; end;
  end;
  function Det(const A,B,C:TVec3):Double;
  begin Result:=A.X*(B.Y*C.Z-B.Z*C.Y)-A.Y*(B.X*C.Z-B.Z*C.X)+A.Z*(B.X*C.Y-B.Y*C.X); end;
  procedure Quad(C0,C1,C2,C3:Integer; Flip:Boolean);
  var RGB:TRGB; Seen:Boolean;
  begin A:=Pos[Vtx[C0]]; B:=Pos[Vtx[C1]]; C:=Pos[Vtx[C2]]; D:=Pos[Vtx[C3]];
    if Flip then begin P:=B; B:=D; D:=P; end;
    Color(V3((A.X+B.X+C.X+D.X)/4,(A.Y+B.Y+C.Y+D.Y)/4,(A.Z+B.Z+C.Z+D.Z)/4),RGB,Seen); Result.Add(A,B,C,D,RGB,Seen);
    Vol:=Vol+Det(A,B,C)+Det(A,C,D); end;
begin
  S1:=FN[0]; S2:=FN[0]*FN[1]; SetLength(Vtx,Length(FF)); N:=0; SetLength(Pos,4096); Vol:=0;
  for Z:=0 to FN[2]-2 do for Y:=0 to FN[1]-2 do for X:=0 to FN[0]-2 do begin K:=Z*S2+Y*S1+X; Vtx[K]:=-1;
    V[0]:=FF[K]; V[1]:=FF[K+1]; V[2]:=FF[K+S1]; V[3]:=FF[K+S1+1]; V[4]:=FF[K+S2]; V[5]:=FF[K+S2+1]; V[6]:=FF[K+S2+S1]; V[7]:=FF[K+S2+S1+1];
    J:=0; for I:=0 to 7 do if V[I]<0 then Inc(J); if (J=0) or (J=8) then Continue;
    P:=V3(0,0,0); J:=0;
    for I:=0 to 11 do if (V[E[I,0]]<0)<>(V[E[I,1]]<0) then begin T:=V[E[I,0]]/(V[E[I,0]]-V[E[I,1]]); Inc(J);
      P.X:=P.X+(E[I,0] and 1)*(1-T)+(E[I,1] and 1)*T; P.Y:=P.Y+((E[I,0] shr 1) and 1)*(1-T)+((E[I,1] shr 1) and 1)*T; P.Z:=P.Z+(E[I,0] shr 2)*(1-T)+(E[I,1] shr 2)*T; end;
    if N=Length(Pos) then SetLength(Pos,N*2); Pos[N]:=V3(FLo.X+(X+P.X/J)*FH,FLo.Y+(Y+P.Y/J)*FH,FLo.Z+(Z+P.Z/J)*FH); Vtx[K]:=N; Inc(N); end;
  Result:=TScanMesh.Create;
  try
    for Z:=1 to FN[2]-2 do for Y:=1 to FN[1]-2 do for X:=1 to FN[0]-2 do begin K:=Z*S2+Y*S1+X;
      if (FF[K]<0)<>(FF[K+1]<0) then Quad(K-S1-S2,K-S2,K,K-S1,FF[K]>=0);
      if (FF[K]<0)<>(FF[K+S1]<0) then Quad(K-1-S2,K-1,K,K-S2,FF[K]>=0);
      if (FF[K]<0)<>(FF[K+S2]<0) then Quad(K-1-S1,K-S1,K,K-1,FF[K]>=0); end;
    Result.VolumeMM3:=Vol/6; Result.VoxelMM:=FH;
  except Result.Free; raise; end;
end;

function AlignScans(const A,B:TSurfaceViews; const PA,PB:TSurfacePlanes; out BtoA:TRigid; out ErrorMM,Ambiguity:Double):Boolean;
const KEEP=40;
type TCand=record M:TRigid; E:Double; end;
var VA,VB:TSurfaceVolume; Pts:TVec3Array; M:TScanMesh; CA,CB,Q:TVec3; I,J,K,NP:Integer; Top:array[0..KEEP-1] of TCand; C:TCand; H:Double; Diff:TRigid;
  function Cost(const Q:TRigid; Step:Integer):Double;
  var I,N:Integer; D:Double; G:TVec3;
  begin Result:=0; N:=0; I:=0; while I<NP do begin Inc(N); if VA.Field(Apply(Q,Pts[I]),True,D,G) then Result:=Result+Min(Abs(D),25) else Result:=Result+25; Inc(I,Step); end; if N=0 then Result:=25 else Result:=Result/N; end;
  procedure ICP(var Q:TRigid; Iterations:Integer);
  var It,K,X,Y,N:Integer; D,W:Double; P,G,R:TVec3; HH:TMat6; QQ,S,JJ:TVec6; New:TRigid;
  begin for It:=1 to Iterations do begin FillChar(HH,SizeOf(HH),0); FillChar(QQ,SizeOf(QQ),0); N:=0;
      for K:=0 to NP-1 do begin P:=Apply(Q,Pts[K]); if not VA.Field(P,True,D,G) then Continue; W:=1/(1+Sqr(D/8)); Inc(N); R:=V3(P.X-CA.X,P.Y-CA.Y,P.Z-CA.Z);
        JJ[0]:=R.Y*G.Z-R.Z*G.Y; JJ[1]:=R.Z*G.X-R.X*G.Z; JJ[2]:=R.X*G.Y-R.Y*G.X; JJ[3]:=G.X; JJ[4]:=G.Y; JJ[5]:=G.Z;
        for X:=0 to 5 do begin QQ[X]:=QQ[X]-W*JJ[X]*D; for Y:=0 to 5 do HH[X,Y]:=HH[X,Y]+W*JJ[X]*JJ[Y]; end; end;
      if N<50 then Exit; for X:=0 to 2 do HH[X,X]:=HH[X,X]+N; for X:=3 to 5 do HH[X,X]:=HH[X,X]+0.001*N;
      if not Solve6(HH,QQ,S) then Exit;
      New:=RotationVector(S[0],S[1],S[2]); P:=Apply(New,V3(-CA.X,-CA.Y,-CA.Z)); New.T:=V3(CA.X+P.X+S[3],CA.Y+P.Y+S[4],CA.Z+P.Z+S[5]); Q:=Compose(New,Q); end; end;
  function RandomRotation(I:Integer):TRigid;
  { quaternios bem espalhados (sequencia de Kronecker) }
  var U1,U2,U3,X,Y,Z,W:Double;
  begin U1:=Frac(0.5+I*0.8191725134); U2:=Frac(0.5+I*0.6710436067); U3:=Frac(0.5+I*0.5497004779);
    X:=Sqrt(1-U1)*Sin(2*Pi*U2); Y:=Sqrt(1-U1)*Cos(2*Pi*U2); Z:=Sqrt(U1)*Sin(2*Pi*U3); W:=Sqrt(U1)*Cos(2*Pi*U3); Result.T:=V3(0,0,0);
    Result.R[0,0]:=1-2*(Y*Y+Z*Z); Result.R[0,1]:=2*(X*Y-Z*W); Result.R[0,2]:=2*(X*Z+Y*W); Result.R[1,0]:=2*(X*Y+Z*W); Result.R[1,1]:=1-2*(X*X+Z*Z); Result.R[1,2]:=2*(Y*Z-X*W);
    Result.R[2,0]:=2*(X*Z-Y*W); Result.R[2,1]:=2*(Y*Z+X*W); Result.R[2,2]:=1-2*(X*X+Y*Y); end;
  function Center(V:TSurfaceVolume):TVec3;
  var X,Y,Z,N:Integer; SX,SY,SZ:Double;
  begin N:=0; SX:=0; SY:=0; SZ:=0; for Z:=0 to V.FN[2]-1 do for Y:=0 to V.FN[1]-1 do for X:=0 to V.FN[0]-1 do if V.FF[(Z*V.FN[1]+Y)*V.FN[0]+X]<0 then begin SX:=SX+X; SY:=SY+Y; SZ:=SZ+Z; Inc(N); end;
    if N=0 then raise Exception.Create('Um dos scans não tem volume para encaixar');
    Result:=V3(V.FLo.X+V.FH*SX/N,V.FLo.Y+V.FH*SY/N,V.FLo.Z+V.FH*SZ/N); end;
begin
  Result:=False; ErrorMM:=1e9; Ambiguity:=1; VA:=nil; VB:=nil; M:=nil;
  try
    H:=Max(3,2*DefaultVoxel(A)); VA:=TSurfaceVolume.Create(A,PA,H); VB:=TSurfaceVolume.Create(B,PB,H); VA.BuildFar; CA:=Center(VA); CB:=Center(VB);
    M:=VB.Mesh; K:=Max(1,M.Count div 900); NP:=0; SetLength(Pts,M.Count div K+1); I:=0; while I<M.Count do begin Pts[NP]:=M.Faces[I].P[0]; Inc(NP); Inc(I,K); end;
    for I:=0 to KEEP-1 do Top[I].E:=1e9;
    for I:=0 to 7999 do begin C.M:=RandomRotation(I); Q:=Apply(C.M,CB); C.M.T:=V3(CA.X-Q.X,CA.Y-Q.Y,CA.Z-Q.Z); C.E:=Cost(C.M,6);
      if C.E<Top[KEEP-1].E then begin J:=KEEP-1; while (J>0) and (Top[J-1].E>C.E) do begin Top[J]:=Top[J-1]; Dec(J); end; Top[J]:=C; end; end;
    for I:=0 to KEEP-1 do begin ICP(Top[I].M,14); Top[I].E:=Cost(Top[I].M,1); end;
    J:=0; for I:=1 to KEEP-1 do if Top[I].E<Top[J].E then J:=I; ICP(Top[J].M,20); Top[J].E:=Cost(Top[J].M,1);
    BtoA:=Top[J].M; ErrorMM:=Top[J].E;
    { a melhor posicao diferente (mais de 25 graus) }
    H:=1e9; for I:=0 to KEEP-1 do begin Diff:=Compose(Top[I].M,Inverse(BtoA)); if (Diff.R[0,0]+Diff.R[1,1]+Diff.R[2,2]-1)/2<Cos(DegToRad(25)) then H:=Min(H,Top[I].E); end;
    Ambiguity:=ErrorMM/H; Result:=ErrorMM<4;
  finally M.Free; VA.Free; VB.Free; end;
end;
end.
